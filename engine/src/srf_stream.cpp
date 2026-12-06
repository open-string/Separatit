// srf_stream.cpp — C ABI wrapper (see srf_stream.h).  The host logic mirrors main.cpp's Host
// exactly (analysis -> net -> synthesis); everything runs on an internal worker thread so the
// audio thread only ever touches two small FIFOs.
#include "srf_stream.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <complex>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <mutex>
#include <new>
#if defined(__APPLE__)
#include <pthread.h>
#endif
#include <string>
#include <thread>
#include <vector>

#include "dsp.hpp"
#include "ggml-backend.h"
#include "net.hpp"
#include "band/band_stream.h"
#if defined(SRF_HAVE_SCNET)
#include "scnet/scnet_stream.h"
#endif

using namespace srf;

namespace {

long long now_us() { return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

constexpr int kBandBlock = 4096;    // band path: samples read from the engine per block

struct StepStats {
    std::vector<double> v;                      // rolling window of the last step times
    std::atomic<double> p95{0.0};
    std::atomic<double> total{0.0};             // all step time since open, for the mean
    void add(double ms) {
        total.store(total.load() + ms);
        if (v.size() >= 512) v.erase(v.begin(), v.begin() + 256);   // cheap amortized trim
        v.push_back(ms);
        std::vector<double> s = v;
        std::nth_element(s.begin(), s.begin() + (ptrdiff_t)(0.95 * (s.size() - 1)), s.end());
        p95.store(s[(size_t)(0.95 * (s.size() - 1))]);
    }
};

}  // namespace

struct srf_stream {
    // configuration (immutable after open)
    StreamConfig cfg;
    int delay = 0;                              // delay line depth in samples
    double half_ms_an = 93.0, half_ms_sy = 16.0;

    // engine objects (worker thread only, guarded by eng_mu; built on open before the thread starts)
    std::mutex eng_mu;
    std::unique_ptr<SubRoFormerNet> net;
    std::unique_ptr<StreamingAnalysis> an;
    std::unique_ptr<StreamingSynthesis> sy;
    std::unique_ptr<srf::band::BandEngine> band;   // set instead of net/an/sy for the band model
#if defined(SRF_HAVE_SCNET)
    std::unique_ptr<srf::scnet::ScnetEngine> scnet; // macOS Lightweight tier: plain SCNet Sechet
#endif

    // input FIFO (audio -> worker), planar stereo
    std::mutex in_mu;
    std::condition_variable in_cv;
    std::vector<float> in_ring[2];
    size_t in_head = 0, in_tail = 0;            // counts in floats; head = worker read, tail = audio write

    // output delay line (worker -> audio), 8 planar channels.  y-space indices: y[j] is engine
    // output sample j.  The reader starts at -delay (the first `delay' samples handed out are
    // deterministic silence), so y[j] is due at wall time (j + delay)/rate — the engine only has
    // to beat that, and its worst-case latency is delay - 60 ms.
    std::mutex out_mu;
    std::vector<float> out_ring[kStemCount * kChannels];
    long long produced_abs = 0;                 // y-space index one past the newest engine sample
    long long read_abs = 0;                     // y-space index the next read takes (starts at -delay)

    // worker
    std::thread worker;
    std::atomic<bool> stop{false};
    std::atomic<bool> fatal{false};
    std::string fatal_msg;
    std::mutex err_mu;

    // diagnostics
    std::atomic<long long> in_samples{0}, out_samples{0}, starved{0}, steps{0};
    StepStats step_ms;                          // worker only

    size_t in_cap = 0, out_cap = 0;
    int chunk = 0;                              // engine input block = kSamplesPerToken * S
    std::vector<float> band_out;                // band path: one burst, [ch][t] contiguous
    std::vector<float> band_ch[8];              // band path: per-channel accumulation
    std::vector<float> band_blk;                // band path: read() scratch, 8 * kBandBlock
    std::vector<std::complex<float>> balanced_est; // worker scratch for the emitted spectra

    void publish_error(const std::string& msg) {
        { std::lock_guard<std::mutex> g(err_mu); fatal_msg = msg; }
        fatal = true;
        std::fprintf(stderr, "srf_stream: fatal: %s\n", msg.c_str());
    }

