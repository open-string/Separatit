#include "feedback_canceller.h"
#include "fft.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <limits>
#include <vector>

namespace {

using Speakers = std::array<float, 2>;

struct Playback {
    Speakers mixed{};
    Speakers backing{};
};

constexpr int partitions = 24;
constexpr int search_rate = 4000;
constexpr int delay_window = 192;
constexpr int lags_per_block = 96;
constexpr int delay_cluster = search_rate / 100;
constexpr float silence_power = 1e-9f;

int power_of_two(int size) {
    int capacity = 1;
    while (capacity < size) capacity *= 2;
    return capacity;
}

float finite_sample(float sample) {
    return std::isfinite(sample) ? sample : 0.0f;
}

float limit(float sample) {
    return std::clamp(finite_sample(sample), -1.0f, 1.0f);
}

// Like the reference's alignment stage, search for a coherent delayed speaker
// signal before adapting. Use a decimated, prewhitened copy for the search only.
class DelaySearch {
public:
    DelaySearch(int rate, int block, int channels)
        : channels_(channels), stride_(std::max(1, (rate + search_rate / 2) / search_rate)),
          min_lag_((block + stride_ - 1) / stride_), max_lag_(rate / (2 * stride_)),
          history_(power_of_two(rate / stride_ + max_lag_ + delay_window + 4)),
          prefix_(max_lag_ + delay_window + 1), scores_(max_lag_ + 1) {
        for (auto& snapshot : reference_) snapshot.resize(max_lag_ + delay_window);
    }

    // Both rings use the DAC sample clock. A short or reordered capture packet
    // can leave holes, but cannot move later mic samples onto the wrong reference.
    void render(int64_t time, const Playback& playback) {
        const int phase = static_cast<int>(time % stride_);
        if (phase == 0) {
            mixed_sum_ = backing_sum_ = {};
            if (render_start_ < 0) render_start_ = time / stride_;
        }
        if (render_start_ < 0) return;
        for (int c = 0; c < channels_; ++c) {
            mixed_sum_[c] += playback.mixed[c];
            backing_sum_[c] += playback.backing[c];
        }
        if (phase + 1 != stride_) return;
        render_end_ = time / stride_ + 1;
        auto& frame = history_[(render_end_ - 1) & (history_.size() - 1)];
        for (int c = 0; c < channels_; ++c) {
            const float mixed = mixed_sum_[c] / stride_;
            const float backing = backing_sum_[c] / stride_;
            frame.mixed[c] = mixed - 0.95f * last_mixed_[c];
            frame.backing[c] = backing - 0.95f * last_backing_[c];
            last_mixed_[c] = mixed;
            last_backing_[c] = backing;
            if (std::abs(frame.backing[c]) > 1e-5f) last_backing_time_ = render_end_;
        }
    }

    void capture(int64_t time, float mic) {
        if (time % stride_ == 0) {
            mic_sum_ = mic_power_ = 0;
            mic_samples_ = 0;
        } else if (time != next_mic_time_) {
            mic_samples_ = 0;
            mic_sum_ = mic_power_ = 0;
        }
        next_mic_time_ = time + 1;
        mic_sum_ += mic;
        mic_power_ += mic * mic;
        ++mic_samples_;
        if ((time + 1) % stride_ != 0 || mic_samples_ != stride_) return;
        const int64_t index = time / stride_;
        const float mean = mic_sum_ / stride_;
        const auto& previous = microphone_[(index - 1) % microphone_.size()];
        microphone_[index % microphone_.size()] = {
            index, mean, previous.time == index - 1 ? mean - 0.95f * previous.mean : 0.0f,
            mic_power_ / stride_
        };
        mic_end_ = index + 1;
        last_capture_ = render_end_;
    }

    void reset() {
        // The caller starts a disjoint sample-time epoch. Old ring slots are invalid by timestamp.
        render_start_ = -1;
        render_end_ = mic_end_ = next_mic_time_ = last_capture_ = last_snapshot_ = 0;
        last_backing_time_ = last_sustained_ = last_growth_ = 0;
        last_mixed_ = last_backing_ = {};
        next_lag_ = mic_samples_ = 0;
    }

    bool allow_return_learning() const {
        return last_sustained_ != 0 && render_end_ - last_sustained_ < search_rate / 5;
    }

    bool has_independent_reference() const { return !searching_return_; }
    bool quiet_return() const { return early_only_; }
    int resolution() const { return stride_; }

