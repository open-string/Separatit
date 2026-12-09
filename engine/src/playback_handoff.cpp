#include "srf_stream.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

namespace {

constexpr int frames_per_ms = 48;
constexpr int cue_frames = 104 * frames_per_ms;

struct Stereo {
    float left = 0, right = 0;
};

float clean(float sample) { return std::isfinite(sample) ? sample : 0; }

float smooth(float phase) { return phase * phase * (3 - 2 * phase); }

float bubble(int frame, int offset, int duration, float frequency) {
    const int age = frame - offset;
    if (age < 0 || age >= duration) return 0;
    const float t = float(age) / 48000;
    const float progress = float(age) / duration;
    const float attack = smooth(std::min(1.f, age / (4.f * frames_per_ms)));
    const float release = 1 - progress;
    const float phase = 6.28318530718f * (frequency * t + 780 * t * t);
    return attack * release * release * (std::sin(phase) + 0.06f * std::sin(2 * phase));
}

} // namespace

struct srf_handoff {
    explicit srf_handoff(int delay, bool retime_dry)
        : delay(delay), retime_dry(retime_dry), history(retime_dry ? size_t(delay) + 1 : 0), cue(cue_frames) {
        if (delay <= 350 * frames_per_ms) {
            period = 32 * frames_per_ms;
            step = 12 * frames_per_ms;
            overlap = 8 * frames_per_ms;
            wet_length = 16 * frames_per_ms;
        } else if (delay <= 700 * frames_per_ms) {
            period = 42 * frames_per_ms;
            step = 15 * frames_per_ms;
            overlap = 11 * frames_per_ms;
            wet_length = 24 * frames_per_ms;
        } else {
            period = 54 * frames_per_ms;
            step = 18 * frames_per_ms;
            overlap = 15 * frames_per_ms;
            wet_length = 30 * frames_per_ms;
        }
        for (int i = 0; i < cue_frames; ++i) {
            cue[i] = 0.031f * bubble(i, 0, 50 * frames_per_ms, 540)
                   + 0.025f * bubble(i, 32 * frames_per_ms, 72 * frames_per_ms, 810);
        }
    }

    const int delay;
    const bool retime_dry;
    std::vector<Stereo> history;
    std::vector<float> cue;
    int period, step, overlap, wet_length;
    int head = 0, lag = 0, next_lag = 0, wet_frames = 0;
    int64_t frames = 0, overlap_start = 0, next_step = 0;
    bool dry = true, finished = false;

    Stereo at(int lag_frames) const {
        if (lag_frames >= int(history.size())) return {};
        int i = head - lag_frames;
        if (i < 0) i += int(history.size());
        return history[size_t(i)];
    }

    // Move the lookback in small overlapping grains. Find a nearby match on
    // both channels so periodic material retains its pitch across boundaries.
    int choose_lag() const {
        const int search = 2 * frames_per_ms;
        const int target = lag + step;
        if (target + search >= delay) return delay;
        float best_score = 2;
        int best = target;
        for (int candidate = target - search; candidate <= target + search; candidate += 16) {
            float energy = 0, difference = 0;
            const int depth = std::min(6 * frames_per_ms, delay - candidate);
            for (int i = 1; i <= depth; i += 16) {
                const auto a = at(lag + i), b = at(candidate + i);
                const float dl = a.left - b.left, dr = a.right - b.right;
                difference += dl * dl + dr * dr;
                energy += a.left * a.left + a.right * a.right + b.left * b.left + b.right * b.right;
            }
            const float score = difference / (energy + 1e-10f) + 0.002f * std::abs(candidate - target) / search;
            if (score < best_score) { best_score = score; best = candidate; }
        }
        return best;
    }

    Stereo aligned_dry(Stereo sample) {
        history[size_t(head)] = sample;
        if (lag == next_lag && lag < delay && frames >= next_step) {
            next_lag = choose_lag();
            overlap_start = frames;
            next_step += period;
        }
        auto dry_sample = at(lag);
        if (lag != next_lag) {
            const int age = int(frames - overlap_start);
            const float blend = smooth(std::min(1.f, float(age) / overlap));
            const auto next = at(next_lag);
            dry_sample.left += (next.left - dry_sample.left) * blend;
            dry_sample.right += (next.right - dry_sample.right) * blend;
            if (age >= overlap) lag = next_lag;
        }
        head = (head + 1 == int(history.size())) ? 0 : head + 1;
        return dry_sample;
    }
};

srf_handoff* srf_handoff_open(int delay_samples, int retime_dry) {
    if (delay_samples < 0 || delay_samples > 480000) return nullptr;
    try {
        auto* handoff = new srf_handoff(delay_samples, retime_dry != 0);
        handoff->next_step = handoff->period;
        return handoff;
    } catch (...) { return nullptr; }
}

void srf_handoff_close(srf_handoff* h) { delete h; }

int srf_handoff_prepare(srf_handoff* h, const float* left, const float* right, int n,
                        int allow_dry, int play_cue, int wet_ready, float* out) {
    if (!h || h->finished || n <= 0) return 0;
    h->dry = h->dry && allow_dry;
    // Drain the one-shot cue even when the dry bridge was disabled by the mix.
    if (!h->dry && h->frames >= cue_frames) { h->finished = true; return 0; }
    for (int i = 0; i < n; ++i) {
        float wet = 1;
        const float cue = play_cue && h->frames < cue_frames ? h->cue[size_t(h->frames)] : 0;
        Stereo input{cue, cue};
        if (h->dry && !h->finished) {
            const Stereo dry_sample{clean(left[i]), clean(right[i])};
            const auto dry = h->retime_dry ? h->aligned_dry(dry_sample) : dry_sample;
            if (h->frames >= h->delay && (!h->retime_dry || h->lag == h->delay)) {
                if (!wet_ready) h->wet_frames = 0;
                else if (h->wet_frames < h->wet_length) ++h->wet_frames;
            }
            wet = smooth(float(h->wet_frames) / h->wet_length);
            const float dry_gain = (1 - wet) * smooth(std::min(1.f, h->frames / (4.f * frames_per_ms)));
            input.left += dry.left * dry_gain;
            input.right += dry.right * dry_gain;
            h->finished = h->wet_frames == h->wet_length && h->frames >= cue_frames;
        }
        out[i] = wet;
        out[n + i] = input.left;
        out[2 * n + i] = input.right;
        ++h->frames;
    }
    return 1;
}
