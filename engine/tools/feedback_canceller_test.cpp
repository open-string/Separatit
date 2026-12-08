#include "feedback_canceller.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <memory>
#include <vector>

namespace {

using Canceller = std::unique_ptr<sm_afc, decltype(&sm_afc_close)>;
constexpr int block = 127;
constexpr double pi = 3.14159265358979323846;

struct Noise {
    uint32_t state = 82;

    float sample() {
        state = state * 1664525u + 1013904223u;
        return static_cast<float>(state >> 8) / 8388608.0f - 1;
    }
};

bool preserves_clean_microphone(int rate, bool timed) {
    Canceller afc(sm_afc_open(rate, 0), sm_afc_close);
    if (!afc) return false;
    std::array<float, block> mic{}, out{};
    float gain = 0.85f;
    for (int time = 0; time < 3 * rate; time += block) {
        for (int i = 0; i < block; ++i) {
            const double seconds = static_cast<double>(time + i) / rate;
            const double pitch = 2 * pi * 223 * seconds;
            const double envelope = 0.5 + 0.5 * std::sin(2 * pi * 3.1 * seconds);
            mic[i] = seconds < 1 ? 0.42f * std::sin(pitch)
                : 0.12f * envelope * (std::sin(pitch) + 0.45 * std::sin(3 * pitch) + 0.15 * std::sin(5 * pitch));
        }
        out.fill(0);
        sm_afc_mix_timed(afc.get(), timed ? time - 863.25 : NAN, timed ? time : NAN,
                         mic.data(), block, 1, out.data(), 1, nullptr, 0, block, &gain, 0.85f);
        if (sm_afc_status(afc.get()) > 0) return false;
        for (int i = 0; i < block; ++i) {
            if (std::abs(out[i] - mic[i] * gain) > 1e-6f) return false;
        }
    }
    return true;
}

double feedback_tail(int rate, bool enabled, bool quiet = false) {
    Canceller afc(enabled ? sm_afc_open(rate, 0) : nullptr, sm_afc_close);
    if (enabled && !afc) return INFINITY;
    std::array<float, block> mic{}, out{};
    Noise noise;
    std::vector<float> speaker(5 * rate + block);
    const int direct = rate * 135 / 10000;
    const int reflected = rate * 191 / 10000;
    float gain = 1.35f;
    double energy = 0;
    for (int time = 0; time < 5 * rate; time += block) {
        for (int i = 0; i < block; ++i) {
            const int frame = time + i;
            const float voice = frame < rate * 7 / 10 ? (quiet ? 0.004f : 0.04f) * noise.sample() : 0;
            const float feedback = (frame >= direct ? 0.84f * speaker[frame - direct] : 0)
                                 + (frame >= reflected ? 0.16f * speaker[frame - reflected] : 0);
            const float ceiling = quiet ? 0.065f : 1.0f;
            mic[i] = std::clamp(voice + feedback, -ceiling, ceiling);
        }
        out.fill(0);
        if (afc) {
            const double adc = quiet ? time - rate * 0.009 : NAN;
            sm_afc_mix_timed(afc.get(), adc, quiet ? time : NAN, mic.data(), block, 1, out.data(), 1,
                             nullptr, 0, block, &gain, 1.35f);
        }
        else for (int i = 0; i < block; ++i) out[i] = std::clamp(gain * mic[i], -1.0f, 1.0f);
        std::copy(out.begin(), out.end(), speaker.begin() + time);
        if (time >= 4 * rate) {
            for (float sample : out) energy += sample * sample;
        }
    }
    return energy / rate;
}

bool follows_stereo_route(int rate) {
    Canceller afc(sm_afc_open(rate, 1), sm_afc_close);
    if (!afc) return false;
    Noise noise;
    std::array<float, block * 2> mic{}, mix{}, backing{};
    std::vector<float> speaker((6 * rate + block) * 2);
    float gain = 0.8f;
    double echo_energy = 0, error_energy = 0;
    for (int time = 0; time < 6 * rate; time += block) {
        const int delay = time < 2 * rate ? rate * 22 / 1000 : rate * 141 / 1000;
        for (int i = 0; i < block; ++i) {
            const int frame = time + i;
            const int past = std::max(0, frame - delay);
            const int reflection = std::max(0, past - rate * 4 / 1000);
            // Independent, nearly opposite speaker paths require both references.
            mic[i * 2] = 0.55f * speaker[past * 2] - 0.48f * speaker[past * 2 + 1]
                       + 0.12f * speaker[reflection * 2];
            backing[i * 2] = 0.20f * noise.sample();
            backing[i * 2 + 1] = 0.20f * noise.sample();
        }
        mix = backing;
        sm_afc_mix(afc.get(), mic.data(), block, 2, mix.data(), 2, mix.data() + 1, 2, block, &gain, 0.8f);
        std::copy(mix.begin(), mix.end(), speaker.begin() + time * 2);
        if (time < 5 * rate) continue;
        for (int i = 0; i < block; ++i) {
            const float echo = mic[i * 2] * gain;
            const float error = mix[i * 2] - backing[i * 2];
            echo_energy += echo * echo;
            error_energy += error * error;
        }
    }

    // A short capture read must keep the unfilled part of the render block dry.
    mix = backing;
    constexpr int short_read = block / 3;
    sm_afc_mix(afc.get(), mic.data(), short_read, 2, mix.data(), 2, mix.data() + 1, 2, block, &gain, 0.8f);
    const bool dry_tail = std::equal(mix.begin() + short_read * 2, mix.end(), backing.begin() + short_read * 2);
    return dry_tail && echo_energy > 0 && error_energy < 0.15 * echo_energy;
}

struct Reduction {
    double before = 0, after = 0;