    // Spread the search over several audio blocks to keep callback cost bounded.
    int scan(bool hardware_timed) {
        if (next_lag_ == 0 && !snapshot(hardware_timed)) return 0;
        const int end = std::min(next_lag_ + lags_per_block, search_limit_ + 1);
        for (int lag = next_lag_; lag < end; ++lag) {
            const int start = max_lag_ - lag;
            float score = 0;
            for (int c = 0; c < channels_; ++c) {
                const float energy = prefix_[start + delay_window][c] - prefix_[start][c];
                if (energy < delay_window * silence_power) continue;
                const float dot = correlate(reference_[c].data() + start);
                score = std::max(score, dot * dot / (mic_energy_ * energy));
            }
            scores_[lag] = score;
            if (score > best_score_) {
                best_score_ = score;
                best_lag_ = lag;
            }
        }
        next_lag_ = end;
        if (end <= search_limit_) return 0;
        next_lag_ = 0;
        if (best_score_ < (early_only_ ? 0.68f : 0.18f)) return 0;

        if (searching_return_) {
            // Howling is periodic. Favor the earliest comparable peak instead of
            // placing the filter several cycles later than the acoustic return.
            for (int lag = min_lag_; lag < best_lag_; ++lag) {
                if (scores_[lag] >= 0.92f * best_score_) return lag * stride_;
            }
        } else {
            for (int lag = min_lag_; lag <= search_limit_; ++lag) {
                if (std::abs(lag - best_lag_) > delay_cluster && scores_[lag] > 0.94f * best_score_) return 0;
            }
        }
        return best_lag_ * stride_;
    }

private:
    bool snapshot(bool hardware_timed) {
        if (render_start_ < 0 || mic_end_ <= render_start_ + delay_window + min_lag_ ||
            mic_end_ == last_snapshot_ || render_end_ - last_capture_ > delay_window) return false;
        last_snapshot_ = mic_end_;
        int valid = 0;
        mic_energy_ = 0;
        for (int i = 0; i < delay_window; ++i) {
            const int64_t time = mic_end_ - delay_window + i;
            const auto& bin = microphone_[time % microphone_.size()];
            present_[i] = bin.time == time;
            valid += present_[i];
            snapshot_[i] = present_[i] ? bin.whitened : 0;
            mic_energy_ += snapshot_[i] * snapshot_[i];
        }
        if (valid < 2 * delay_window / 3 || mic_energy_ < delay_window * silence_power) return false;
        const bool loud = has_sustained_level(0.16f);
        const bool growing = hardware_timed && has_sustained_level(0.008f)
            ? has_growing_level(0.004f) : loud && has_growing_level(0.10f);
        if (loud || growing) last_sustained_ = render_end_;
        // Prefer independent backing even when the singer is loud. With only the
        // mic monitor, a quiet path needs sustained growth as well as a coherent return.
        const bool has_backing = last_backing_time_ != 0 && mic_end_ - last_backing_time_ < max_lag_ + delay_window;
        if (!has_backing && !loud && !growing) return false;
        searching_return_ = !has_backing;
        early_only_ = searching_return_ && !loud;
        if (early_only_ && !has_broadband_excitation()) return false;
        if (!growing && !has_innovation()) return false;

        for (int i = 0; i < max_lag_ + delay_window; ++i) {
            const auto time = mic_end_ - max_lag_ - delay_window + i;
            const Playback frame = time >= render_start_ && time < render_end_ &&
                render_end_ - time <= static_cast<int64_t>(history_.size()) ? history_[static_cast<size_t>(time) & (history_.size() - 1)] : Playback{};
            const auto& reference = searching_return_ ? frame.mixed : frame.backing;
            for (int c = 0; c < channels_; ++c) {
                reference_[c][i] = reference[c];
                prefix_[i + 1][c] = prefix_[i][c] + reference[c] * reference[c];
            }
        }
        search_limit_ = static_cast<int>(std::min<int64_t>(max_lag_, mic_end_ - render_start_ - delay_window));
        next_lag_ = min_lag_;
        best_score_ = 0;
        return true;
    }

    bool has_sustained_level(float rms) const {
        constexpr int segment = delay_window / 6;
        for (int offset = 0; offset < delay_window; offset += segment) {
            float power = 0;
            for (int i = 0; i < segment; ++i) {
                const auto time = mic_end_ - delay_window + offset + i;
                const auto& bin = microphone_[time % microphone_.size()];
                if (bin.time != time) return false;
                power += bin.power;
            }
            if (power < segment * rms * rms) return false;
        }
        return true;
    }

    bool has_growing_level(float rms) {
        if (mic_end_ < render_start_ + 3 * delay_window) return false;
        // Compare successive windows, long enough to average over a low note.
        // This catches a ringing tone as it grows without training on a held note.
        std::array<float, 3> energy{};
        for (int i = 0; i < delay_window; ++i) {
            for (int window = 0; window < 3; ++window) {
                const auto time = mic_end_ - (3 - window) * delay_window + i;
                const auto& bin = microphone_[time % microphone_.size()];
                if (bin.time != time) return false;
                energy[window] += bin.power;
            }
        }
        if (energy[0] > delay_window * rms * rms &&
            energy[1] > 1.02f * energy[0] && energy[2] > 1.02f * energy[1] &&
            energy[2] > 1.12f * energy[0]) {
            last_growth_ = render_end_;
        }
        return last_growth_ != 0 && render_end_ - last_growth_ < search_rate / 4;
    }