    // Append `n_out' freshly computed planar samples (out[c * n_out + t]) to the delay line,
    // dropping anything the reader has already played and never writing into the unread window.
    void append_out(const std::vector<float>& out, long long n_out) {
        std::lock_guard<std::mutex> g(out_mu);
        long long n_app = n_out;
        if (read_abs > produced_abs) {
            const long long gone = read_abs - produced_abs;
            if (gone >= n_out) { produced_abs = read_abs; return; }
            produced_abs = read_abs;
            n_app = n_out - gone;               // the NEW samples of this burst
        }
        const long long room =
            (long long)out_cap - (produced_abs - std::max(read_abs, 0LL));
        n_app = std::min(n_app, room);          // overflow guard: never write into the unread window
        // (slots below read_abs=0 are the priming silence the reader gets from
        // the delay line itself — they occupy no ring space; counting them
        // truncated the scnet engine's first emission and left a permanent
        // periodic gap)
        const long long beg = produced_abs % (long long)out_cap;
        const long long span1 = std::min(n_app, (long long)out_cap - beg);
        for (int c = 0; c < kStemCount * kChannels; ++c) {
            const float* src = out.data() + (size_t)(c * n_out) + (size_t)(n_out - n_app);
            std::memcpy(&out_ring[c][(size_t)beg], src, sizeof(float) * (size_t)span1);
            if (n_app > span1)
                std::memcpy(&out_ring[c][0], src + span1, sizeof(float) * (size_t)(n_app - span1));
        }
        produced_abs += n_app;
        if (n_app < n_out) {
            starved += n_out - n_app;
            static long long d = 0;
            if (d < 8 && std::getenv("SRF_DEBUG"))
                fprintf(stderr, "APPEND DROP n_out=%lld n_app=%lld produced=%lld read=%lld cap=%zu\n",
                        n_out, n_app, produced_abs, read_abs, out_cap), ++d;
        }
    }

    // One engine step on `chunk' planar samples [2][chunk] (contiguous, channel-major).
    void engine_push(const float* x) {
        // band and scnet are burst engines with the same push/read shape
        auto burst = [&](auto& eng) {
            eng.push(x, x + chunk, chunk);
            // accumulate per channel, then lay out one contiguous [ch][t] burst
            for (int c = 0; c < kStemCount * kChannels; ++c) band_ch[c].clear();
            for (;;) {
                const int got = (int)eng.read(band_blk.data(), kBandBlock);
                if (got <= 0) break;
                for (int c = 0; c < kStemCount * kChannels; ++c)
                    band_ch[c].insert(band_ch[c].end(), band_blk.data() + (size_t)c * got,
                                      band_blk.data() + (size_t)(c + 1) * got);
            }
            const long long n_out = (long long)band_ch[0].size();
            if (n_out > 0) {
                band_out.clear();
                for (int c = 0; c < kStemCount * kChannels; ++c)
                    band_out.insert(band_out.end(), band_ch[c].begin(), band_ch[c].end());
                append_out(band_out, n_out);
            }
            steps = eng.steps();
        };
        if (band) { burst(*band); return; }
#if defined(SRF_HAVE_SCNET)
        if (scnet) { burst(*scnet); return; }
#endif
        const long long t0 = now_us();
        std::vector<float> feats = an->push(x, chunk);
        const int k = int(feats.size() / (size_t(4) * kFeatureChannels * kBands));
        net->add_features(feats.data(), k);
        std::vector<std::complex<float>> local_est;
        auto& est = cfg.optimize_balanced ? balanced_est : local_est;
        est.clear();
        const int emitted = net->step(est);
        if (emitted > 0) sy->push_frames(est.data(), 4 * emitted);
        std::vector<float> out = sy->read();    // [stem*2+ch][n_out]
        step_ms.add((now_us() - t0) / 1e3);
        ++steps;
        const long long n_out = (long long)out.size() / (kStemCount * kChannels);
        if (n_out > 0) append_out(out, n_out);
    }

    void worker_loop() {
#if defined(__APPLE__)
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);   // keep up with the RT audio thread
#endif
        std::vector<float> blk((size_t)2 * chunk);   // [2][chunk] contiguous
        try {
            for (;;) {
                bool have = false;
                {
                    std::unique_lock<std::mutex> g(in_mu);
                    const size_t avail = in_tail - in_head;
                    if (avail < (size_t)chunk) {
                        if (stop) return;
                        in_cv.wait_for(g, std::chrono::milliseconds(4));   // lost wakeups bounded by 4 ms
                        continue;
                    }
                    for (int c = 0; c < 2; ++c)
                        for (int t = 0; t < chunk; ++t) blk[(size_t)c * chunk + t] = in_ring[c][(in_head + t) % in_cap];
                    in_head += chunk;
                    have = true;
                }
                if (have) {
                    std::lock_guard<std::mutex> g(eng_mu);
                    if (fatal) return;
                    engine_push(blk.data());
                }
            }
        } catch (const std::exception& e) {
            publish_error(e.what());
        }
    }
};