    void add(float mic, float residual) {
        before += mic * mic;
        after += residual * residual;
    }
    double db() const { return 10 * std::log10((before + 1e-15) / (after + 1e-15)); }
};

float interpolate(const std::vector<float>& signal, double time) {
    if (time < 0) return 0;
    const int frame = static_cast<int>(time);
    const float fraction = static_cast<float>(time - frame);
    return signal[frame] + fraction * (signal[frame + 1] - signal[frame]);
}

bool preserves_voice_with_speaker_return(int rate) {
    Canceller afc(sm_afc_open(rate, 1), sm_afc_close);
    if (!afc) return false;
    constexpr std::array packet_sizes{128, 5, 63, 255, 1, 96, 127, 32};
    std::array<float, 255> mic{}, voice{}, left{}, right{}, backing_left{};
    std::vector<float> played_left(10 * rate + left.size()), played_right(played_left.size());
    Noise noise;
    float gain = 0.65f, color_left = 0, color_right = 0, previous_noise = 0;
    double pitch = 0, voice_cross = 0;
    Reduction warm, talking, monitor_only, removed, recovered;
    for (int time = 0, packet = 0; time < 10 * rate; ++packet) {
        const int count = std::min(packet_sizes[packet % packet_sizes.size()], 10 * rate - time);
        for (int i = 0; i < count; ++i) {
            const double t = static_cast<double>(time + i) / rate;
            const double syllable = std::fmod(t * 3.7, 1.0);
            pitch += 2 * pi * (173 + 38 * std::sin(2 * pi * 0.7 * t)) / rate;
            const float hiss = noise.sample();
            // A pitched vowel followed by unvoiced consonants, independent of the backing.
            const double vowel = std::sin(pi * std::min(1.0, syllable / 0.78));
            const double fricative = std::sin(pi * std::clamp((syllable - 0.65) / 0.35, 0.0, 1.0));
            voice[i] = t >= 2 && t < 8 ? 0.18 * vowel * vowel * (std::sin(pitch) + 0.4 * std::sin(3 * pitch))
                + 0.045 * fricative * fricative * (hiss - previous_noise) : 0;
            previous_noise = hiss;
            color_left = 0.65f * color_left + 0.35f * noise.sample();
            color_right = 0.65f * color_right + 0.35f * noise.sample();
            const bool music = t < 4 || t >= 6;
            backing_left[i] = left[i] = music ? 0.12f * color_left : 0;
            right[i] = music ? 0.12f * color_right : 0;
            const double past = time + i - 0.01925 * rate;
            const float echo = 0.44f * interpolate(played_left, past) + 0.22f * interpolate(played_right, past - 37)
                             - 0.12f * interpolate(played_left, past - 151);
            // Remove the return while speaking, then restore it at the same delay with different polarity.
            const float path_gain = t < 6 ? 1.0f : t < 8 ? 0.0f : -0.6f;
            mic[i] = voice[i] + path_gain * echo;
        }
        sm_afc_mix_timed(afc.get(), time - rate * 0.013, time, mic.data(), count, 1,
                         left.data(), 1, right.data(), 1, count, &gain, gain);
        for (int i = 0; i < count; ++i) {
            const int frame = time + i;
            played_left[frame] = left[i];
            played_right[frame] = right[i];
            const float monitored = (left[i] - backing_left[i]) / gain;
            const float error = monitored - voice[i];
            if (frame >= rate && frame < 2 * rate) warm.add(mic[i], monitored);
            if (frame >= 2 * rate && frame < 4 * rate) {
                talking.add(voice[i], error);
                voice_cross += voice[i] * monitored;
            }
            if (frame >= 4 * rate && frame < 6 * rate) monitor_only.add(voice[i], error);
            if (frame >= 6 * rate && frame < 8 * rate) removed.add(voice[i], error);
            if (frame >= 9 * rate) recovered.add(mic[i], monitored);
        }
        time += count;
    }
    const double voice_gain = 20 * std::log10(voice_cross / talking.before);
    std::printf("%d Hz voice SNR %.1f dB (gain %+.2f dB), music stopped %.1f dB, return removed %.1f dB; "
                "echo-only reduction %.1f dB before speech, %.1f dB after path change\n",
                rate, talking.db(), voice_gain, monitor_only.db(), removed.db(), warm.db(), recovered.db());
    return talking.db() > 18 && std::abs(voice_gain) < 0.5 && monitor_only.db() > 15 && removed.db() > 22
        && warm.db() > 15 && recovered.db() > 10;
}

// Build the microphone from frames actually sent to the DAC, on its own ADC timeline.
// Bursts of timing jitter, fractional clock drift and an acoustic-path step are independent.
bool follows_device_clock(int rate) {
    Canceller afc(sm_afc_open(rate, 0), sm_afc_close);
    if (!afc) return false;
    const int sizes[] = {127, 47, 256, 96, 319, 80, 63, 192};
    const int packet_offsets[] = {0, 91, -64, 218, -113, 25, -39, 145};
    std::array<float, 319> mic{}, backing{}, output{};
    std::vector<float> speaker(12 * rate);
    Reduction jitter, step, recovered, returned;
    int epoch = 0, packet = 0, elapsed = 0;
    bool heard_gap = false, false_reduction = false, saw_reduction = false;
    float gain = 0.65f;
    Noise noise;
    for (int dac = 0; elapsed < 10 * rate; ++packet) {
        const int count = sizes[packet % 8];
        const double seconds = static_cast<double>(elapsed) / rate;
        // About 160 ppm between timestamps, a fractional sample, and a different input age each packet.
        const double lead = rate * 0.030 + packet_offsets[packet % 8] + 0.37 + std::fmod(elapsed * 0.00016, 64.0);
        // A further 60 ppm of physical drift is invisible to both timestamp streams.
        const double path = (seconds < 4 ? rate * 0.003 : rate * 0.009) + elapsed * 0.00006;
        if (!epoch && seconds >= 7) {
            dac += 1024; // Dropped DAC callback and a restarted hardware timestamp.
            epoch = dac;
        }
        const bool gap = seconds >= 6 && seconds < 6.6;
        for (int i = 0; i < count; ++i) {
            const double past = dac + i - lead - path;
            mic[i] = 0.62f * interpolate(speaker, past) + 0.16f * interpolate(speaker, past - 97);
            backing[i] = output[i] = 0.2f * noise.sample();
        }
        // One missing timestamp must not discard a good path.
        const double adc_stamp = packet % 97 == 96 ? NAN : dac - epoch - lead;
        sm_afc_mix_timed(afc.get(), adc_stamp, dac - epoch, gap ? nullptr : mic.data(), gap ? 0 : count,
                         1, output.data(), 1, nullptr, 0, count, &gain, gain);
        const int state = sm_afc_status(afc.get());
        if (seconds > 6.4 && seconds < 6.6) heard_gap |= state == SM_AFC_NO_INPUT;
        if (seconds > 2 && seconds < 3.9) saw_reduction |= state >= 6;
        for (int i = 0; i < count; ++i) {
            speaker[dac + i] = output[i];
            const float residual = output[i] - backing[i];
            if (gap) false_reduction |= output[i] != backing[i];
            if (seconds >= 2 && seconds < 3.9) jitter.add(mic[i] * gain, residual);
            if (seconds >= 4.65 && seconds < 5.65) step.add(mic[i] * gain, residual);
            if (seconds >= 6.65 && seconds < 6.95) recovered.add(mic[i] * gain, residual);
            if (seconds >= 8.2 && seconds < 10) returned.add(mic[i] * gain, residual);
        }
        elapsed += count;
        dac += count;
    }
    std::printf("%d Hz jitter %.1f dB; acoustic step %.1f dB; after input gap %.1f dB; new clock epoch %.1f dB\n",
                rate, jitter.db(), step.db(), recovered.db(), returned.db());
    return heard_gap && !false_reduction && saw_reduction && jitter.db() > 10 && step.db() > 8
        && recovered.db() > 8 && returned.db() > 8;
}

bool survives_missing_timestamps() {
    constexpr int rate = 48000, frames = 96;
    Canceller afc(sm_afc_open(rate, 0), sm_afc_close);
    if (!afc) return false;
    Noise noise;
    std::array<float, frames> mic{}, playback{};
    float gain = 0.75f;
    for (int packet = 0; packet < 1200; ++packet) {
        const bool no_clock = packet >= 350 && packet < 700;
        const bool no_mic = packet >= 400 && packet < 650;
        const double dac = packet * frames + (packet >= 900 ? -1234567.0 : 0.0);
        for (int i = 0; i < frames; ++i) mic[i] = noise.sample() * 0.012f;
        playback.fill(0);
        sm_afc_mix_timed(afc.get(), no_clock ? NAN : dac - 980.25, no_clock ? NAN : dac,
                         no_mic ? nullptr : mic.data(), frames, 1, playback.data(), 1, nullptr, 0, frames, &gain, gain);
        for (int i = 0; i < frames; ++i) {
            if (playback[i] != (no_mic ? 0.0f : mic[i] * gain)) return false;
        }
        if (packet == 620 && sm_afc_status(afc.get()) != SM_AFC_NO_INPUT) return false;
    }
    return sm_afc_status(afc.get()) == SM_AFC_ALIGNING;
}

} // namespace