    bool has_broadband_excitation() const {
        // A few voiced harmonics can match their own monitor at many delays.
        // Burg prediction measures the new energy left after fitting those harmonics.
        auto forward = snapshot_, backward = snapshot_;
        for (int order = 1; order <= 8; ++order) {
            float cross = 0, power = 0;
            for (int i = order; i < delay_window; ++i) {
                const float f = forward[i], b = backward[i - 1];
                cross += f * b;
                power += f * f + b * b;
            }
            if (power <= 1e-12f) return false;
            const float reflection = 2 * cross / power;
            for (int i = delay_window - 1; i >= order; --i) {
                const float f = forward[i], b = backward[i - 1];
                forward[i] = f - reflection * b;
                backward[i] = b - reflection * f;
            }
        }
        float innovation = 0;
        for (int i = 8; i < delay_window; ++i) innovation += forward[i] * forward[i];
        return innovation > 0.015f * mic_energy_;
    }

    bool has_innovation() const {
        // A periodic mic signal can correlate with its own monitor even when
        // there's no return path. Require energy that a short predictor cannot explain.
        double signal = 0, previous = 0, older = 0, cross = 0, first = 0, second = 0;
        for (int i = 2; i < delay_window; ++i) {
            if (!present_[i] || !present_[i - 1] || !present_[i - 2]) continue;
            const double x = snapshot_[i], x1 = snapshot_[i - 1], x2 = snapshot_[i - 2];
            signal += x * x;
            previous += x1 * x1;
            older += x2 * x2;
            cross += x1 * x2;
            first += x * x1;
            second += x * x2;
        }
        const double determinant = previous * older - cross * cross;
        if (determinant <= 1e-15) return false;
        const double a = (older * first - cross * second) / determinant;
        const double b = (previous * second - cross * first) / determinant;
        return signal - (a * first + b * second) > 0.05 * signal;
    }

    float correlate(const float* reference) const {
        std::array<float, 4> sums{};
        for (int i = 0; i < delay_window; i += 4) {
            for (int lane = 0; lane < 4; ++lane) sums[lane] += snapshot_[i + lane] * reference[i + lane];
        }
        return (sums[0] + sums[1]) + (sums[2] + sums[3]);
    }

    const int channels_, stride_, min_lag_, max_lag_;
    std::vector<Playback> history_;
    std::vector<Speakers> prefix_;
    std::vector<float> scores_;
    std::array<std::vector<float>, 2> reference_;
    struct MicBin {
        int64_t time = -1;
        float mean = 0, whitened = 0, power = 0;
    };
    std::array<MicBin, 3 * delay_window> microphone_{};
    std::array<float, delay_window> snapshot_{};
    std::array<bool, delay_window> present_{};
    Speakers mixed_sum_{}, backing_sum_{}, last_mixed_{}, last_backing_{};
    int64_t render_start_ = -1, render_end_ = 0, mic_end_ = 0, next_mic_time_ = 0;
    int64_t last_capture_ = 0, last_snapshot_ = 0, last_backing_time_ = 0, last_sustained_ = 0, last_growth_ = 0;
    int mic_samples_ = 0, search_limit_ = 0, next_lag_ = 0, best_lag_ = 0;
    float mic_sum_ = 0, mic_power_ = 0, mic_energy_ = 0, best_score_ = 0;
    bool searching_return_ = false, early_only_ = false;
};

struct Spectrum {
    explicit Spectrum(int size) : real(size), imag(size) {}

    void complete_real_spectrum(int half) {
        imag[0] = imag[half] = 0;
        for (int k = 1; k < half; ++k) {
            real[2 * half - k] = real[k];
            imag[2 * half - k] = -imag[k];
        }
    }

    std::vector<float> real, imag;
};

// Cache each completed DAC block once. Capture can revisit, skip, or start in
// the middle of a block without advancing an unrelated FFT partition cursor.
class RenderHistory {
public:
    RenderHistory(int rate, int block, int channels, const srf::FFT<float>& fft)
        : block_(block), channels_(channels), fft_(fft),
          slots_(power_of_two((rate + rate / 2) / block + partitions + 4)),
          playback_(slots_ * block), independent_(slots_), scratch_(2 * block) {
        for (int c = 0; c < channels_; ++c) spectra_[c].resize(slots_, Spectrum(block + 1));
        reset();
    }

    void reset() {
        // Disjoint epochs make all old slots unreachable without clearing a large ring in the callback.
        position_ = (position_ / block_ + slots_ + 2) * block_;
        first_ = position_;
        for (int i = 1; i <= block_; ++i) playback_[(first_ - i) & (playback_.size() - 1)] = {};
    }

    int64_t position() const { return position_; }