static srf_stream* open_stream(const char* gguf_path, const StreamConfig& cfg,
                               double analysis_half_ms, double synth_half_ms, const char* backend,
                               int delay_ms, char* err, size_t err_len) {
    auto fail = [&](const std::string& m) -> srf_stream* {
        if (err && err_len) std::snprintf(err, err_len, "%s", m.c_str());
        return nullptr;
    };
    if (!gguf_path || !*gguf_path) return fail("gguf_path is empty");
    if (cfg.S < 1 || cfg.A < 1 || cfg.R < cfg.S + 1 || cfg.N < 4 || cfg.N > 128 || cfg.W < 1) return fail("bad S/A/R/N/W");

    std::unique_ptr<srf_stream> e(new (std::nothrow) srf_stream());
    if (!e) return fail("out of memory");
    e->cfg = cfg;
    e->half_ms_an = analysis_half_ms > 0 ? analysis_half_ms : 93.0;
    e->half_ms_sy = synth_half_ms > 0 ? synth_half_ms : 16.0;
    e->chunk = kSamplesPerToken * cfg.S;

    try {
        e->net.reset(new SubRoFormerNet(gguf_path, e->cfg, backend && *backend ? backend : "auto", false));
        NetWeights w = SubRoFormerNet::load_dsp_weights(gguf_path);
        Bank bank = build_bank_symmetric(w.sb_w.data(), (int)(w.sb_w.size() / kBands), e->half_ms_an);
        // the centre frequencies are data (GGUF sb_filter.f_center), not derivable — fill_fc semantics
        if (bank.fc.size() != (size_t)kBands) bank.fc.assign(w.sb_f_center.begin(), w.sb_f_center.end());
        else for (int b = 0; b < kBands; ++b) bank.fc[(size_t)b] = w.sb_f_center[(size_t)b];
        e->an.reset(new StreamingAnalysis(bank));
        e->sy.reset(new StreamingSynthesis(w.sb_up.data(), w.sb_f_center.data(), (int)e->half_ms_sy));
    } catch (const std::exception& ex) {
        if (err && err_len) std::snprintf(err, err_len, "engine init: %s", ex.what());
        return nullptr;
    }

    // auto delay: engine worst-case latency + 150 ms of scheduling margin (worker wake-up +
    // compute spikes under host contention; the engine's freshest-sample latency is far lower)
    if (delay_ms <= 0) {
        const int d = e->an->latency_tokens;
        delay_ms = (int)((d + cfg.A) * 40 + 26.75 + cfg.S * 40 + 150.0 + 0.999);
    }
    e->delay = (int)((long long)delay_ms * kSampleRate / 1000);
    e->in_cap = (size_t)e->chunk * 6 + 16384;
    e->out_cap = (size_t)e->delay + 19200;
    for (int c = 0; c < 2; ++c) e->in_ring[c].assign(e->in_cap, 0.0f);
    for (int c = 0; c < kStemCount * kChannels; ++c) e->out_ring[c].assign(e->out_cap, 0.0f);
    e->read_abs = -(long long)e->delay;         // the delay line starts primed with silence

    e->worker = std::thread(&srf_stream::worker_loop, e.get());
    return e.release();
}

