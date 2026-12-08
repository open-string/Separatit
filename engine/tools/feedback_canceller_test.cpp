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

bool preserves_clean_microphone(int rate) {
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
        sm_afc_mix(afc.get(), mic.data(), block, 1, out.data(), 1, nullptr, 0, block, &gain, 0.85f);
        for (int i = 0; i < block; ++i) {
            if (std::abs(out[i] - mic[i] * gain) > 1e-6f) return false;
        }
    }
    return true;
}

double feedback_tail(int rate, bool enabled) {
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
            const float voice = frame < rate * 7 / 10 ? 0.04f * noise.sample() : 0;
            const float feedback = (frame >= direct ? 0.84f * speaker[frame - direct] : 0)
                                 + (frame >= reflected ? 0.16f * speaker[frame - reflected] : 0);
            mic[i] = std::clamp(voice + feedback, -1.0f, 1.0f);
        }
        out.fill(0);
        if (afc) sm_afc_mix(afc.get(), mic.data(), block, 1, out.data(), 1, nullptr, 0, block, &gain, 1.35f);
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

} // namespace

int main() {
    for (int rate : {44100, 48000}) {
        if (!preserves_clean_microphone(rate)) {
            std::fprintf(stderr, "%d Hz: AFC changed a microphone signal with no acoustic return.\n", rate);
            return 1;
        }
        const double bypass = feedback_tail(rate, false);
        const double processed = feedback_tail(rate, true);
        if (bypass < 0.1 || !(processed < 0.01 * bypass)) {
            std::fprintf(stderr, "%d Hz: feedback tail energy was %.6f with AFC and %.6f without.\n", rate, processed, bypass);
            return 1;
        }
        if (!follows_stereo_route(rate)) {
            std::fprintf(stderr, "%d Hz: AFC failed to track a stereo delay change or handle short mic input.\n", rate);
            return 1;
        }
    }
    return 0;
}
