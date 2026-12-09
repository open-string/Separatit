#include "srf_stream.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <memory>

namespace {

using Handoff = std::unique_ptr<srf_handoff, decltype(&srf_handoff_close)>;
constexpr int rate = 48000;
constexpr int block = 157;

bool check_transition(int delay_ms, int budget_ms) {
    const int delay = delay_ms * 48;
    Handoff h(srf_handoff_open(delay), srf_handoff_close);
    if (!h) return false;
    std::array<float, block> left{}, right{};
    std::array<float, 3 * block> bridge{};
    // Constant, different left and right values expose accidental silence,
    // gain changes or channel swaps throughout every dry and wet crossfade.
    left.fill(0.31f);
    right.fill(-0.23f);
    constexpr int disabled_until = 900;
    bool used_wet = false, interrupted = false;
    for (int start = 0; start < budget_ms * 48; start += block) {
        const bool interrupt = used_wet && !interrupted;
        const int available = start >= disabled_until * 48 && !interrupt;
        interrupted |= interrupt;
        if (!srf_handoff_prepare(h.get(), left.data(), right.data(), block, 1, 0, available, bridge.data()))
            return used_wet && interrupted;
        for (int f = 0; f < block; ++f) {
            const int frame = start + f;
            const float gain = bridge[f];
            if (!(gain >= 0 && gain <= 1)) return false;
            if ((!available || frame < delay) && gain != 0) return false;
            used_wet |= gain > 0;
            if (frame < 4 * 48) continue;
            const float output_l = 0.31f * gain + bridge[block + f];
            const float output_r = -0.23f * gain + bridge[2 * block + f];
            if (std::abs(output_l - 0.31f) > 1e-6f || std::abs(output_r + 0.23f) > 1e-6f) return false;
        }
    }
    return false;
}

bool check_cue(bool enabled) {
    Handoff h(srf_handoff_open(577 * 48), srf_handoff_close);
    if (!h) return false;
    std::array<float, block> dry{};
    std::array<float, block * 3> bridge{};
    dry.fill(0.75f);
    float first_note = 0, second_note = 0;
    for (int start = 0; start < rate; start += block) {
        const int active = srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 0, enabled, 0, bridge.data());
        if (!active) {
            return start >= 104 * 48 && (enabled ? first_note > 0.015f && second_note > 0.009f
                                                  : first_note == 0 && second_note == 0);
        }
        for (int f = 0; f < block; ++f) {
            const int frame = start + f;
            const float sample = bridge[block + f];
            if (bridge[f] != 1 || bridge[2 * block + f] != sample || !(std::abs(sample) < 0.06f)) return false;
            if ((frame == 0 || frame >= 104 * 48) && sample != 0) return false;
            if (frame < 32 * 48) first_note = std::max(first_note, std::abs(sample));
            if (frame >= 51 * 48) second_note = std::max(second_note, std::abs(sample));
        }
    }
    return false;
}

bool check_disable_dry() {
    Handoff h(srf_handoff_open(577 * 48), srf_handoff_close);
    std::array<float, block> dry{};
    std::array<float, block * 3> bridge{};
    dry.fill(0.75f);
    if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 1, 0, 0, bridge.data())) return false;
    if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 0, 0, 0, bridge.data())) return false;
    if (!srf_handoff_prepare(h.get(), dry.data(), dry.data(), block, 1, 0, 0, bridge.data())) return false;
    for (int i = 0; i < block; ++i)
        if (bridge[i] != 1 || bridge[block + i] != 0 || bridge[2 * block + i] != 0) return false;
    return true;
}

} // namespace

int main() {
    for (int delay : {337, 417, 577, 1157}) {
        if (!check_transition(delay, 4000)) {
            std::fprintf(stderr, "Handoff failed for %d ms delay\n", delay);
            return 1;
        }
    }
    if (!check_cue(true) || !check_cue(false) || !check_disable_dry()) {
        std::fprintf(stderr, "Cue or dry bypass check failed\n");
        return 1;
    }
    return 0;
}