// The band-split model: same host contract as open_stream, but the engine is the 44.1 kHz
// BandSCNetCausal behind resamplers, with its own latency + the same scheduling margin.
static srf_stream* open_band_stream(const char* gguf_path, int delay_ms, char* err, size_t err_len) {
    auto fail = [&](const std::string& m) -> srf_stream* {
        if (err && err_len) std::snprintf(err, err_len, "%s", m.c_str());
        return nullptr;
    };
    if (!gguf_path || !*gguf_path) return fail("gguf_path is empty");

    std::unique_ptr<srf_stream> e(new (std::nothrow) srf_stream());
    if (!e) return fail("out of memory");
    e->chunk = 1024;
    try {
        std::string berr;
        e->band = srf::band::BandEngine::open(gguf_path, berr);
        if (!e->band) return fail(berr.empty() ? "band engine init failed" : berr);
    } catch (const std::exception& ex) {
        return fail(std::string("engine init: ") + ex.what());
    }
    if (delay_ms <= 0) {
        const double latency_ms = double(e->band->latency_host_samples()) * 1000.0 / kSampleRate;
        delay_ms = (int)(latency_ms + 150.0 + 0.999);   // same 150 ms scheduling margin as the S' path
    }
    e->delay = (int)((long long)delay_ms * kSampleRate / 1000);
    e->in_cap = (size_t)e->chunk * 6 + 16384;
    e->out_cap = (size_t)e->delay + 19200;
    for (int c = 0; c < 2; ++c) e->in_ring[c].assign(e->in_cap, 0.0f);
    for (int c = 0; c < kStemCount * kChannels; ++c) e->out_ring[c].assign(e->out_cap, 0.0f);
    e->band_blk.assign((size_t)kStemCount * kChannels * kBandBlock, 0.f);
    e->read_abs = -(long long)e->delay;
    e->worker = std::thread(&srf_stream::worker_loop, e.get());
    return e.release();
}

#if defined(SRF_HAVE_SCNET)
// The plain-SCNet Sechet model (macOS Lightweight tier): same host contract,
// the 44.1 kHz engine behind the same polyphase resamplers, cold-start zero
// prefill inside the adapter.  gguf: scnet_plain_t80_f32.gguf.
// delay_ms: host-facing latency of the delay line; 0 = auto.
static srf_stream* open_scnet_stream(const char* gguf_path, int delay_ms, char* err, size_t err_len) {
    auto fail = [&](const std::string& m) -> srf_stream* {
        if (err && err_len) std::snprintf(err, err_len, "%s", m.c_str());
        return nullptr;
    };
    if (!gguf_path || !*gguf_path) return fail("gguf_path is empty");

    std::unique_ptr<srf_stream> e(new (std::nothrow) srf_stream());
    if (!e) return fail("out of memory");
    e->chunk = 1024;
    try {
        std::string serr;
        e->scnet = srf::scnet::ScnetEngine::open(gguf_path, serr);
        if (!e->scnet) return fail(serr.empty() ? "scnet engine init failed" : serr);
    } catch (const std::exception& ex) {
        return fail(std::string("engine init: ") + ex.what());
    }
    if (delay_ms <= 0) {
        const double latency_ms = double(e->scnet->latency_host_samples()) * 1000.0 / kSampleRate;
        // Sechet emits a whole block per pass (743 ms of audio at once) and a
        // pass costs p95 ~150 ms, so the scheduling margin needs room over the
        // S' path's 150 ms: 250 ms covers p95 + worker wakeup jitter.
        delay_ms = (int)(latency_ms + 250.0 + 0.999);
    }
    e->delay = (int)((long long)delay_ms * kSampleRate / 1000);
    e->in_cap = (size_t)e->chunk * 6 + 16384;
    // Sechet emissions are bursts (a whole emit block at once, up to ~36 k
    // host samples): the ring must hold the priming backlog + one burst.
    e->out_cap = (size_t)e->delay + 73728;
    for (int c = 0; c < 2; ++c) e->in_ring[c].assign(e->in_cap, 0.0f);
    for (int c = 0; c < kStemCount * kChannels; ++c) e->out_ring[c].assign(e->out_cap, 0.0f);
    e->band_blk.assign((size_t)kStemCount * kChannels * kBandBlock, 0.f);
    e->read_abs = -(long long)e->delay;
    e->worker = std::thread(&srf_stream::worker_loop, e.get());
    return e.release();
}
#endif  // SRF_HAVE_SCNET