    void write(const Playback& frame) {
        playback_[position_ & (playback_.size() - 1)] = frame;
        if (++position_ % block_ != 0) return;
        const auto slot = (position_ / block_ - 1) & (slots_ - 1);
        float mixed = 0, backing = 0;
        for (int c = 0; c < channels_; ++c) {
            for (int i = 0; i < 2 * block_; ++i) {
                const auto& sample = playback_[(position_ - 2 * block_ + i) & (playback_.size() - 1)];
                scratch_.real[i] = sample.mixed[c];
                mixed += sample.mixed[c] * sample.mixed[c];
                backing += sample.backing[c] * sample.backing[c];
            }
            std::fill(scratch_.imag.begin(), scratch_.imag.end(), 0);
            fft_.run(scratch_.real.data(), scratch_.imag.data(), false);
            auto& destination = spectra_[c][slot];
            std::copy_n(scratch_.real.begin(), block_ + 1, destination.real.begin());
            std::copy_n(scratch_.imag.begin(), block_ + 1, destination.imag.begin());
        }
        independent_[slot] = backing > 0.08f * mixed;
    }

    Speakers reference(int64_t time, bool monitor) const {
        if (time < first_ || time >= position_ || position_ - time > static_cast<int64_t>(playback_.size())) return {};
        const auto& frame = playback_[time & (playback_.size() - 1)];
        return monitor ? frame.mixed : frame.backing;
    }

    bool available(int64_t index) const {
        const auto end = position_ / block_;
        return index >= first_ / block_ && index < end && end - index <= slots_;
    }

    const Spectrum& spectrum(int channel, int64_t index) const { return spectra_[channel][index & (slots_ - 1)]; }
    bool has_backing(int64_t index) const { return available(index) && independent_[index & (slots_ - 1)]; }

private:
    const int block_, channels_;
    const srf::FFT<float>& fft_;
    const int slots_;
    std::vector<Playback> playback_;
    std::vector<uint8_t> independent_;
    std::array<std::vector<Spectrum>, 2> spectra_;
    Spectrum scratch_;
    int64_t position_ = 0, first_ = 0;
};

// Refine the coarse (about 4 kHz) estimate against independent full-rate playback.
// A bounded set of timestamped observations also works across noncontiguous mic packets.
class FineDelay {
public:
    explicit FineDelay(int rate) : stride_(std::max(1, rate / 12000)) {}

    void observe(int64_t time, float fraction, float mic) {
        const float change = time == previous_time_ + 1 ? mic - previous_mic_ : 0;
        previous_mic_ = mic;
        previous_time_ = time;
        if (++phase_ < stride_) return;
        phase_ = 0;
        samples_[next_] = {time, fraction, mic, change};
        next_ = (next_ + 1) % samples_.size();
        count_ = std::min(count_ + 1, static_cast<int>(samples_.size()));
    }

    void reset() { count_ = next_ = phase_ = 0; previous_time_ = -1; }

    double measure(const RenderHistory& history, int coarse, int resolution, int channels, bool monitor) const {
        if (count_ != static_cast<int>(samples_.size())) return 0;
        float energy = 0;
        for (const auto& sample : samples_) {
            const auto y = monitor ? sample.change : sample.mic;
            energy += y * y;
        }
        if (energy < samples_.size() * silence_power) return 0;
        float best_score = 0;
        double best_lag = 0;
        auto check = [&](double lag) {
            const int whole = static_cast<int>(std::floor(lag));
            const float fraction = static_cast<float>(lag - whole);
            Speakers cross{}, power{};
            for (const auto& sample : samples_) {
                float weight = sample.fraction + fraction;
                const int carry = weight >= 1 ? 1 : 0;
                weight -= carry;
                const auto time = sample.time - whole - carry;
                const auto a = history.reference(time, monitor), b = history.reference(time - 1, monitor);
                const auto previous = monitor ? history.reference(time - 2, true) : Speakers{};
                for (int c = 0; c < channels; ++c) {
                    float x = a[c] + weight * (b[c] - a[c]);
                    if (monitor) x -= b[c] + weight * (previous[c] - b[c]);
                    cross[c] += x * (monitor ? sample.change : sample.mic);
                    power[c] += x * x;
                }
            }
            for (int c = 0; c < channels; ++c) {
                const float score = cross[c] * cross[c] / (energy * power[c] + 1e-16f);
                if (score > best_score) { best_score = score; best_lag = lag; }
            }
        };
        for (int lag = coarse - resolution; lag <= coarse + resolution; ++lag) check(lag);
        const double center = best_lag;
        for (int eighth = -7; eighth <= 7; ++eighth) if (eighth) check(center + eighth * 0.125);
        return best_score >= (monitor ? 0.60f : 0.35f) ? best_lag : 0;
    }

private:
    struct Sample { int64_t time; float fraction, mic, change; };
    std::array<Sample, 96> samples_{};
    const int stride_;
    int64_t previous_time_ = -1;
    float previous_mic_ = 0;
    int count_ = 0, next_ = 0, phase_ = 0;
};

// Fit the subtraction gain on the capture clock. Pre-emphasis is only used to
// measure the fit: a voiced vowel and its delayed monitor can share a pitch even
// when the speaker isn't returning through the microphone.
class EchoProjection {
public:
    explicit EchoProjection(int rate)
        : window_step_(1.0f / (0.032f * rate)), gain_step_(1.0f / (0.005f * rate)), gap_limit_(rate / 10) {}

