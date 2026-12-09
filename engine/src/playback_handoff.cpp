#include "srf_stream.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

namespace {

constexpr int frames_per_ms = 48;
constexpr int cue_frames = 104 * frames_per_ms;

float clean(float sample) { return std::isfinite(sample) ? sample : 0; }
float smooth(float phase) { return phase * phase * (3 - 2 * phase); }

float bubble(int frame, int offset, int duration, float frequency) {
    const int age = frame - offset;
    if (age < 0 || age >= duration) return 0;
    const float t = float(age) / 48000;
    const float release = 1 - float(age) / duration;
    const float attack = smooth(std::min(1.f, age / (4.f * frames_per_ms)));
    const float phase = 6.28318530718f * (frequency * t + 780 * t * t);
    return attack * release * release * (std::sin(phase) + 0.06f * std::sin(2 * phase));
}

} // namespace

struct srf_handoff {
    explicit srf_handoff(int delay) : delay(delay) {
        if (delay <= 350 * frames_per_ms) {
            dry_fade = 6 * frames_per_ms;
            wet_fade = 10 * frames_per_ms;
        } else if (delay <= 700 * frames_per_ms) {
            dry_fade = 8 * frames_per_ms;
            wet_fade = 12 * frames_per_ms;
        } else {
            dry_fade = 10 * frames_per_ms;
            wet_fade = 16 * frames_per_ms;
        }
        for (size_t i = 0; i < cue.size(); ++i) {
            cue[i] = 0.031f * bubble(int(i), 0, 50 * frames_per_ms, 540)
                   + 0.025f * bubble(int(i), 32 * frames_per_ms, 72 * frames_per_ms, 810);
        }
    }

    const int delay;
    int dry_fade, wet_fade;
    int64_t frames = 0;
    int ready_frames = 0;
    int cue_index = -1;
    float dry_gain = 0;
    bool dry = true, settled = false;
    std::array<float, cue_frames> cue;
};

srf_handoff* srf_handoff_open(int delay_samples) {
    if (delay_samples < 0 || delay_samples > 480000) return nullptr;
    try { return new srf_handoff(delay_samples); }
    catch (...) { return nullptr; }
}

void srf_handoff_close(srf_handoff* h) { delete h; }

int srf_handoff_prepare(srf_handoff* h, const float* left, const float* right, int n,
                        int allow_dry, int play_cue, int wet_ready, float* out) {
    if (!h || n <= 0 || (h->settled && (!play_cue || h->cue_index >= cue_frames))) return 0;
    h->dry = h->dry && allow_dry;
    // A recording or direct output uses the engine as-is.
    if (!h->dry && !play_cue) {
        h->settled = true;
        return 0;
    }

    constexpr int ready_guard = 6 * frames_per_ms;
    constexpr float dry_slew = 1.f / (4 * frames_per_ms);
    const int dry_fade = h->dry ? h->dry_fade : 0;
    const int end = dry_fade + h->wet_fade;
    for (int i = 0; i < n; ++i, ++h->frames) {
        float wet = 1;
        float dry = 0;
        if (!h->settled) {
            if (h->frames >= h->delay && wet_ready) ++h->ready_frames;
            else h->ready_frames = 0;
            const int transition = std::max(0, h->ready_frames - ready_guard);
            if (transition > 0 && play_cue && h->cue_index < 0) h->cue_index = 0;

            // A dry sample always comes from this frame. Only one copy of
            // the program can have nonzero gain when the two clocks differ.
            if (h->dry && transition < dry_fade) {
                const float target = 1 - smooth(float(transition) / dry_fade);
                h->dry_gain = transition > 0 ? target : std::min(target, h->dry_gain + dry_slew);
                dry = h->dry_gain;
                wet = 0;
            } else {
                h->dry_gain = 0;
                const float phase = std::clamp(float(transition - dry_fade) / h->wet_fade, 0.f, 1.f);
                wet = smooth(phase);
            }
            h->settled = transition >= end;
        }
        const float cue = play_cue && h->cue_index >= 0 && h->cue_index < cue_frames
            ? h->cue[size_t(h->cue_index++)] : 0;
        out[i] = wet;
        out[n + i] = clean(left[i]) * dry + cue;
        out[2 * n + i] = clean(right[i]) * dry + cue;
    }
    return 1;
}