extern "C" {

int srf_stream_sample_rate(void) { return kSampleRate; }
int srf_stream_stems(void) { return kStemCount; }
int srf_stream_channels(void) { return kChannels; }

srf_stream* srf_stream_open(const char* gguf_path, int S, int A, int R, int N, int W,
                            double analysis_half_ms, double synth_half_ms, const char* backend,
                            int delay_ms, char* err, size_t err_len) {
    return open_stream(gguf_path, {S, A, R, N, W}, analysis_half_ms, synth_half_ms, backend, delay_ms, err, err_len);
}

srf_stream* srf_stream_open_sprime_tier(const char* gguf_path, int tier, const char* backend, char* err, size_t err_len) {
#if defined(SRF_HAVE_METAL)
    const std::string name = backend && *backend ? backend : "metal";
#else
    const std::string name = backend && *backend ? backend : "gpu";
#endif
    StreamConfig cfg;
    switch (tier) {
    case SRF_TIER_LOW_LATENCY: cfg = {2, 1, 7, 50, 12}; break;
    case SRF_TIER_STANDARD: cfg = {4, 1, 7, 50, 12}; break;
    case SRF_TIER_POWER_SAVING: cfg = {6, 1, 9, 50, 12}; break;
    default:
        if (err && err_len) std::snprintf(err, err_len, "unknown tier %d", tier);
        return nullptr;
    }
    // the optimized layout (trimmed heads, emitted-frame readback) pays off on accelerators; CPU keeps the reference
    // layout
    cfg.optimize_balanced = name != "cpu";
    return open_stream(gguf_path, cfg, 62, 16, name.c_str(), 0, err, err_len);
}

srf_stream* srf_stream_open_sprime_balanced_on(const char* gguf_path, const char* backend, char* err, size_t err_len) {
    return srf_stream_open_sprime_tier(gguf_path, SRF_TIER_LOW_LATENCY, backend && *backend ? backend : "auto", err, err_len);
}

srf_stream* srf_stream_open_sprime_balanced(const char* gguf_path, char* err, size_t err_len) {
    return srf_stream_open_sprime_tier(gguf_path, SRF_TIER_LOW_LATENCY, nullptr, err, err_len);
}

// The band-split model (2.4 M params): the smallest and lightest engine, 163 ms of model
// latency (plus the scheduling margin in the delay line).  gguf: band_soup_v4_f32.gguf.
// delay_ms: host-facing latency of the delay line; 0 = auto.
srf_stream* srf_stream_open_band(const char* gguf_path, int delay_ms, char* err, size_t err_len) {
    return open_band_stream(gguf_path, delay_ms, err, err_len);
}

// The plain-SCNet Sechet engine (macOS Lightweight tier since 12-07): 906 ms of
// algorithmic latency at 80/32/4 (plus the scheduling margin in the delay line).
// gguf: scnet_plain_t80_f32.gguf.  delay_ms: as for srf_stream_open_band.
srf_stream* srf_stream_open_scnet(const char* gguf_path, int delay_ms, char* err, size_t err_len) {
#if defined(SRF_HAVE_SCNET)
    return open_scnet_stream(gguf_path, delay_ms, err, err_len);
#else
    if (err && err_len) std::snprintf(err, err_len, "scnet engine not built into this binary");
    return nullptr;
#endif
}

int srf_stream_discrete_gpu(char* name, size_t name_len) {
    try {
        ggml_backend_dev_t dev = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU);
        if (!dev) return 0;
        if (name && name_len) std::snprintf(name, name_len, "%s", ggml_backend_dev_description(dev));
        return 1;
    } catch (...) {
        return 0;
    }
}

void srf_stream_close(srf_stream* e) {
    if (!e) return;
    e->stop = true;
    e->in_cv.notify_all();
    if (e->worker.joinable()) e->worker.join();
    delete e;
}

const char* srf_stream_error(const srf_stream* e) {
    if (!e || !e->fatal) return nullptr;
    std::lock_guard<std::mutex> g(const_cast<srf_stream*>(e)->err_mu);
    static thread_local std::string buf;
    buf = e->fatal_msg;
    return buf.c_str();
}

int srf_stream_delay_samples(const srf_stream* e) { return e ? e->delay : -1; }

