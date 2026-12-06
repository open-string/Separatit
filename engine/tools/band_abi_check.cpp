// band_abi_check.cpp — stream a planar-stereo f32 file through the band-split engine via the
// public C ABI and report latency, throughput and dropouts.  Output: 8-channel planar f32.
//
// The ABI is a real-time box: the caller paces input at the sample rate, and the delay line
// drops bursts that arrive behind the reader.  So this tool feeds the file at real-time pace,
// then drains the tail with paced silence.  Output sample t corresponds to input sample t.
//
//   band_abi_check <model.gguf> <in.f32 planar stereo> <out.f32> [--fast]
#include "../include/srf_stream.h"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <thread>
#include <vector>

static std::vector<float> read_f32(const char* path) {
    FILE* f = fopen(path, "rb");
    if (!f) return {};
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    std::vector<float> v((size_t)sz / 4);
    if (!v.empty() && fread(v.data(), 4, v.size(), f) != v.size()) v.clear();
    fclose(f);
    return v;
}

int main(int argc, char** argv) {
    if (argc < 4) { fprintf(stderr, "usage: band_abi_check <model.gguf> <in.f32> <out.f32> [--fast]\n"); return 2; }
    bool fast = argc > 4 && !strcmp(argv[4], "--fast");
    const auto input = read_f32(argv[2]);
    if (input.empty()) { fprintf(stderr, "read %s failed\n", argv[2]); return 1; }
    const size_t samples = input.size() / 2;
    const int rate = srf_stream_sample_rate();

    char err[256] = {0};
    srf_stream* s = srf_stream_open_band(argv[1], 0, err, sizeof err);
    if (!s) { fprintf(stderr, "open: %s\n", err); return 1; }
    const int delay = srf_stream_delay_samples(s);
    fprintf(stderr, "delay: %d samples (%.1f ms)\n", delay, delay * 1000.0 / rate);

    std::vector<std::vector<float>> chans(8);              // planar per-channel assembly
    std::vector<float> blkout;
    const int block = 480;                                 // 10 ms
    const auto pace = [&](long long n) {
        if (!fast) std::this_thread::sleep_for(std::chrono::microseconds(n * 1000000LL / rate));
    };
    const auto t0 = std::chrono::steady_clock::now();
    for (size_t pos = 0; pos < samples; pos += block) {
        const int n = (int)((samples - pos < (size_t)block) ? samples - pos : block);
        blkout.assign((size_t)n * 8, 0.f);
        if (srf_stream_process(s, input.data() + pos, input.data() + samples + pos, n,
                               blkout.data()) != 0) {
            fprintf(stderr, "process failed: %s\n", srf_stream_error(s) ? srf_stream_error(s) : "?");
            return 1;
        }
        for (int c = 0; c < 8; ++c) chans[c].insert(chans[c].end(), blkout.begin() + (size_t)c * n, blkout.begin() + (size_t)(c + 1) * n);
        pace(n);
    }
    // drain the delay line: paced silence until every real sample has been handed out
    std::vector<float> tail((size_t)block * 8);
    std::vector<float> zin((size_t)block, 0.f);
    for (long long fed = 0; srf_stream_out_samples(s) < (long long)samples && fed < 10 * delay; fed += block) {
        srf_stream_process(s, zin.data(), zin.data(), block, tail.data());
        pace(block);
    }
    const double wall = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    const double audio = double(samples) / rate;

    size_t produced = chans[0].size();
    for (int c = 1; c < 8; ++c) produced = std::max(produced, chans[c].size());
    double peak = 0.0, energy = 0.0;
    for (auto& ch : chans) for (float v : ch) { const double a = std::fabs((double)v); peak = std::max(peak, a); energy += (double)v * v; }
    fprintf(stderr, "audio %.2fs wall %.2fs%s  starved %lld  out %lld/%zu  steps %lld  p95 %.2f ms  peak %.4f rms %.5f\n",
            audio, wall, fast ? " (unpaced)" : "", srf_stream_starved(s), srf_stream_out_samples(s),
            samples, srf_stream_steps(s), srf_stream_step_ms_p95(s), peak,
            std::sqrt(energy / (8.0 * (double)produced)));
    // The delay line hands out y[t - delay], so drop the priming silence: written sample t
    // is the separation of input sample t.
    if (produced > (size_t)delay) produced -= (size_t)delay; else produced = 0;
    FILE* f = fopen(argv[3], "wb");
    if (f) {
        for (int c = 0; c < 8; ++c) fwrite(chans[c].data() + delay, 4, chans[c].size() - delay, f);
        fclose(f);
        printf("wrote %s (%zu samples/ch)\n", argv[3], produced);
    }
    srf_stream_close(s);
    return 0;
}