    void reset() {
        previous_time_ = -1;
        previous_mic_ = previous_estimate_ = 0;
        cross_ = power_ = gain_ = 0;
    }

    float subtract(int64_t time, float mic, float estimate) {
        if (time == previous_time_ + 1) {
            constexpr float pre_emphasis = 0.95f;
            const float x = estimate - pre_emphasis * previous_estimate_;
            const float y = mic - pre_emphasis * previous_mic_;
            cross_ += window_step_ * (x * y - cross_);
            power_ += window_step_ * (x * x - power_);
            const float target = std::clamp(cross_ / (power_ + 1e-14f), 0.0f, 1.0f);
            gain_ += gain_step_ * (target - gain_);
        } else if (std::abs(time - previous_time_) > gap_limit_) {
            reset();
        }
        previous_time_ = time;
        previous_mic_ = mic;
        previous_estimate_ = estimate;
        // Capture APIs can zero-pad missing audio. Keep these samples silent.
        return mic == 0 ? 0 : mic - gain_ * estimate;
    }

private:
    const float window_step_, gain_step_;
    const int gap_limit_;
    int64_t previous_time_ = -1;
    float previous_mic_ = 0, previous_estimate_ = 0;
    float cross_ = 0, power_ = 0, gain_ = 0;
};

constexpr double no_time = std::numeric_limits<double>::quiet_NaN();
static_assert(std::atomic<int>::is_always_lock_free);

} // namespace

struct sm_afc {
    sm_afc(int rate, int channels)
        : rate(rate), block(power_of_two(std::max(16, (rate + 749) / 750))), channels(channels),
          gain_step(1.0f / (0.004f * rate)), fft(2 * block), search(rate, block, channels), fine(rate),
          history(rate, block, channels, fft), projection(rate), prediction(2 * block),
          error(2 * block), reference_power(block + 1) {
        for (int c = 0; c < channels; ++c) weights[c].resize(partitions, Spectrum(2 * block));
    }

    std::atomic<int> status{SM_AFC_NO_INPUT};

    float mix(double input_time, double output_time, const float* input, int input_frames, int input_stride,
              float* left, int left_stride, float* right, int right_stride, int frames, float& gain, float target,
              const float* master = nullptr) {
        set_clock(input_time, output_time, frames);
        const int whole = static_cast<int>(reference_offset);
        const float capture_fraction = static_cast<float>(reference_offset - whole);
        float peak = 0;
        for (int offset = 0; offset < frames;) {
            const int64_t read = history.position() - whole;
            const double offset_from_read = capture_fraction + (delay ? delay - block : 0);
            const int model_offset = static_cast<int>(offset_from_read);
            const float fraction = static_cast<float>(offset_from_read - model_offset);
            const int64_t model_time = read - model_offset;
            const int phase = static_cast<int>(model_time % block);
            if (phase == 0 || model_time != expected_model_time) {
                start_block(model_time / block - 1);
            }
            const int count = std::min(block - phase, frames - offset);
            const int live = std::clamp(input_frames - offset, 0, count);
            if (live > 0) last_capture_frame = history.position() + live - 1;
            for (int i = 0; i < count; ++i) {
                const int index = phase + i;
                const float raw = i < live ? limit(input[(offset + i) * input_stride]) : 0;
                const float estimate = predicted(index, fraction);
                const float residual = delay && i < live ? projection.subtract(read + i, raw, estimate) : raw;
                if (i < live) {
                    search.capture(read + i, raw);
                    fine.observe(read + i, capture_fraction, raw);
                    ++meter_valid;
                }
                if (raw != 0) {
                    const float difference = raw - estimate;
                    error.real[block + index] += (1 - fraction) * difference;
                    error.real[block + index - 1] += fraction * difference;
                    mic_power += raw * raw;
                    residual_power += residual * residual;
                    prediction_power += estimate * estimate;
                    mic_prediction_cross += raw * estimate;
                    meter_input += raw * raw;
                    meter_output += residual * residual;
                    ++valid;
                }

                gain += std::clamp(target - gain, -gain_step, gain_step);
                const float monitored = residual * gain;
                auto& l = left[(offset + i) * left_stride];
                Playback playback;
                const float output_gain = master ? master[offset + i] : 1.f;
                playback.backing[0] = limit(l * output_gain);
                l = limit((l + monitored) * output_gain);
                playback.mixed[0] = l;
                if (right) {
                    auto& r = right[(offset + i) * right_stride];
                    const float backing_right = limit(r * output_gain);
                    r = limit((r + monitored) * output_gain);
                    if (channels == 2) {
                        playback.mixed[1] = r;
                        playback.backing[1] = backing_right;
                    } else {
                        playback.mixed[0] = 0.5f * (l + r);
                        playback.backing[0] = 0.5f * (playback.backing[0] + backing_right);
                    }
                }
                search.render(history.position(), playback);
                history.write(playback);
                peak = std::max(peak, std::abs(monitored));
            }
            expected_model_time = model_time + count;
            offset += count;
            if (phase + count == block && delay) {
                adapt();
                age = std::min(age + 1, 4 * partitions);
            }
            if (history.position() >= next_scan) {
                next_scan = (history.position() / block + 1) * block;
                track_delay();
            }
            meter_frames += count;
            if (meter_frames >= rate / 4) publish_meter();
        }
        return peak;
    }

private:
    void reset_timeline() {
        if (timed && tracked_lag > 0) prior_path = tracked_lag - anchor;
        hint_match = 0;
        history.reset();
        search.reset();
        fine.reset();
        projection.reset();
        tracked_lag = 0;
        delay = pending_lag = 0;
        age = 0;
        quiet_learning_end = 0;
        expected_model_time = -1;
        expected_output = no_time;
        reference_offset = anchor = 0;
        timed = false;
        missing_time = 0;
        meter_frames = meter_valid = 0;
        meter_input = meter_output = 0;
        status.store(SM_AFC_NO_INPUT, std::memory_order_relaxed);
    }

