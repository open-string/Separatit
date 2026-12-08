// Exercise the real S' synthesis code with reproducible, nonzero spectra in all eight channels.
// Each timed step emits 16 fine frames (160 ms); startup, flush and file I/O are outside the samples.
#include "dsp.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <vector>

int main(int argc, char** argv) {
    if (argc != 2) return 1;
    constexpr int frames = 16, steps = 36;
    std::vector<float> filter(12000), centers(srf::kBands);
    for (int i = 0; i < 12000; ++i) {
        const double x = (i - 6000) * 0.03;
        filter[i] = float(0.01 * (x == 0.0 ? 1.0 : std::sin(x) / x));
    }
    for (int i = 0; i < srf::kBands; ++i) centers[i] = float(37 + i * 143);
    srf::StreamingSynthesis synth(filter.data(), centers.data(), 16);
    std::vector<std::complex<float>> spectra(8 * srf::kBands * frames * 32);
    uint32_t seed = 12345;
    auto sample = [&]() {
        seed = seed * 1664525u + 1013904223u;
        return float(seed >> 8) / 16777216.f - 0.5f;
    };
    for (auto& z : spectra) {
        const float real = sample();
        z = {real, sample()};
    }
    std::ofstream file(argv[1], std::ios::binary);
    std::vector<double> elapsed;
    auto write = [&](const std::vector<float>& audio) {
        file.write(reinterpret_cast<const char*>(audio.data()), static_cast<std::streamsize>(audio.size() * sizeof(float)));
    };
    for (int i = 0; i < steps; ++i) {
        const auto start = std::chrono::steady_clock::now();
        synth.push_frames(spectra.data(), frames);
        auto audio = synth.read();
        const auto end = std::chrono::steady_clock::now();
        if (i >= 4) elapsed.push_back(std::chrono::duration<double, std::milli>(end - start).count());
        write(audio);
    }
    write(synth.flush());
    file.close();
    if (!file) return 1;
    std::sort(elapsed.begin(), elapsed.end());
    std::printf("{\"samples\":%zu,\"medianMs\":%.3f,\"p95Ms\":%.3f}\n",
                elapsed.size(), elapsed[elapsed.size() / 2], elapsed[95 * (elapsed.size() - 1) / 100]);
}
