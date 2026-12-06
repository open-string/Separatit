// band_stream.cpp — BandSCNetCausal engine adapter for the srf_stream C ABI.
//
// The band-split model (band_net.cpp) runs at 44.1 kHz while the host ABI is 48 kHz, so this
// adapter wraps it in a pair of streaming polyphase resamplers (Kaiser-windowed sinc, exact
// 160:147 ratio, per-phase DC normalization).  Latency accounting: the model's algorithmic
// latency is nfft - hop + K*hop = 7168 samples at 44.1 kHz (162.5 ms); each resampler adds
// `kResamplerHalf` input samples of group delay.
//
// Resampler derivation: output n samples input time t_n = n*down/up (up/down reduced,
// out/in = up/down).  y[n] = sum_k w_ph[k] * x[floor(t_n) - half + 1 + k] with the
// fractional-delay kernel g(s) = sinc(c*s)*kaiser(s) evaluated at
// s = k - half + 1 - ph/up for phase ph = (n*down) mod up.
#include "band_stream.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

namespace srf {
namespace band {
namespace {

constexpr int kResamplerHalf = 16;    // taps per phase = 32, Kaiser beta 9 (~-80 dB stopband)
constexpr double kKaiserBeta = 9.0;

// Streaming rational-ratio polyphase resampler (see the derivation above).
class PolyResampler {
public:
    PolyResampler(int up, int down)
        : up_(up), down_(down), half_(kResamplerHalf) {
        const double cutoff = std::min(1.0, double(up_) / double(down_)) * 0.45;  // cycles/input sample
        auto bessel_i0 = [](double x) {
            double sum = 1.0, term = 1.0;
            for (int k = 1; k < 80; ++k) {
                const double y = x / (2.0 * k);
                term *= y * y;
                sum += term;
                if (term < 1e-18 * sum) break;
            }
            return sum;
        };
        const double i0b = bessel_i0(kKaiserBeta);
        phase_.resize((size_t)up_ * 2 * half_);
        for (int ph = 0; ph < up_; ++ph) {
            double s = 0.0;
            for (int k = 0; k < 2 * half_; ++k) {
                const double off = k - half_ + 1.0 - double(ph) / up_;   // distance from t_n
                double w;
                if (std::fabs(off) < 1e-12) w = 2.0 * cutoff;
                else w = std::sin(2.0 * M_PI * cutoff * off) / (M_PI * off);
                const double r = off / half_;
                if (std::fabs(r) < 1.0) w *= bessel_i0(kKaiserBeta * std::sqrt(1.0 - r * r)) / i0b;
                else w = 0.0;
                s += w;
                phase_[(size_t)ph * 2 * half_ + k] = (float)w;
            }
            if (s != 0.0) {                                    // exact DC gain per phase
                const float inv = (float)(1.0 / s);
                for (int k = 0; k < 2 * half_; ++k) phase_[(size_t)ph * 2 * half_ + k] *= inv;
            }
        }
        hist_.assign(2 * half_, 0.f);
        pos_ = 2 * half_ - 1;
    }

    void reset() {
        std::fill(hist_.begin(), hist_.end(), 0.f);
        in_count_ = 0;
        out_count_ = 0;
        pos_ = W0() - 1;
    }

    void process(const float* in, int n, std::vector<float>& out) {
        const int W = 2 * half_;
        for (int i = 0; i < n; ++i) {
            // ring history: pos_ is the newest sample's slot; window sample k (oldest first)
            // lives at (pos_ + 1 + k) % W
            pos_ = (pos_ + 1) % W;
            hist_[pos_] = in[i];
            ++in_count_;
            // y[n] reads x up to floor(t_n) + half; emit while that sample has been fed.
            while ((out_count_ * (long long)down_) / up_ + half_ <= in_count_ - 1) {
                const int ph = int((out_count_ * (long long)down_) % up_);
                const float* w = phase_.data() + (size_t)ph * W;
                // window as (up to) two contiguous runs around the ring
                const int start = (pos_ + 1) % W;
                const int n0 = std::min(W, W - start);
                const float* h0 = hist_.data() + start;
                const float* h1 = hist_.data();
                // four partial sums keep the reduction order fixed while letting the
                // compiler vectorize the tap loop
                float a0 = 0.f, a1 = 0.f, a2 = 0.f, a3 = 0.f, tail = 0.f;
                int k = 0;
                for (; k + 4 <= n0; k += 4) {
                    a0 += w[k] * h0[k];
                    a1 += w[k + 1] * h0[k + 1];
                    a2 += w[k + 2] * h0[k + 2];
                    a3 += w[k + 3] * h0[k + 3];
                }
                for (; k < n0; ++k) tail += w[k] * h0[k];
                for (; k + 4 <= W; k += 4) {
                    a0 += w[k] * h1[k - n0];
                    a1 += w[k + 1] * h1[k + 1 - n0];
                    a2 += w[k + 2] * h1[k + 2 - n0];
                    a3 += w[k + 3] * h1[k + 3 - n0];
                }
                for (; k < W; ++k) tail += w[k] * h1[k - n0];
                out.push_back(((a0 + a1) + (a2 + a3)) + tail);
                ++out_count_;
            }
        }
    }

private:
    int up_, down_, half_;
    std::vector<float> phase_, hist_;
    long long in_count_ = 0, out_count_ = 0;
    int pos_ = 0;                       // ring head (newest sample slot)