int main() {
    if (!survives_missing_timestamps()) {
        std::fprintf(stderr, "Missing clocks or capture produced stale audio or status.\n");
        return 1;
    }
    for (int rate : {44100, 48000}) {
        if (!preserves_clean_microphone(rate, false) || !preserves_clean_microphone(rate, true)) {
            std::fprintf(stderr, "%d Hz: AFC changed a microphone signal with no acoustic return.\n", rate);
            return 1;
        }
        if (!preserves_voice_with_speaker_return(rate)) {
            std::fprintf(stderr, "%d Hz: AFC damaged near-end speech or failed to recover the speaker path.\n", rate);
            return 1;
        }
        const double bypass = feedback_tail(rate, false);
        const double processed = feedback_tail(rate, true);
        if (bypass < 0.1 || !(processed < 0.01 * bypass)) {
            std::fprintf(stderr, "%d Hz: feedback tail energy was %.6f with AFC and %.6f without.\n", rate, processed, bypass);
            return 1;
        }
        const double quiet_bypass = feedback_tail(rate, false, true);
        const double quiet_afc = feedback_tail(rate, true, true);
        std::printf("%d Hz quiet mic-only ring %.1f dB\n", rate,
                    10 * std::log10((quiet_bypass + 1e-15) / (quiet_afc + 1e-15)));
        if (quiet_bypass < 0.001 || quiet_afc > 0.1 * quiet_bypass) return 1;
        if (!follows_device_clock(rate)) {
            std::fprintf(stderr, "%d Hz: AFC lost the DAC reference under timing jitter or reported stale suppression.\n", rate);
            return 1;
        }
        if (!follows_stereo_route(rate)) {
            std::fprintf(stderr, "%d Hz: AFC failed to track a stereo delay change or handle short mic input.\n", rate);
            return 1;
        }
    }
    return 0;
}
