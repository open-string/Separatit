#include "srf_stream.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <memory>

namespace {

using Handoff = std::unique_ptr<srf_handoff, decltype(&srf_handoff_close)>;
constexpr int block = 157;

bool check_live_signal(int delay_ms, bool late) {
    const int delay = delay_ms * 48;
    const int ready_at = delay + (late ? 25 * 48 : 0);
    Handoff h(srf_handoff_open(delay), srf_handoff_close);
    if (!h) return false;
    std::array<float, block> left{}, right{};
    std::array<float, block * 3> bridge{};
    int first_fade = -1, first_wet = -1;
    for (int start = 0; start < ready_at + 60 * 48; start += block) {
        const bool ready = start >= ready_at;
        for (int i = 0; i < block; ++i) {
            left[i] = 0.34f + 0.2f * std::sin(0.079f * (start + i));
            right[i] = -0.41f + 0.08f * std::sin(0.113f * (start + i));
        }
        if (!srf_handoff_prepare(h.get(), left.data(), right.data(), block, 1, 0, ready, bridge.data()))
            return first_fade >= ready_at && first_wet > first_fade && first_wet - first_fade <= 10 * 48;
        for (int i = 0; i < block; ++i) {
            const int frame = start + i;
            const float wet = bridge[i], l = bridge[block + i], r = bridge[2 * block + i];
            if (!(wet >= 0 && wet <= 1) || (!ready && wet != 0)) return false;
            // The dry contribution is the current sample with one gain applied
            // to both channels. It cannot overlap the delayed wet contribution.
            const float dry = l / left[i];
            if (!(dry >= 0 && dry <= 1) || std::abs(r - right[i] * dry) > 1e-6f ||
                (wet > 0 && (l != 0 || r != 0))) return false;
            if (!ready && frame >= 4 * 48 && dry != 1) return false;
            if (ready && first_fade < 0 && dry < 1) first_fade = frame;
            if (first_wet < 0 && wet > 0) first_wet = frame;
        }
    }
    return false;
}

bool check_cue_and_wet_fade() {
    constexpr int delay = 417 * 48;
    Handoff h(srf_handoff_open(delay), srf_handoff_close);
    if (!h) return false;
    std::array<float, block> dry{};
    std::array<float, block * 3> bridge{};
    dry.fill(0.75f);
    int first_cue = -1;
    bool wet_fading = false;
    float first_note = 0, second_note = 0;
    for (int start = 0; start < delay + 145 * 48; start += block) {
        const bool ready = start >= delay;
        if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 0, 1, ready, bridge.data()))
            return first_cue >= delay && wet_fading && first_note > 0.015f && second_note > 0.009f;
        for (int i = 0; i < block; ++i) {
            const float wet = bridge[i], cue = bridge[block + i];
            if ((!ready && (wet != 0 || cue != 0)) || bridge[2 * block + i] != cue ||
                !(std::abs(cue) < 0.06f) || !(wet >= 0 && wet <= 1)) return false;
            wet_fading |= wet > 0 && wet < 1;
            const int frame = start + i;
            if (cue != 0 && first_cue < 0) first_cue = frame;
            if (first_cue < 0) continue;
            if (frame - first_cue < 32 * 48) first_note = std::max(first_note, std::abs(cue));
            if (frame - first_cue >= 50 * 48) second_note = std::max(second_note, std::abs(cue));
        }
    }
    return false;
}

bool check_bypass_and_starvation() {
    Handoff h(srf_handoff_open(0), srf_handoff_close);
    if (!h) return false;
    std::array<float, block> dry{};
    std::array<float, block * 3> bridge{};
    dry.fill(0.5f);
    // Wet becomes unavailable just after the dry fade has begun.
    for (int i = 0; i < 3; ++i)
        if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 1, 0, 1, bridge.data())) return false;
    if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 1, 0, 0, bridge.data())) return false;
    for (int i = 0; i < block; ++i)
        if (bridge[i] != 0 || !(bridge[block + i] > 0 && bridge[block + i] <= 0.5f)) return false;
    return srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 0, 0, 0, bridge.data()) == 0;
}

} // namespace

int main() {
    for (int delay : {337, 417, 577, 1157}) {
        if (!check_live_signal(delay, false) || !check_live_signal(delay, true)) {
            std::fprintf(stderr, "Overlapping or altered source samples during the %d ms handoff\n", delay);
            return 1;
        }
    }
    if (!check_cue_and_wet_fade() || !check_bypass_and_starvation()) {
        std::fprintf(stderr, "Cue, wet fade, or bypass check failed\n");
        return 1;
    }
    return 0;
}