    void set_clock(double input, double output, int frames) {
        const bool jumped = std::isfinite(output) && std::isfinite(expected_output) && std::abs(output - expected_output) > 0.5;
        const double lead = output - input;
        const bool valid_times = std::isfinite(lead) && lead >= -0.5 && lead <= rate;
        if (jumped || (valid_times && !timed)) reset_timeline();
        if (valid_times) {
            if (!timed) {
                hint_until = history.position() + rate / 3;
                // Leave a causal block or two for a very short acoustic path, without delaying the mic.
                anchor = std::clamp(lead, 0.0, 2.0 * block);
                timed = true;
            }
            reference_offset = std::max(0.0, lead - anchor);
            missing_time = 0;
        } else if (timed) {
            // A missing stamp can be extrapolated briefly. A longer outage starts acoustic-only acquisition.
            missing_time += frames;
            if (missing_time >= rate / 10) reset_timeline();
        }
        expected_output = (std::isfinite(output) ? output : expected_output) + frames;
    }

    float predicted(int index, float fraction) const {
        const auto* signal = prediction.real.data() + block + index;
        return signal[0] + fraction * (signal[-1] - signal[0]);
    }

    void transform(Spectrum& spectrum, bool inverse) const {
        fft.run(spectrum.real.data(), spectrum.imag.data(), inverse);
    }

    void start_block(int64_t reference_block) {
        head = reference_block;
        valid = 0;
        mic_power = residual_power = prediction_power = mic_prediction_cross = 0;
        std::fill(error.real.begin(), error.real.end(), 0);
        std::fill(prediction.real.begin(), prediction.real.end(), 0);
        if (!delay) return;
        std::fill(prediction.imag.begin(), prediction.imag.end(), 0);
        std::fill(reference_power.begin(), reference_power.end(), 0);
        backed = history.has_backing(head);
        for (int c = 0; c < channels; ++c) {
            for (int p = 0; p < active_partitions() && history.available(head - p); ++p) {
                const auto& ref = history.spectrum(c, head - p);
                const auto& weight = weights[c][p];
                for (int k = 0; k <= block; ++k) {
                    const float xr = ref.real[k], xi = ref.imag[k];
                    const float wr = weight.real[k], wi = weight.imag[k];
                    prediction.real[k] += xr * wr - xi * wi;
                    prediction.imag[k] += xr * wi + xi * wr;
                    reference_power[k] += xr * xr + xi * xi;
                }
            }
        }
        prediction.complete_real_spectrum(block);
        transform(prediction, true);
    }

    int active_partitions() const { return std::min(age + 1, partitions); }

    float learning_rate() {
        // Measure the unscaled prediction. Fading out a stale estimate must not
        // make the filter appear well calibrated. (2<m,p> - <p,p>)/<m,m> is
        // the fraction of mic power explained by the current room response.
        const float explained = (2 * mic_prediction_cross - prediction_power) / mic_power;
        const float fit_step = valid / (0.055f * rate);
        model_fit += fit_step * (std::clamp(explained, 0.0f, 1.0f) - model_fit);
        if (model_fit > 0.85f) calibrated = true;

        // A near-end syllable invalidates its own block. Require about 45 ms
        // of agreement before learning resumes, even in the gaps between vowels.
        const float agreement = std::clamp((explained - 0.60f) / 0.25f, 0.0f, 1.0f);
        learning_confidence = std::min(agreement, learning_confidence + valid / (0.080f * rate));
        if (calibrated) {
            const float steady = std::clamp((learning_confidence - 0.55f) / 0.45f, 0.0f, 1.0f);
            return 0.40f * steady * steady;
        }
        if (age < 4 * partitions) return 0.55f;
        return 0.40f * std::clamp(prediction_power / (residual_power + 1e-10f), 0.08f, 1.0f);
    }