int srf_stream_process(srf_stream* e, const float* L, const float* R, int n, float* out8) {
    if (!e || n < 0) return -1;
    if (e->fatal) { if (out8) std::memset(out8, 0, sizeof(float) * (size_t)8 * (size_t)n); return -1; }
    if (n == 0) return 0;

    {   // feed the input FIFO
        std::lock_guard<std::mutex> g(e->in_mu);
        const size_t room = e->in_cap - (e->in_tail - e->in_head);
        const int take = (int)std::min((size_t)n, room);
        for (int c = 0; c < 2; ++c) {
            const float* src = c ? R : L;
            for (int t = 0; t < take; ++t) e->in_ring[c][(e->in_tail + t) % e->in_cap] = src ? src[t] : 0.0f;
        }
        e->in_tail += take;
        e->in_samples += take;
    }
    e->in_cv.notify_all();

    if (out8) {   // pull the delay line: slots < 0 are the priming silence, slots in
                  // [0, produced_abs) carry engine output, the rest are starved (zeros)
        std::lock_guard<std::mutex> g(e->out_mu);
        const long long start = e->read_abs, end = start + n;
        long long idx = start;
        if (idx < 0) {                          // deterministic leading silence of the delay line
            const long long z = std::min<long long>(n, -idx);
            for (int c = 0; c < kStemCount * kChannels; ++c) std::memset(out8 + (size_t)c * n, 0, sizeof(float) * (size_t)z);
            idx += z;
        }
        const long long have = std::min<long long>(end, std::max<long long>(0, e->produced_abs));
        const long long take = std::max<long long>(0, have - idx);
        const long long zeros = end - idx - take;   // slots past what the engine has produced
        if (take > 0) {
            const long long beg = idx % (long long)e->out_cap;
            const long long span1 = std::min(take, (long long)e->out_cap - beg);
            for (int c = 0; c < kStemCount * kChannels; ++c) {
                float* dst = out8 + (size_t)c * n + (size_t)(idx - start);
                std::memcpy(dst, &e->out_ring[c][(size_t)beg], sizeof(float) * (size_t)span1);
                if (take > span1)
                    std::memcpy(dst + span1, &e->out_ring[c][0], sizeof(float) * (size_t)(take - span1));
            }
        }
        if (zeros > 0) {
            for (int c = 0; c < kStemCount * kChannels; ++c)
                std::memset(out8 + (size_t)c * n + (size_t)(idx + take - start), 0, sizeof(float) * (size_t)zeros);
            static long long z = 0;
            if (z < 8 && std::getenv("SRF_DEBUG"))
                fprintf(stderr, "READ ZERO idx=%lld produced=%lld zeros=%lld\n",
                        idx, e->produced_abs, zeros), ++z;
        }
        e->read_abs = end;
        e->out_samples += n;
        e->starved += std::max<long long>(0, zeros);
    }
    return 0;
}

int srf_stream_reset(srf_stream* e) {
    if (!e || e->fatal) return -1;
    { std::lock_guard<std::mutex> g(e->in_mu); e->in_head = e->in_tail = 0; }
    { std::lock_guard<std::mutex> g(e->out_mu); e->produced_abs = 0; e->read_abs = -(long long)e->delay; }
    {
        std::lock_guard<std::mutex> g(e->eng_mu);
        try {
            if (e->band) {
                std::string berr;
                if (!e->band->reset(berr)) { e->publish_error(berr); return -1; }
            }
#if defined(SRF_HAVE_SCNET)
            else if (e->scnet) {
                std::string serr;
                if (!e->scnet->reset(serr)) { e->publish_error(serr); return -1; }
            }
#endif
            else {
                e->net->reset(); e->an->reset(); e->sy->reset();
            }
        } catch (const std::exception& ex) { e->publish_error(ex.what()); return -1; }
    }
    e->in_samples = e->out_samples = e->starved = e->steps = 0;
    return 0;
}

long long srf_stream_in_samples(const srf_stream* e) { return e ? e->in_samples.load() : -1; }
long long srf_stream_out_samples(const srf_stream* e) { return e ? e->out_samples.load() : -1; }
long long srf_stream_starved(const srf_stream* e) { return e ? e->starved.load() : -1; }
long long srf_stream_steps(const srf_stream* e) { return e ? e->steps.load() : -1; }
double srf_stream_step_ms_p95(const srf_stream* e) {
    if (!e) return -1.0;
    std::lock_guard<std::mutex> g(const_cast<srf_stream*>(e)->eng_mu);
    if (e->band) return e->band->step_ms_p95();
#if defined(SRF_HAVE_SCNET)
    if (e->scnet) return e->scnet->step_ms_p95();
#endif
    return e->step_ms.p95.load();
}
double srf_stream_step_ms_total(const srf_stream* e) {
    if (!e) return -1.0;
    std::lock_guard<std::mutex> g(const_cast<srf_stream*>(e)->eng_mu);
    if (e->band) return e->band->step_ms_total();
#if defined(SRF_HAVE_SCNET)
    if (e->scnet) return e->scnet->step_ms_total();
#endif
    return e->step_ms.total.load();
}

}  // extern "C"