    int W0() const { return 2 * half_; }
};

}  // namespace

struct BandResamplers {
    PolyResampler down[2];        // 48 kHz -> 44.1 kHz (stereo)
    PolyResampler up[8];          // 44.1 kHz -> 48 kHz (4 stems * 2)
    BandResamplers()
        : down{PolyResampler(147, 160), PolyResampler(147, 160)},
          up{PolyResampler(160, 147), PolyResampler(160, 147), PolyResampler(160, 147), PolyResampler(160, 147),
             PolyResampler(160, 147), PolyResampler(160, 147), PolyResampler(160, 147), PolyResampler(160, 147)} {}
    void reset() {
        for (auto& r : down) r.reset();
        for (auto& r : up) r.reset();
    }
};

BandEngine::BandEngine(const char* gguf_path, std::unique_ptr<BandNet> net)
    : gguf_path_(gguf_path), net_(std::move(net)), res_(new BandResamplers) {}

BandEngine::~BandEngine() = default;

std::unique_ptr<BandEngine> BandEngine::open(const char* gguf_path, std::string& err) {
    std::unique_ptr<BandNet> net = BandNet::open(gguf_path, err);
    if (!net) return nullptr;
    return std::unique_ptr<BandEngine>(new BandEngine(gguf_path, std::move(net)));
}

void BandEngine::push(const float* L, const float* R, int n) {
    in_[0].insert(in_[0].end(), L, L + n);
    in_[1].insert(in_[1].end(), R, R + n);
    run_ready_();
}

long long BandEngine::latency_host_samples() const {
    const double model441 = net_->algorithmic_latency_samples();                        // 7168
    const double down_delay = double(kResamplerHalf);                                   // 48 kHz domain
    const double up_delay = double(kResamplerHalf) * kHostRate / 44100.0;               // 44.1 kHz -> 48 kHz
    return (long long)std::ceil((model441 + up_delay) * kHostRate / 44100.0 + down_delay);
}

bool BandEngine::reset(std::string& err) {
    std::unique_ptr<BandNet> net = BandNet::open(gguf_path_.c_str(), err);
    if (!net) return false;
    net_ = std::move(net);
    in_[0].clear(); in_[1].clear();
    mid_[0].clear(); mid_[1].clear();
    for (auto& q : out_) q.clear();
    res_->reset();
    steps_ = 0;
    p95_ = 0.0;
    total_ms_ = 0.0;
    window_ms_.clear();
    return true;
}

void BandEngine::flush() {
    // Complete the partial hop with silence, release the model's lookahead frames and drain
    // everything the latency still holds back.
    const int pad441 = net_->algorithmic_latency_samples() + 2 * net_->hop() + 64;
    const int pad48 = (int)(pad441 * kHostRate / 44100.0) + 4 * kResamplerHalf + 64;
    const std::vector<float> sil((size_t)pad48, 0.f);
    push(sil.data(), sil.data(), pad48);
    net_->flush_tail();
    pump_out_();
}

int BandEngine::read(float* out8, int max) {
    const int n = (int)std::min<size_t>((size_t)max, out_[0].size());
    if (n > 0) {
        for (int c = 0; c < kChannels; ++c) {
            std::copy(out_[c].begin(), out_[c].begin() + n, out8 + (size_t)c * n);
            out_[c].erase(out_[c].begin(), out_[c].begin() + n);
        }
    }
    return n;
}

void BandEngine::note_step_(double ms) {
    total_ms_ += ms;
    window_ms_.push_back(ms);
    if (window_ms_.size() >= 512) window_ms_.erase(window_ms_.begin(), window_ms_.begin() + 256);
    std::vector<double> s = window_ms_;
    std::nth_element(s.begin(), s.begin() + (ptrdiff_t)(0.95 * (s.size() - 1)), s.end());
    p95_ = s[(size_t)(0.95 * (s.size() - 1))];
}

void BandEngine::run_ready_() {
    const int hop = net_->hop();
    for (int c = 0; c < 2; ++c) {
        if (!in_[c].empty()) {
            res_->down[c].process(in_[c].data(), (int)in_[c].size(), mid_[c]);
            in_[c].clear();
        }
    }
    while ((long long)mid_[0].size() >= hop) {
        const auto t0 = std::chrono::steady_clock::now();
        net_->push(mid_[0].data(), mid_[1].data(), hop);
        note_step_(std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
        for (int c = 0; c < 2; ++c) mid_[c].erase(mid_[c].begin(), mid_[c].begin() + hop);
        ++steps_;
    }
    pump_out_();
}

void BandEngine::pump_out_() {
    for (;;) {
        const int got = net_->pending();
        if (got <= 0) break;
        frame8_.assign((size_t)got * kChannels, 0.f);
        net_->drain(frame8_.data(), got);
        for (int c = 0; c < kChannels; ++c) {
            up_scratch_.clear();
            res_->up[c].process(frame8_.data() + (size_t)c * got, got, up_scratch_);
            out_[c].insert(out_[c].end(), up_scratch_.begin(), up_scratch_.end());
        }
    }
}

}  // namespace band
}  // namespace srf