    void adapt() {
        if (valid < block / 2 || mic_power < block * silence_power) return;
        const float learning = learning_rate();
        if (!backed && !search.allow_return_learning() && history.position() > quiet_learning_end) return;
        if (learning < 1e-4f) return;
        std::fill(error.imag.begin(), error.imag.end(), 0);
        transform(error, false);
        for (int k = 0; k <= block; ++k) {
            const float scale = learning / (reference_power[k] + 0.0001f * block);
            error.real[k] *= scale;
            error.imag[k] *= scale;
        }
        for (int c = 0; c < channels; ++c) {
            for (int p = 0; p < active_partitions() && history.available(head - p); ++p) {
                const auto& ref = history.spectrum(c, head - p);
                auto& weight = weights[c][p];
                for (int k = 0; k <= block; ++k) {
                    const float xr = ref.real[k], xi = ref.imag[k];
                    const float er = error.real[k], ei = error.imag[k];
                    weight.real[k] += xr * er + xi * ei;
                    weight.imag[k] += xr * ei - xi * er;
                }
            }
            constrain(weights[c][0]);
            constrain(weights[c][1 + constraint]);
        }
        constraint = (constraint + 1) % (partitions - 1);
    }

    void constrain(Spectrum& weights) const {
        // Remove the circular (noncausal) half of an updated FIR partition.
        weights.complete_real_spectrum(block);
        transform(weights, true);
        std::fill(weights.real.begin() + block, weights.real.end(), 0);
        std::fill(weights.imag.begin(), weights.imag.end(), 0);
        transform(weights, false);
    }

    void track_delay() {
        // A single captured window cannot serve as two confirmations while input is missing.
        const bool missing = history.position() - last_capture_frame > block;
        if (missing || !backed) mismatched_scans = 0;
        if (missing) {
            learning_confidence = 0;
            return;
        }
        // After a DAC epoch change only the old physical lag is a useful hint.
        // Two fresh, independent matches are required before restarting the filter.
        if (!delay && timed && prior_path >= 0 && history.position() < hint_until && history.position() >= next_fine) {
            next_fine = history.position() + rate / 60;
            const int hint = static_cast<int>(std::round(prior_path + anchor));
            const double found = fine.measure(history, hint, search.resolution(), channels, false);
            if (found && hint_match && std::abs(found - hint_match) <= 2) {
                acquire(found, found);
                return;
            }
            hint_match = found;
        }
        if (tracked_lag && backed && history.position() >= next_fine) {
            next_fine = history.position() + rate / 100;
            const double local = fine.measure(history, static_cast<int>(std::round(tracked_lag)), 3, channels, false);
            const bool matches = local && std::abs(local - tracked_lag) <= 3;
            if (matches) follow(local);
            // Independent backing still reaches the mic at this lag, but the
            // room response can change gain or polarity without changing delay.
            mismatched_scans = matches && calibrated && model_fit < 0.20f ? mismatched_scans + 1 : 0;
            if (mismatched_scans >= 12) {
                acquire(local, local);
                return;
            }
        }
        const int coarse = search.scan(timed && reference_offset >= block);
        if (coarse == 0) return;
        const double measured = search.has_independent_reference()
            ? fine.measure(history, coarse, search.resolution(), channels, false) : 0;
        double lag = measured > 0 ? measured : coarse;
        if (search.quiet_return()) {
            // Speech harmonics can match the decimated monitor at a pitch period.
            // Require the full-rate waveform innovations at a causal return to match as well.
            lag = fine.measure(history, coarse, search.resolution(), channels, true);
            if (!lag || lag + search.resolution() < anchor) return;
        }
        const bool outside = !delay || lag < delay || lag >= delay + (partitions - 2) * block;
        if (delay && measured && tracked_lag && std::abs(measured - tracked_lag) <= 1.5) {
            // Follow slow clock drift even if the driver has already resampled it onto a nominal clock.
            follow(measured);
            pending_lag = 0;
            return;
        }
        if (delay && measured && !tracked_lag && !outside) {
            tracked_lag = measured;
            pending_lag = 0;
            return;
        }
        if (!outside && !(measured && tracked_lag)) { pending_lag = 0; return; }
        const double tolerance = search.quiet_return() ? 1.5 :
                                 measured && tracked_lag ? 2.0 : 2.0 * block;
        if (!pending_lag || history.position() - pending_time > rate / 4 || std::abs(lag - pending_lag) > tolerance) {
            pending_lag = lag;
            pending_time = history.position();
            return;
        }
        // Overlapping analysis windows can mistake adjacent pitches in a syllable for a quiet return.
        if (search.quiet_return() && history.position() - pending_time < 3 * rate / 100) return;
        pending_lag = 0;
        if (measured && tracked_lag && delay + measured - tracked_lag >= block) {
            // A transport step moves all taps together. Keep the learned room response.
            delay += measured - tracked_lag;
            tracked_lag = measured;
            expected_model_time = -1;
            return;
        }
        if (search.quiet_return()) quiet_learning_end = history.position() + rate / 2;
        acquire(lag, measured);
    }

