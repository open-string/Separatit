#include "feedback_canceller.h"
#include "fft.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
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
          history_(power_of_two(max_lag_ + delay_window)),
          prefix_(max_lag_ + delay_window + 1), scores_(max_lag_ + 1) {
        for (auto& snapshot : reference_) snapshot.resize(max_lag_ + delay_window);
    }

    void observe(float mic, const Playback& playback) {
        mic_sum_ += mic;
        mic_power_ += mic * mic;
        for (int c = 0; c < channels_; ++c) {
            mixed_sum_[c] += playback.mixed[c];
            backing_sum_[c] += playback.backing[c];
        }
        if (++samples_ != stride_) return;

        const auto index = static_cast<size_t>(decimated_++);
        const float mic_now = mic_sum_ / stride_;
        mic_[index % delay_window] = mic_now - 0.95f * last_mic_;
        level_[index % level_.size()] = mic_power_ / stride_;
        last_mic_ = mic_now;
        auto& frame = history_[index & (history_.size() - 1)];
        for (int c = 0; c < channels_; ++c) {
            const float mixed_now = mixed_sum_[c] / stride_;
            const float backing_now = backing_sum_[c] / stride_;
            frame.mixed[c] = mixed_now - 0.95f * last_mixed_[c];
            frame.backing[c] = backing_now - 0.95f * last_backing_[c];
            last_mixed_[c] = mixed_now;
            last_backing_[c] = backing_now;
            if (std::abs(frame.backing[c]) > 1e-5f) last_backing_time_ = decimated_;
        }
        mic_sum_ = mic_power_ = 0;
        mixed_sum_ = backing_sum_ = {};
        samples_ = 0;
    }

    bool allow_return_learning() const {
        return last_sustained_ != 0 && decimated_ - last_sustained_ < search_rate / 5;
    }

    // Spread the search over several audio blocks to keep callback cost bounded.
    int scan() {
        if (next_lag_ == 0 && !snapshot()) return 0;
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
        if (best_score_ < 0.18f) return 0;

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
    bool snapshot() {
        if (decimated_ < delay_window + 2 * delay_cluster + min_lag_) return false;
        const bool sustained = has_sustained_level();
        if (sustained) last_sustained_ = decimated_;
        // A backing track gives an independent reference. A mic-only mix is
        // the mic signal itself, so only use it to identify a sustained ring.
        const bool has_backing = last_backing_time_ != 0 && decimated_ - last_backing_time_ < max_lag_ + delay_window;
        if (!has_backing && !sustained) return false;
        searching_return_ = sustained;
        mic_energy_ = 0;
        for (int i = 0; i < delay_window; ++i) {
            const float sample = mic_[(decimated_ - delay_window + i) % delay_window];
            snapshot_[i] = sample;
            mic_energy_ += sample * sample;
        }
        const bool growing = sustained && has_growing_level();
        if (mic_energy_ < delay_window * silence_power || (!has_innovation() && !growing)) return false;

        for (int i = 0; i < max_lag_ + delay_window; ++i) {
            const auto time = decimated_ - max_lag_ - delay_window + i;
            const Playback frame = time >= 0 ? history_[static_cast<size_t>(time) & (history_.size() - 1)] : Playback{};
            const auto& reference = searching_return_ ? frame.mixed : frame.backing;
            for (int c = 0; c < channels_; ++c) {
                reference_[c][i] = reference[c];
                prefix_[i + 1][c] = prefix_[i][c] + reference[c] * reference[c];
            }
        }
        search_limit_ = static_cast<int>(std::min<int64_t>(max_lag_, decimated_ - delay_window));
        next_lag_ = min_lag_;
        best_score_ = 0;
        return true;
    }

    bool has_sustained_level() const {
        constexpr int segment = delay_window / 6;
        for (int offset = 0; offset < delay_window; offset += segment) {
            float power = 0;
            for (int i = 0; i < segment; ++i) {
                power += level_[(decimated_ - delay_window + offset + i) % level_.size()];
            }
            if (power < segment * (0.16f * 0.16f)) return false;
        }
        return true;
    }

    bool has_growing_level() {
        if (decimated_ < 3 * delay_window) return false;
        // Compare successive windows, long enough to average over a low note.
        // This catches a ringing tone as it grows without training on a held note.
        std::array<float, 3> energy{};
        for (int i = 0; i < delay_window; ++i) {
            for (int window = 0; window < 3; ++window) {
                energy[window] += level_[(decimated_ - (3 - window) * delay_window + i) % level_.size()];
            }
        }
        if (energy[0] > delay_window * (0.10f * 0.10f) &&
            energy[1] > 1.02f * energy[0] && energy[2] > 1.02f * energy[1] &&
            energy[2] > 1.12f * energy[0]) {
            last_growth_ = decimated_;
        }
        return last_growth_ != 0 && decimated_ - last_growth_ < search_rate / 4;
    }

    bool has_innovation() const {
        // A periodic mic signal can correlate with its own monitor even when
        // there's no return path. Require energy that a short predictor cannot explain.
        double signal = 0, previous = 0, older = 0, cross = 0, first = 0, second = 0;
        for (int i = 2; i < delay_window; ++i) {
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
    std::array<float, delay_window> mic_{}, snapshot_{};
    std::array<float, 3 * delay_window> level_{};
    Speakers mixed_sum_{}, backing_sum_{}, last_mixed_{}, last_backing_{};
    int64_t decimated_ = 0, last_backing_time_ = 0, last_sustained_ = 0, last_growth_ = 0;
    int samples_ = 0, search_limit_ = 0, next_lag_ = 0, best_lag_ = 0;
    float mic_sum_ = 0, mic_power_ = 0, last_mic_ = 0, mic_energy_ = 0, best_score_ = 0;
    bool searching_return_ = false;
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

struct SpeakerFilter {
    explicit SpeakerFilter(int fft_size)
        : reference(partitions, Spectrum(fft_size)), weights(partitions, Spectrum(fft_size)) {}

    void reset() {
        for (auto& weight : weights) {
            std::fill(weight.real.begin(), weight.real.end(), 0);
            std::fill(weight.imag.begin(), weight.imag.end(), 0);
        }
    }

    std::vector<Spectrum> reference, weights;
};

} // namespace

struct sm_afc {
    sm_afc(int rate, int channels)
        : block(power_of_two(std::max(16, (rate + 749) / 750))), channels(channels),
          gain_step(1.0f / (0.004f * rate)), fft(2 * block), search(rate, block, channels),
          history(power_of_two(rate / 2 + 2 * block)),
          prediction(2 * block), error(2 * block), reference_power(block + 1), mic(block) {
        speakers.reserve(channels);
        for (int c = 0; c < channels; ++c) speakers.emplace_back(2 * block);
    }

    float mix(const float* input, int input_frames, int input_stride, float* left, int left_stride,
              float* right, int right_stride, int frames, float& gain, float target) {
        float peak = 0;
        for (int offset = 0; offset < frames;) {
            if (phase == 0 && delay != 0) predict();
            const int count = std::min(block - phase, frames - offset);
            const int live = std::clamp(input_frames - offset, 0, count);
            float cross = 0, estimate_energy = 0;
            for (int i = 0; i < live; ++i) {
                const int index = phase + i;
                mic[index] = limit(input[(offset + i) * input_stride]);
                if (mic[index] == 0) continue;
                const float estimate = prediction.real[block + index];
                cross += mic[index] * estimate;
                estimate_energy += estimate * estimate;
            }
            // Project only as much as the mic supports. A stale filter can never
            // add energy to this segment, including during capture gaps.
            const float strength = std::clamp(cross / (estimate_energy + 1e-12f), 0.0f, 1.0f);
            for (int i = 0; i < count; ++i) {
                const int index = phase + i;
                const float raw = i < live ? mic[index] : 0.0f;
                // Some capture APIs pad missing input with zeros.
                const bool captured = raw != 0;
                const float estimate = prediction.real[block + index];
                const float residual = captured ? raw - strength * estimate : 0.0f;
                error.real[block + index] = captured ? raw - estimate : 0.0f;
                if (captured) {
                    mic_power += raw * raw;
                    residual_power += residual * residual;
                    prediction_power += estimate * estimate;
                    ++valid;
                }

                gain += std::clamp(target - gain, -gain_step, gain_step);
                const float monitored = residual * gain;
                auto& l = left[(offset + i) * left_stride];
                Playback playback;
                playback.backing[0] = limit(l);
                l = limit(l + monitored);
                playback.mixed[0] = l;
                if (right) {
                    auto& r = right[(offset + i) * right_stride];
                    const float backing_right = limit(r);
                    r = limit(r + monitored);
                    if (channels == 2) {
                        playback.mixed[1] = r;
                        playback.backing[1] = backing_right;
                    } else {
                        playback.mixed[0] = 0.5f * (l + r);
                        playback.backing[0] = 0.5f * (playback.backing[0] + backing_right);
                    }
                }
                history[static_cast<size_t>(position++) & (history.size() - 1)] = playback;
                search.observe(raw, playback);
                peak = std::max(peak, std::abs(monitored));
            }
            offset += count;
            phase += count;
            if (phase == block) finish_block();
        }
        return peak;
    }

private:
    void transform(Spectrum& spectrum, bool inverse) const {
        fft.run(spectrum.real.data(), spectrum.imag.data(), inverse);
    }

    void predict() {
        // Overlap-save with a reference at least one block old. Every predicted
        // sample is ready before mixing the corresponding live mic sample.
        head = (head + 1) % partitions;
        const int64_t start = position - delay - block;
        std::fill(prediction.real.begin(), prediction.real.end(), 0);
        std::fill(prediction.imag.begin(), prediction.imag.end(), 0);
        std::fill(reference_power.begin(), reference_power.end(), 0);
        float backing_energy = 0, speaker_energy = 0;
        for (int c = 0; c < channels; ++c) {
            auto& filter = speakers[c];
            auto& current = filter.reference[head];
            for (int i = 0; i < 2 * block; ++i) {
                const auto time = start + i;
                const Playback frame = time >= 0 ? history[static_cast<size_t>(time) & (history.size() - 1)] : Playback{};
                current.real[i] = frame.mixed[c];
                speaker_energy += frame.mixed[c] * frame.mixed[c];
                backing_energy += frame.backing[c] * frame.backing[c];
            }
            std::fill(current.imag.begin(), current.imag.end(), 0);
            transform(current, false);
            for (int p = 0; p < active_partitions(); ++p) {
                const auto& ref = filter.reference[(head - p + partitions) % partitions];
                const auto& weight = filter.weights[p];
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
        backed = backing_energy > 0.08f * speaker_energy;
    }

    int active_partitions() const { return std::min(age + 1, partitions); }

    void adapt() {
        if (valid < block / 2 || mic_power < block * silence_power) return;
        if (!backed && !search.allow_return_learning()) return;
        // Slow learning during double talk, where the part not explained by
        // the speaker model has more energy than the estimated return.
        const float learning = age < 4 * partitions ? 0.55f :
            0.40f * std::clamp(prediction_power / (residual_power + 1e-10f), 0.08f, 1.0f);
        std::fill_n(error.real.begin(), block, 0);
        std::fill(error.imag.begin(), error.imag.end(), 0);
        transform(error, false);
        for (int k = 0; k <= block; ++k) {
            const float scale = learning / (reference_power[k] + 0.0001f * block);
            error.real[k] *= scale;
            error.imag[k] *= scale;
        }
        for (auto& filter : speakers) {
            for (int p = 0; p < active_partitions(); ++p) {
                const auto& ref = filter.reference[(head - p + partitions) % partitions];
                auto& weight = filter.weights[p];
                for (int k = 0; k <= block; ++k) {
                    const float xr = ref.real[k], xi = ref.imag[k];
                    const float er = error.real[k], ei = error.imag[k];
                    weight.real[k] += xr * er + xi * ei;
                    weight.imag[k] += xr * ei - xi * er;
                }
            }
            constrain(filter.weights[0]);
            constrain(filter.weights[1 + constraint]);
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

    void finish_block() {
        if (delay != 0) {
            adapt();
            age = std::min(age + 1, 4 * partitions);
        }
        const int lag = search.scan();
        if (lag != 0) {
            const bool outside_filter = delay == 0 || lag < delay || lag >= delay + (partitions - 2) * block;
            if (outside_filter && pending_lag != 0 && std::abs(lag - pending_lag) <= 2 * block) {
                // Leave space ahead of the largest peak for an earlier direct path.
                delay = std::max(block, lag - 2 * block);
                for (auto& filter : speakers) filter.reset();
                age = 0;
                pending_lag = 0;
            } else {
                pending_lag = outside_filter ? lag : 0;
            }
        }
        phase = valid = 0;
        mic_power = residual_power = prediction_power = 0;
    }

    const int block, channels;
    const float gain_step;
    const srf::FFT<float> fft;
    DelaySearch search;
    std::vector<Playback> history;
    std::vector<SpeakerFilter> speakers;
    Spectrum prediction, error;
    std::vector<float> reference_power, mic;
    int64_t position = 0;
    int phase = 0, delay = 0, pending_lag = 0, age = 0, head = 0, valid = 0, constraint = 0;
    float mic_power = 0, residual_power = 0, prediction_power = 0;
    bool backed = false;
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
    return afc->mix(input, input ? input_frames : 0, input_stride, left, left_stride,
                    right, right_stride, frames, *gain, target_gain);
}