    void acquire(double lag, double measured) {
        prior_path = -1;
        projection.reset();
        calibrated = false;
        model_fit = learning_confidence = 0;
        mismatched_scans = 0;
        tracked_lag = measured;
        delay = std::max(static_cast<double>(block), std::floor(lag) - 2 * block) + (lag - std::floor(lag));
        for (int c = 0; c < channels; ++c) {
            for (auto& weight : weights[c]) {
                std::fill(weight.real.begin(), weight.real.end(), 0);
                std::fill(weight.imag.begin(), weight.imag.end(), 0);
            }
        }
        age = 0;
        expected_model_time = -1;
    }

    void follow(double measured) {
        const double step = 0.65 * (measured - tracked_lag);
        delay = std::max(static_cast<double>(block), delay + step);
        tracked_lag += step;
    }

    void publish_meter() {
        int value = SM_AFC_NO_INPUT;
        if (meter_valid >= meter_frames / 2) {
            value = delay ? 0 : SM_AFC_ALIGNING;
            if (delay && meter_input > meter_frames * silence_power) {
                const double dB = 10 * std::log10(meter_input / std::max(meter_output, 1e-15));
                if (dB >= 1.5) value = static_cast<int>(std::min(60.0, std::round(dB)));
            }
        }
        status.store(value, std::memory_order_relaxed);
        meter_frames = meter_valid = 0;
        meter_input = meter_output = 0;
    }

    const int rate, block, channels;
    const float gain_step;
    const srf::FFT<float> fft;
    DelaySearch search;
    FineDelay fine;
    RenderHistory history;
    EchoProjection projection;
    std::array<std::vector<Spectrum>, 2> weights;
    Spectrum prediction, error;
    std::vector<float> reference_power;
    int64_t expected_model_time = -1, head = 0, next_scan = 0, next_fine = 0, pending_time = 0, quiet_learning_end = 0;
    double delay = 0, pending_lag = 0, tracked_lag = 0;
    double prior_path = -1, hint_match = 0;
    int64_t hint_until = 0, last_capture_frame = -1;
    int age = 0, valid = 0, constraint = 0, missing_time = 0;
    double reference_offset = 0, expected_output = no_time, anchor = 0;
    float mic_power = 0, residual_power = 0, prediction_power = 0, mic_prediction_cross = 0;
    float model_fit = 0, learning_confidence = 0;
    int mismatched_scans = 0;
    int meter_frames = 0, meter_valid = 0;
    double meter_input = 0, meter_output = 0;
    bool backed = false, timed = false, calibrated = false;
};

sm_afc* sm_afc_open(int sample_rate, int stereo_speakers) {
    if (sample_rate < 8000 || sample_rate > 384000) return nullptr;
    try {
        return new sm_afc(sample_rate, stereo_speakers ? 2 : 1);
    } catch (...) {
        return nullptr;
    }
}

void sm_afc_close(sm_afc* afc) {
    delete afc;
}

float sm_afc_mix(sm_afc* afc, const float* input, int input_frames, int input_stride,
                 float* left, int left_stride, float* right, int right_stride,
                 int frames, float* gain, float target_gain) {
    return sm_afc_mix_timed(afc, no_time, no_time, input, input_frames, input_stride, left, left_stride,
                            right, right_stride, frames, gain, target_gain);
}

int sm_afc_status(const sm_afc* afc) {
    return afc->status.load(std::memory_order_relaxed);
}

float sm_afc_mix_master(sm_afc* afc, const float* input, int input_frames, int input_stride,
                        float* left, int left_stride, float* right, int right_stride,
                        int frames, float* gain, float target_gain, const float* master) {
    return afc->mix(no_time, no_time, input, input ? input_frames : 0, input_stride, left, left_stride,
                    right, right_stride, frames, *gain, target_gain, master);
}

float sm_afc_mix_timed(sm_afc* afc, double input_time, double output_time,
                       const float* input, int input_frames, int input_stride, float* left, int left_stride,
                       float* right, int right_stride, int frames, float* gain, float target_gain) {
    return afc->mix(input_time, output_time, input, input ? input_frames : 0, input_stride, left, left_stride,
                    right, right_stride, frames, *gain, target_gain);
}
