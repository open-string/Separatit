// band_net.cpp -- BandSCNetCausal streaming inference, faithful port of the PyTorch
// model (models/scnet/band_scnet_causal.py + SCNetCausal streaming machinery).
// One hop frame per step, f32 math, no dependencies beyond gguf_min.h.
#include "band_net.h"

#if defined(__APPLE__)
#include <Accelerate/Accelerate.h>
#include <vecLib/vecLib.h>      // vvexpf (vector exp) -- declared here for C++
#define BAND_HAVE_CBLAS 1
#endif
#include "gguf_min.h"

#include <algorithm>
#include <cmath>
#include <cstring>

using gguf_min::File;

namespace {

inline float gelu_(float x) { return 0.5f * x * (1.0f + erff(x * 0.70710678118654752440f)); }
inline float silu_(float x) { return x / (1.0f + expf(-x)); }
inline float sigmoid_(float x) { return 1.0f / (1.0f + expf(-x)); }

// out (M, F) = A (M, K) * B (K, F) + bias

void gemm(float* out, const float* A, const float* B, const float* bias, int M, int K, int F) {
    // out (M, F) = A (M, K) @ B (K, F) + bias; B and out are row-major with
    // F as the fastest axis, i.e. the "frame" axis -- a batched axpy gemm.
#ifdef BAND_HAVE_CBLAS
    if (bias)
        for (int m = 0; m < M; ++m) cblas_scopy(F, bias + m, 0, out + (size_t)m * F, 1);
    else
        std::fill(out, out + (size_t)M * F, 0.f);
    // out (M x F) = A (M x K) @ B (K x F), all row-major
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, M, F, K,
                1.f, A, K, B, F, 1.f, out, F);
#else
    for (int m = 0; m < M; ++m) {
        float* o = out + (size_t)m * F;
        const float* a = A + (size_t)m * K;
        if (bias) std::fill(o, o + F, bias[m]); else std::fill(o, o + F, 0.f);
        for (int k = 0; k < K; ++k) {
            const float av = a[k];
            if (av == 0.f) continue;
            const float* b = B + (size_t)k * F;
            for (int f = 0; f < F; ++f) o[f] += av * b[f];
        }
    }
#endif
}

void layernorm_c(float* x, const float* w, const float* b, int C, int F) {
    for (int f = 0; f < F; ++f) {
        float mean = 0.f;
        for (int c = 0; c < C; ++c) mean += x[(size_t)c * F + f];
        mean /= C;
        float var = 0.f;
        for (int c = 0; c < C; ++c) { float d = x[(size_t)c * F + f] - mean; var += d * d; }
        const float s = 1.0f / sqrtf(var / C + 1e-5f);
        for (int c = 0; c < C; ++c) x[(size_t)c * F + f] = (x[(size_t)c * F + f] - mean) * s * w[c] + b[c];
    }
}

void frame_group_norm(float* x, const float* w, const float* b, int C, int F, int groups) {
    // torch FrameGroupNorm: mean/var over dims != time, which spans ALL channels
    // (the groups reshape does not isolate statistics) -- per-frame full-channel
    // layernorm with per-channel affine, identical for any `groups`.
    (void)groups;
    for (int f = 0; f < F; ++f) {
        float mean = 0.f;
        for (int c = 0; c < C; ++c) mean += x[(size_t)c * F + f];
        mean /= C;
        float var = 0.f;
        for (int c = 0; c < C; ++c) { float d = x[(size_t)c * F + f] - mean; var += d * d; }
        const float s = 1.0f / sqrtf(var / C + 1e-5f);
        for (int c = 0; c < C; ++c) x[(size_t)c * F + f] = (x[(size_t)c * F + f] - mean) * s * w[c] + b[c];
    }
}

void prelu_plane(float* x, const float* slope, int C, int F) {
    for (int c = 0; c < C; ++c) {
        const float s = slope[c];
        float* p = x + (size_t)c * F;
        for (int f = 0; f < F; ++f) p[f] = p[f] > 0.f ? p[f] : s * p[f];
    }
}

struct FFTPlan {
    int n;
    std::vector<uint32_t> rev;
    std::vector<float> tw_re, tw_im;
    explicit FFTPlan(int n_) : n(n_) {
        int lg = 0; while ((1 << lg) < n) ++lg;
        rev.resize(n);
        for (int i = 0; i < n; ++i) rev[i] = (rev[i >> 1] >> 1) | ((i & 1) << (lg - 1));
        tw_re.resize(n / 2); tw_im.resize(n / 2);
        for (int i = 0; i < n / 2; ++i) {
            tw_re[i] = cosf(-2.f * (float)M_PI * i / n);
            tw_im[i] = sinf(-2.f * (float)M_PI * i / n);
        }
    }
    void run(float* re, float* im) const {
        for (int i = 0; i < n; ++i) {
            const uint32_t j = rev[i];
            if ((uint32_t)i < j) { std::swap(re[i], re[j]); std::swap(im[i], im[j]); }
        }
        for (int len = 2; len <= n; len <<= 1) {
            const int step = n / len, half = len / 2;
            for (int i = 0; i < n; i += len)
                for (int k = 0; k < half; ++k) {
                    const float wr = tw_re[k * step], wi = tw_im[k * step];
                    const float ur = re[i + k], ui = im[i + k];
                    const float vr = re[i + k + half], vi = im[i + k + half];
                    const float tr = vr * wr - vi * wi, ti = vr * wi + vi * wr;
                    re[i + k] = ur + tr; im[i + k] = ui + ti;
                    re[i + k + half] = ur - tr; im[i + k + half] = ui - ti;
                }
        }
    }
};

}  // namespace

struct BandNet::FFT::Impl { FFTPlan p{4096}; };
BandNet::FFT::FFT() : impl(std::make_unique<Impl>()) {}
BandNet::FFT::~FFT() = default;
struct BandNet::GgufHolder { File f; };
BandNet::~BandNet() = default;

// =====================================================================================
std::unique_ptr<BandNet> BandNet::open(const char* gguf_path, std::string& err) {
    std::unique_ptr<BandNet> m(new BandNet());
    m->gguf_.reset(new GgufHolder);
    if (!m->gguf_->f.load(gguf_path)) { err = m->gguf_->f.error(); return nullptr; }
    const File& gf = m->gguf_->f;

    Geo& g = m->geo_;
    g.nfft = gf.u32_or("band.nfft", 4096);
    g.hop = gf.u32_or("band.hop", 1024);
    g.K = gf.u32_or("band.lookahead", 4);
    g.heads = gf.u32_or("band.attn_heads", 4);
    g.window = gf.u32_or("band.attn_window", 256);
    auto dims = gf.kv("band.dims") ? gf.kv("band.dims")->u32s : std::vector<uint32_t>{4, 32, 64, 128};
    for (int i = 0; i < 4; ++i) g.dims[i] = dims[i];
    const int strides[3] = {1, 4, 16}, kernels[3] = {3, 4, 16};
    const float SR[3] = {0.175f, 0.392f, 0.433f};

    int f_in = g.nfft / 2 + 1;
    g.f_dims[0] = f_in;
    for (int lv = 0; lv < 3; ++lv) {
        const int b1 = (int)std::ceil(f_in * SR[0]);
        const int b2 = (int)std::ceil(f_in * (SR[0] + SR[1]));
        const int lens[3] = {b1, b2 - b1, f_in - b2};
        g.band_start[lv][0] = 0; g.band_start[lv][1] = b1; g.band_start[lv][2] = b2;
        for (int bd = 0; bd < 3; ++bd) {
            const int L = lens[bd], s = strides[bd], k = kernels[bd];
            const int pad = (s == 1) ? (k - s) : ((s - L % s) % s);
            g.pad_l[lv][bd] = pad / 2; g.pad_r[lv][bd] = pad - pad / 2;
            g.olen[lv][bd] = L;
            g.len[lv][bd] = (L + pad - k) / s + 1;
        }
        f_in = g.len[lv][0] + g.len[lv][1] + g.len[lv][2];
        g.f_dims[lv + 1] = f_in;
    }
    g.sep_f = g.f_dims[3];
    if (g.f_dims[1] != 616 || g.f_dims[2] != 186 || g.f_dims[3] != 57) {
        err = "unexpected band geometry"; return nullptr;
    }

    auto W = [&](const char* k) { return gf.w(k); };
    char k[160];
    for (int lv = 0; lv < 3; ++lv) {
        EncoderLvl& e = m->enc_[lv];
        for (int bd = 0; bd < 3; ++bd) {
            snprintf(k, sizeof k, "encoder.%d.sd.convs.%d.weight", lv, bd); e.sd_w[bd] = W(k);
            snprintf(k, sizeof k, "encoder.%d.sd.convs.%d.bias", lv, bd); e.sd_b[bd] = W(k);
        }
        for (int bd = 0; bd < 3; ++bd) {
            e.mods[bd].resize(g.depth[bd]);
            for (int ly = 0; ly < g.depth[bd]; ++ly) {
                ConvModuleW& c = e.mods[bd][ly];
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.0.weight", lv, bd, ly); c.n0_w = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.0.bias", lv, bd, ly); c.n0_b = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.1.weight", lv, bd, ly); c.c1_w = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.1.bias", lv, bd, ly); c.c1_b = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.3.weight", lv, bd, ly); c.c2_w = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.3.bias", lv, bd, ly); c.c2_b = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.4.weight", lv, bd, ly); c.n1_w = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.4.bias", lv, bd, ly); c.n1_b = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.6.weight", lv, bd, ly); c.pw_w = W(k);
                snprintf(k, sizeof k, "encoder.%d.conv_modules.%d.layers.%d.6.bias", lv, bd, ly); c.pw_b = W(k);
            }
        }
        snprintf(k, sizeof k, "encoder.%d.globalconv.weight", lv); e.gc_w = W(k);
        snprintf(k, sizeof k, "encoder.%d.globalconv.bias", lv); e.gc_b = W(k);
    }
    m->la1_w = W("lookahead_block.conv1.weight"); m->la1_b = W("lookahead_block.conv1.bias");
    m->la2_w = W("lookahead_block.conv2.weight"); m->la2_b = W("lookahead_block.conv2.bias");
    for (int gi = 0; gi < 4; ++gi) {
        SepGroup& s = m->sep_[gi];
        snprintf(k, sizeof k, "separation.groups.%d.0.f0.norm.weight", gi); s.f0_n_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f0.norm.bias", gi); s.f0_n_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f0.conv.weight", gi); s.f0_c_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f0.conv.bias", gi); s.f0_c_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f0.act.weight", gi); s.f0_a = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.fbl.sq.0.weight", gi); s.sq_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.fbl.sq.0.bias", gi); s.sq_b = W(k);
        for (int i = 0; i < 8; ++i) {
            snprintf(k, sizeof k, "separation.groups.%d.0.fbl.band.%d.weight", gi, i); s.band_w[i] = W(k);
            snprintf(k, sizeof k, "separation.groups.%d.0.fbl.band.%d.bias", gi, i); s.band_b[i] = W(k);
        }
        snprintf(k, sizeof k, "separation.groups.%d.0.fbl.us.0.weight", gi); s.us_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.fbl.us.0.bias", gi); s.us_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f1.norm.weight", gi); s.f1_n_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f1.norm.bias", gi); s.f1_n_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f1.conv.weight", gi); s.f1_c_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f1.conv.bias", gi); s.f1_c_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.0.f1.act.weight", gi); s.f1_a = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.norm1.weight", gi); s.n1_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.norm1.bias", gi); s.n1_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.attn.qkv.weight", gi); s.qkv_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.attn.qkv.bias", gi); s.qkv_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.attn.out.weight", gi); s.att_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.attn.out.bias", gi); s.att_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.norm2.weight", gi); s.n2_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.norm2.bias", gi); s.n2_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.fc1.weight", gi); s.fc1_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.fc1.bias", gi); s.fc1_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.fc2.weight", gi); s.fc2_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.fc2.bias", gi); s.fc2_b = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv1.weight", gi); s.tc_w[0] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv2.weight", gi); s.tc_w[1] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv3.weight", gi); s.tc_w[2] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv1.bias", gi); s.tc_b[0] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv2.bias", gi); s.tc_b[1] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.tconv3.bias", gi); s.tc_b[2] = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.gn.weight", gi); s.gn_w = W(k);
        snprintf(k, sizeof k, "separation.groups.%d.1.gn.bias", gi); s.gn_b = W(k);
    }
    for (int dl = 0; dl < 3; ++dl) {
        DecLvl& d = m->dec_[dl];
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.q.0.weight", dl); d.cm.q_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.q.0.bias", dl); d.cm.q_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.q.1.weight", dl); d.cm.q_p = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.q.2.weight", dl); d.cm.q_n_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.q.2.bias", dl); d.cm.q_n_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.k.0.weight", dl); d.cm.k_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.k.0.bias", dl); d.cm.k_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.k.1.weight", dl); d.cm.k_p = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.k.2.weight", dl); d.cm.k_n_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.k.2.bias", dl); d.cm.k_n_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.v.0.weight", dl); d.cm.v_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.v.0.bias", dl); d.cm.v_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.v.1.weight", dl); d.cm.v_p = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.v.2.weight", dl); d.cm.v_n_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.v.2.bias", dl); d.cm.v_n_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.o.0.weight", dl); d.cm.o_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.o.0.bias", dl); d.cm.o_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.o.1.weight", dl); d.cm.o_p = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.o.2.weight", dl); d.cm.o_n_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.cmhsa.o.2.bias", dl); d.cm.o_n_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.down.weight", dl); d.gate_down_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.up.weight", dl); d.gate_up_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.norm.weight", dl); d.gate_n_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.norm.bias", dl); d.gate_n_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.lin.weight", dl); d.gate_lin_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.gate.lin.bias", dl); d.gate_lin_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.glu.conv.weight", dl); d.glu_conv_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.glu.conv.bias", dl); d.glu_conv_b = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.glu.pw.weight", dl); d.glu_pw_w = W(k);
        snprintf(k, sizeof k, "decoder.%d.0.glu.pw.bias", dl); d.glu_pw_b = W(k);
        for (int bd = 0; bd < 3; ++bd) {
            snprintf(k, sizeof k, "decoder.%d.1.convtrs.%d.weight", dl, bd); d.su_w[bd] = W(k);
            snprintf(k, sizeof k, "decoder.%d.1.convtrs.%d.bias", dl, bd); d.su_b[bd] = W(k);
        }
    }
    for (int dl = 0; dl < 3; ++dl) {
        const int Cin = g.dims[3 - dl];
        const int Cout = (dl < 2) ? g.dims[2 - dl] : g.dims[0] * 4;
        const int kks[3] = {3, 4, 16};
        for (int bd = 0; bd < 3; ++bd) {
            const int kk = kks[bd];
            DecLvl& d = m->dec_[dl];
            d.su_wt[bd].assign((size_t)Cout * Cin * kk, 0.f);
            for (int kf = 0; kf < kk; ++kf)
                for (int ci = 0; ci < Cin; ++ci)
                    for (int co = 0; co < Cout; ++co)
                        d.su_wt[bd][((size_t)kf * Cout + co) * Cin + ci] =
                            d.su_w[bd][((size_t)ci * Cout + co) * kk + kf];
        }
    }
    const float* probe[] = {m->enc_[0].sd_w[0], m->la1_w, m->sep_[0].qkv_w, m->dec_[0].cm.q_w,
                            m->dec_[2].su_w[2], m->sep_[3].fc2_w, m->dec_[2].gate_down_w};
    for (const float* p : probe)
        if (!p) { err = "missing tensors in gguf"; return nullptr; }

    const int N = g.nfft, Fr = g.f_dims[0];
    m->fft_.reset(new FFT());
    m->win_[0].assign(N, 0.f); m->win_[1].assign(N, 0.f);
    m->spec_ring_.assign((size_t)(2 * g.K + 4) * 4 * Fr, 0.f);   // big enough that flush zero-slots never collide with pending frames
    m->la1_ring_.assign((size_t)3 * 32 * Fr, 0.f);
    for (int lv = 0; lv < 3; ++lv) {
        EncLvlState& e = m->es_[lv];
        e.band.resize(3);
        const int C = g.dims[lv + 1], hid = g.hidden[lv];
        for (int bd = 0; bd < 3; ++bd) {
            const int Fb = g.len[lv][bd];
            e.band[bd].c1s.assign((size_t)g.depth[bd] * 2 * C * Fb, 0.f);
            e.band[bd].c2s.assign((size_t)g.depth[bd] * 2 * hid * Fb, 0.f);
        }
        e.gc_state.assign((size_t)C * (g.f_dims[lv + 1] + 2) * 2, 0.f);
    }
    const int Fsep = g.sep_f, H = g.heads, dh = g.dims[3] / H, Wn = g.window;
    for (int gi = 0; gi < 4; ++gi) {
        SepState& s = m->ss_[gi];
        s.kc.assign((size_t)Fsep * H * Wn * dh, 0.f);
        s.vc.assign((size_t)Fsep * H * Wn * dh, 0.f);
        for (int c = 0; c < 3; ++c) s.t_state[c].assign((size_t)4 * 256 * Fsep, 0.f);
    }
    for (int dl = 0; dl < 3; ++dl) {
        const int C = g.dims[3 - dl], F = g.f_dims[3 - dl];
        const int cd = (int)std::ceil(1024.0 / F);
        CmState& s = m->ds_[dl];
        s.kc.assign((size_t)H * Wn * (F * cd), 0.f);
        s.vc.assign((size_t)H * Wn * (F * (C / H)), 0.f);
        s.kpos.assign(H, 0);
        s.kdim = F * cd; s.vdim = F * (C / H); s.cd = cd;
    }
    const int warmup = ((N - g.hop) / g.hop) * g.hop;
    m->ola_num_.assign((size_t)8 * (N + warmup), 0.f);
    m->ola_den_.assign(N + warmup, 0.f);
    m->next_emit_ = N - g.hop;

    m->s_spec_.assign((size_t)4 * Fr, 0.f);
    m->s_la_.assign((size_t)4 * Fr, 0.f);
    m->s_e0_.assign((size_t)g.dims[1] * g.f_dims[1], 0.f);
    m->s_e1_.assign((size_t)g.dims[2] * g.f_dims[2], 0.f);
    m->s_e2_.assign((size_t)g.dims[3] * g.f_dims[3], 0.f);
    m->s_sep_.assign((size_t)g.dims[3] * g.f_dims[3], 0.f);
    m->s_d0_.assign((size_t)g.dims[3] * g.f_dims[3], 0.f);
    m->s_d1_.assign((size_t)g.dims[2] * g.f_dims[2], 0.f);
    m->s_d2_.assign((size_t)g.dims[1] * g.f_dims[1], 0.f);
    m->s_d3_.assign((size_t)16 * Fr, 0.f);
    m->s_skip0_.assign((size_t)g.dims[1] * g.f_dims[1], 0.f);
    m->s_skip1_.assign((size_t)g.dims[2] * g.f_dims[2], 0.f);
    m->s_skip2_.assign((size_t)g.dims[3] * g.f_dims[3], 0.f);
    m->s_fusion_tmp_.assign((size_t)g.dims[1] * g.f_dims[1], 0.f);   // max level plane: 32 x 616
    m->s_sig_.assign((size_t)8 * N, 0.f);
    m->la1_out_.assign((size_t)32 * Fr, 0.f);
    m->scratch_.assign((size_t)(72 + 288) * Fr + 64, 0.f);          // lookahead gathers
    m->cscratch_.assign((size_t)200000, 0.f);                        // conv-module work
    m->sd_out_.assign((size_t)32 * 400, 0.f);                        // largest band plane 32x359
    m->mod_out_.assign((size_t)32 * 359, 0.f);
    m->fscratch_.assign((size_t)400000, 0.f);                        // fusion / su / ffn work
    return m;
}

// =====================================================================================
// streaming driver
// =====================================================================================
void BandNet::push(const float* L, const float* R, int n) {
    if (flushed_) return;
    total_fed_ += n;
    const int Hh = geo_.hop;
    int done = 0;
    while (done < n) {
        const int take = std::min(Hh - pending_, n - done);
        std::copy(win_[0].begin() + take, win_[0].end(), win_[0].begin());
        std::copy(win_[1].begin() + take, win_[1].end(), win_[1].begin());
        std::copy(L + done, L + done + take, win_[0].end() - take);
        std::copy(R + done, R + done + take, win_[1].end() - take);
        done += take;
        pending_ += take;
        if (pending_ == Hh) {
            process_hop_(win_[0].data(), win_[1].data());
            pending_ = 0;
        }
    }
}

void BandNet::flush_tail() {
    if (flushed_) return;
    const int Hh = geo_.hop, Fr = geo_.f_dims[0], K = geo_.K, ring = 2 * K + 4;
    const int end_pad = (int)((Hh - total_fed_ % Hh) % Hh);
    if (end_pad > 0) {
        std::vector<float> z(end_pad, 0.f);
        push(z.data(), z.data(), end_pad);
    }
    const long long t = frames_seen_ - 1;
    for (int d = 1; d <= K; ++d) {          // zero the future slots (t+1..t+K)
        const int slot = (int)(((t + d) % ring + ring) % ring);
        std::fill(spec_ring_.begin() + (size_t)slot * 4 * Fr,
                  spec_ring_.begin() + (size_t)(slot + 1) * 4 * Fr, 0.f);
    }
    for (long long u = t - K + 1; u <= t; ++u) run_core_(u);
    emit_ready_(frame_index_ * geo_.hop + (geo_.nfft - geo_.hop));
    flushed_ = true;
}

int BandNet::drain(float* out8, int max_per_ch) {
    const int n = std::min<int>((int)(out_q_.size() / 8), max_per_ch);
    if (n <= 0) return 0;
    for (int c = 0; c < 8; ++c)
        for (int i = 0; i < n; ++i)
            out8[(size_t)c * n + i] = out_q_[(size_t)i * 8 + c];
    out_q_.erase(out_q_.begin(), out_q_.begin() + (size_t)8 * n);
    return n;
}

void BandNet::process_hop_(const float* Lw, const float* Rw) {
    const int N = geo_.nfft, Fr = geo_.f_dims[0];
    const float inv = 1.0f / sqrtf((float)N);      // torch.stft(normalized=True)
    float* spec = s_spec_.data();
    for (int ch = 0; ch < 2; ++ch) {
        const float* w = ch ? Rw : Lw;
        static thread_local std::vector<float> re, im;
        re.assign(w, w + N); im.assign(N, 0.f);
        fft_->impl->p.run(re.data(), im.data());
        for (int f = 0; f < Fr; ++f) {
            spec[((size_t)ch * 2 + 0) * Fr + f] = re[f] * inv;
            spec[((size_t)ch * 2 + 1) * Fr + f] = im[f] * inv;
        }
    }
    if (stage_) stage_("spec_in", (int)frames_seen_, spec, (size_t)4 * Fr);
    const int ring = 2 * geo_.K + 4;
    std::copy(spec, spec + (size_t)4 * Fr, spec_ring_.begin() + (size_t)(frames_seen_ % ring) * 4 * Fr);
    ++frames_seen_;
    if (frames_seen_ >= (long long)geo_.K + 1) run_core_(frames_seen_ - 1 - geo_.K);
}

// ---------------------------------------------------------------- encoder helpers
int g_cm_calls = 0;
void BandNet::conv_module_(const float* x, float* out, int lv, int bd, int C, int hid, int Lb) {
    ++g_cm_calls;
    float* cur = cscratch_.data();                                  // (C, Lb)
    float* nrm = cur + (size_t)C * Lb;                              // (C, Lb)
    float* gat = nrm + (size_t)C * Lb;                              // (3C, Lb)
    float* y1 = gat + (size_t)3 * C * Lb;                           // (2hid, Lb)
    float* glu = y1 + (size_t)2 * hid * Lb;                         // (hid, Lb)
    float* y2 = glu + (size_t)hid * Lb;                             // (hid, Lb)
    float* pw = y2 + (size_t)hid * Lb;                              // (C, Lb)
    std::copy(x, x + (size_t)C * Lb, cur);
    const int depth = geo_.depth[bd];
    auto& st = es_[lv].band[bd];
    for (int ly = 0; ly < depth; ++ly) {
        const ConvModuleW& w = enc_[lv].mods[bd][ly];
        if (getenv("BAND_DEBUG")) fprintf(stderr, "cm lv=%d bd=%d ly=%d C=%d hid=%d Lb=%d n0_w=%p cur=%p\n", lv, bd, ly, C, hid, Lb, (void*)w.n0_w, (void*)cur);
        std::copy(cur, cur + (size_t)C * Lb, nrm);
        frame_group_norm(nrm, w.n0_w, w.n0_b, C, Lb, 1);
        // gather rows [ci*3 + dt]: dt=0 -> u-2 (state), dt=1 -> u-1 (state), dt=2 -> now
        for (int ci = 0; ci < C; ++ci)
            for (int dt = 0; dt < 3; ++dt) {
                const float* src = (dt < 2)
                    ? st.c1s.data() + ((size_t)ly * 2 + dt) * C * Lb + (size_t)ci * Lb
                    : nrm + (size_t)ci * Lb;
                std::copy(src, src + Lb, gat + ((size_t)ci * 3 + dt) * Lb);
            }
        gemm(y1, w.c1_w, gat, w.c1_b, 2 * hid, C * 3, Lb);
        for (int c = 0; c < hid; ++c)
            for (int f = 0; f < Lb; ++f) {
                const float a = y1[(size_t)c * Lb + f], b = y1[(size_t)(hid + c) * Lb + f];
                glu[(size_t)c * Lb + f] = a * sigmoid_(b);
            }
        // depthwise causal k=3 on glu with 2-frame state
        for (int c = 0; c < hid; ++c) {
            const float* w3 = w.c2_w + (size_t)c * 3;
            for (int f = 0; f < Lb; ++f) {
                float acc = w.c2_b[c];
                for (int dt = 0; dt < 3; ++dt) {
                    const float* src = (dt < 2)
                        ? st.c2s.data() + ((size_t)ly * 2 + dt) * hid * Lb + (size_t)c * Lb
                        : glu + (size_t)c * Lb;
                    acc += w3[dt] * src[f];
                }
                y2[(size_t)c * Lb + f] = acc;
            }
        }
        frame_group_norm(y2, w.n1_w, w.n1_b, hid, Lb, 1);
        for (size_t i = 0; i < (size_t)hid * Lb; ++i) y2[i] = silu_(y2[i]);
        gemm(pw, w.pw_w, y2, w.pw_b, C, hid, Lb);
        for (size_t i = 0; i < (size_t)C * Lb; ++i) cur[i] += pw[i];
        // shift states: [0]<-[1], [1]<-current
        std::copy(st.c1s.begin() + ((size_t)ly * 2 + 1) * C * Lb,
                  st.c1s.begin() + ((size_t)(ly + 1) * 2) * C * Lb,
                  st.c1s.begin() + (size_t)ly * 2 * C * Lb);
        std::copy(nrm, nrm + (size_t)C * Lb, st.c1s.begin() + ((size_t)ly * 2 + 1) * C * Lb);
        std::copy(st.c2s.begin() + ((size_t)ly * 2 + 1) * hid * Lb,
                  st.c2s.begin() + ((size_t)(ly + 1) * 2) * hid * Lb,
                  st.c2s.begin() + (size_t)ly * 2 * hid * Lb);
        std::copy(glu, glu + (size_t)hid * Lb, st.c2s.begin() + ((size_t)ly * 2 + 1) * hid * Lb);
    }
    std::copy(cur, cur + (size_t)C * Lb, out);
    if (stage_ && lv == 0 && bd == 0) {
        char nm[32];
        snprintf(nm, sizeof nm, "c1s_state"); stage_(nm, g_cm_calls, st.c1s.data(), (size_t)depth * 2 * C * Lb);
        snprintf(nm, sizeof nm, "c2s_state"); stage_(nm, g_cm_calls, st.c2s.data(), (size_t)depth * 2 * hid * Lb);
    }
}

void BandNet::global_conv_(float* out, const float* in, int lv, int C, int F) {
    const int Fp = F + 2;
    auto& st = es_[lv].gc_state;                                   // (C, Fp, 2): [ci][j][dt]
    float* gat = fscratch_.data();                                  // (C*9, F)
    float* pad_cur = gat + (size_t)C * 9 * F;                       // (C, Fp)
    for (int c = 0; c < C; ++c)
        for (int j = 0; j < Fp; ++j)
            pad_cur[(size_t)c * Fp + j] = (j >= 1 && j <= F) ? in[(size_t)c * F + j - 1] : 0.f;
    for (int ci = 0; ci < C; ++ci)
        for (int df = 0; df < 3; ++df)
            for (int dt = 0; dt < 3; ++dt)
                for (int f = 0; f < F; ++f) {
                    const int j = f + df;                           // padded freq index
                    gat[((size_t)ci * 9 + df * 3 + dt) * F + f] =
                        (dt < 2) ? st[((size_t)ci * Fp + j) * 2 + dt]
                                 : pad_cur[(size_t)ci * Fp + j];
                }
    gemm(out, enc_[lv].gc_w, gat, enc_[lv].gc_b, C, C * 9, F);
    // shift time state: [ci][j][0] <- [ci][j][1], [ci][j][1] <- pad_cur
    for (size_t i = 0; i < (size_t)C * Fp; ++i) {
        st[2 * i] = st[2 * i + 1];
        st[2 * i + 1] = pad_cur[i];
    }
}

// ---------------------------------------------------------------- separation helpers
void BandNet::fconv_(float* dst, const float* src, const float* n_w, const float* n_b,
                     const float* c_w, const float* c_b, const float* act, int C, int F) {
    float* t = fscratch_.data();                    // (C, F) normed copy
    std::copy(src, src + (size_t)C * F, t);
    layernorm_c(t, n_w, n_b, C, F);
    static int call = 0; ++call;
    if (stage_ && call == 1) stage_("f0_normed", 0, t, (size_t)C * F);
    const int G = 8, cg = C / G;                    // 16 in/out per group
    float* gat = t + (size_t)C * F;                 // (cg*3, F)
    for (int g = 0; g < G; ++g) {
        for (int j = 0; j < cg; ++j)
            for (int df = 0; df < 3; ++df) {
                const float* s = t + (size_t)(g * cg + j) * F;
                float* d = gat + ((size_t)j * 3 + df) * F;
                for (int f = 0; f < F; ++f) {
                    const int ff = f + df - 1;
                    d[f] = (ff < 0 || ff >= F) ? 0.f : s[ff];
                }
            }
        // W rows for this group's outputs: [g*cg .. g*cg+cg) x (cg*3)
        gemm(dst + (size_t)g * cg * F, c_w + (size_t)g * cg * cg * 3, gat, c_b ? c_b + g * cg : nullptr,
             cg, cg * 3, F);
    }
    prelu_plane(dst, act, C, F);
    if (stage_ && call <= 2) { char nm[16]; snprintf(nm, sizeof nm, "fc_out%d", call); stage_(nm, 0, dst, (size_t)C * F); }
    ++call;
}

void BandNet::fbl_(float* dst, const float* src, const SepGroup& s, int C, int F) {
    float* sq = fscratch_.data();                   // (8, F)
    float* y = sq + (size_t)8 * F;                  // (8, F)
    float* us = y + (size_t)8 * F;                  // (C, F)
    gemm(sq, s.sq_w, src, s.sq_b, 8, C, F);
    for (size_t i = 0; i < (size_t)8 * F; ++i) sq[i] = silu_(sq[i]);
    static int fbl_calls = 0; ++fbl_calls;
    if (stage_ && fbl_calls == 1) stage_("fbl_sq", 0, sq, (size_t)8 * F);
    for (int i = 0; i < 8; ++i) gemm(y + (size_t)i * F, s.band_w[i], sq + (size_t)i * F, s.band_b[i], F, F, 1);
    if (stage_ && fbl_calls == 1) stage_("fbl_y", 0, y, (size_t)8 * F);
    gemm(us, s.us_w, y, s.us_b, C, 8, F);
    if (stage_ && fbl_calls == 1) stage_("fbl_usraw", 0, us, (size_t)C * F);
    for (size_t i = 0; i < (size_t)C * F; ++i) dst[i] = silu_(us[i]);   // caller adds the residual
}

void BandNet::nb_attn_(float* x, const SepGroup& s, SepState& st, long long u) {
    const int C = 128, F = geo_.sep_f, Hh = 4, dh = 32, Wn = geo_.window;
    float* nrm = fscratch_.data();                  // (C, F) row-major
    float* ft = nrm + (size_t)C * F;                // (F, C) frequency-major input
    float* qkv = ft + (size_t)F * C;                // (F, 384)
    float* attc = qkv + (size_t)F * 384;            // (F, C) attention concat
    std::copy(x, x + (size_t)C * F, nrm);
    layernorm_c(nrm, s.n1_w, s.n1_b, C, F);
    for (int c = 0; c < C; ++c)
        for (int f = 0; f < F; ++f) ft[(size_t)f * C + c] = nrm[(size_t)c * F + f];
#ifdef BAND_HAVE_CBLAS
    // qkv (F, 384) = ft (F, C) @ qkv_w^T + bias
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, F, 384, C,
                1.f, ft, C, s.qkv_w, C, 0.f, qkv, 384);
    for (int m = 0; m < 384; ++m)
        for (int f = 0; f < F; ++f) qkv[(size_t)f * 384 + m] += s.qkv_b[m];
#else
    for (int f = 0; f < F; ++f)
        gemm(qkv + (size_t)f * 384, s.qkv_w, ft + (size_t)f * C, s.qkv_b, 384, C, 1);
#endif
    const float scale = 1.0f / sqrtf((float)dh);
    const int age_max = (int)std::min<long long>(u + 1, Wn);
    for (int f = 0; f < F; ++f) {
        const float* qkvf = qkv + (size_t)f * 384;
        for (int h = 0; h < Hh; ++h) {
            float* kslot = st.kc.data() + (((size_t)f * Hh + h) * Wn + (u % Wn)) * dh;
            float* vslot = st.vc.data() + (((size_t)f * Hh + h) * Wn + (u % Wn)) * dh;
            std::copy(qkvf + 128 + h * dh, qkvf + 128 + h * dh + dh, kslot);
            std::copy(qkvf + 256 + h * dh, qkvf + 256 + h * dh + dh, vslot);
        }
        for (int h = 0; h < Hh; ++h) {
            const float* q = qkvf + h * dh;
            float scores[256], mx = -1e30f;
            for (int age = 0; age < age_max; ++age) {
                const long long tp = u - age;
                const float* kp = st.kc.data() + (((size_t)f * Hh + h) * Wn + (tp % Wn)) * dh;
                float acc = 0.f;
                for (int d = 0; d < dh; ++d) acc += q[d] * kp[d];
                scores[age] = acc * scale;
                if (scores[age] > mx) mx = scores[age];
            }
            float sum = 0.f;
            for (int age = 0; age < age_max; ++age) scores[age] -= mx;
#if defined(BAND_HAVE_CBLAS) && defined(__aarch64__)
            { int n = age_max; vvexpf(scores, scores, &n); }
#else
            for (int age = 0; age < age_max; ++age) scores[age] = expf(scores[age]);
#endif
            for (int age = 0; age < age_max; ++age) sum += scores[age];
            const float inv = 1.f / sum;
            float* o = attc + (size_t)f * C + h * dh;
            std::fill(o, o + dh, 0.f);
            for (int age = 0; age < age_max; ++age) {
                const long long tp = u - age;
                const float* vp = st.vc.data() + (((size_t)f * Hh + h) * Wn + (tp % Wn)) * dh;
                const float wgt = scores[age] * inv;
                for (int d = 0; d < dh; ++d) o[d] += wgt * vp[d];
            }
        }
    }
    // x += (attc @ att_w^T)^T : project then scatter back to (C, F)
#ifdef BAND_HAVE_CBLAS
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, F, C, C,
                1.f, attc, C, s.att_w, C, 0.f, qkv, C);             // reuse qkv as (F, C) out
    for (int m = 0; m < C; ++m)
        for (int f = 0; f < F; ++f) qkv[(size_t)f * C + m] += s.att_b[m];
    for (int c = 0; c < C; ++c)
        for (int f = 0; f < F; ++f) x[(size_t)c * F + f] += qkv[(size_t)f * C + c];
#else
    for (int f = 0; f < F; ++f) {
        float* tmp = nrm;                       // nrm is dead after the transpose
        gemm(tmp, s.att_w, attc + (size_t)f * C, s.att_b, C, C, 1);
        for (int c = 0; c < C; ++c) x[(size_t)c * F + f] += tmp[c];
    }
#endif
}

void BandNet::nb_ffn_(float* x, const SepGroup& s, SepState& st) {
    const int C = 128, C2 = 256, F = geo_.sep_f, G = 8, cg = C2 / G, kt = 5;
    float* buf = fscratch_.data();
    float* nrm = buf; buf += (size_t)C * F;
    float* h1 = buf; buf += (size_t)C2 * F;         // fc1 out (post-silu input of tconv1)
    float* h2 = buf; buf += (size_t)C2 * F;         // tconv1 out
    float* h3 = buf; buf += (size_t)C2 * F;         // tconv2 out (post-gn is in place)
    float* h4 = buf; buf += (size_t)C2 * F;         // tconv3 out
    float* fin = buf; buf += (size_t)C * F;         // fc2 out
    float* gat = buf; buf += (size_t)cg * kt * F;   // per-group gather
    std::copy(x, x + (size_t)C * F, nrm);
    layernorm_c(nrm, s.n2_w, s.n2_b, C, F);
    gemm(h1, s.fc1_w, nrm, s.fc1_b, C2, C, F);
    for (size_t i = 0; i < (size_t)C2 * F; ++i) h1[i] = silu_(h1[i]);

    // causal grouped k=5 conv helper over `in` with state -> out
    auto tconv = [&](const float* in, float* out, const float* w, const float* b, std::vector<float>& state) {
        for (int g = 0; g < G; ++g) {
            // gather rows [j*5 + dt]: j local channel, dt 0..4 (dt<4 state, 4 now)
            for (int j = 0; j < cg; ++j)
                for (int dt = 0; dt < kt; ++dt) {
                    const float* src = (dt < kt - 1)
                        ? state.data() + ((size_t)dt * C2 + g * cg + j) * F
                        : in + (size_t)(g * cg + j) * F;
                    std::copy(src, src + F, gat + ((size_t)j * kt + dt) * F);
                }
            gemm(out + (size_t)(g * cg) * F, w + (size_t)(g * cg) * cg * kt, gat,
                 b ? b + g * cg : nullptr, cg, cg * kt, F);
        }
        // shift state: drop oldest frame (slot 0), append current input as last slot
        std::copy(state.begin() + C2 * F, state.end(), state.begin());
        std::copy(in, in + (size_t)C2 * F, state.end() - (size_t)C2 * F);
    };
    tconv(h1, h2, s.tc_w[0], s.tc_b[0], st.t_state[0]);    for (size_t i = 0; i < (size_t)C2 * F; ++i) h2[i] = silu_(h2[i]);
    tconv(h2, h3, s.tc_w[1], s.tc_b[1], st.t_state[1]);    frame_group_norm(h3, s.gn_w, s.gn_b, C2, F, G);
    for (size_t i = 0; i < (size_t)C2 * F; ++i) h3[i] = silu_(h3[i]);
    tconv(h3, h4, s.tc_w[2], s.tc_b[2], st.t_state[2]);    for (size_t i = 0; i < (size_t)C2 * F; ++i) h4[i] = silu_(h4[i]);
    gemm(fin, s.fc2_w, h4, s.fc2_b, C, C2, F);
    for (size_t i = 0; i < (size_t)C * F; ++i) x[i] += silu_(fin[i]);
}

void BandNet::sep_group_(float* x, int gi, long long u) {
    const SepGroup& s = sep_[gi];
    const int C = 128, F = geo_.sep_f;
    float* h = fscratch_.data() + 300000;           // (C, F) work plane (beyond ffn buffers)
    float* t = h + (size_t)C * F;
    // CrossBandBlock
    fconv_(t, x, s.f0_n_w, s.f0_n_b, s.f0_c_w, s.f0_c_b, s.f0_a, C, F);
    for (size_t i = 0; i < (size_t)C * F; ++i) h[i] = x[i] + t[i];
    fbl_(t, h, s, C, F);
    for (size_t i = 0; i < (size_t)C * F; ++i) h[i] += t[i];
    if (stage_ && gi == 0) stage_("cb_h2", (int)u, h, (size_t)C * F);
    fconv_(t, h, s.f1_n_w, s.f1_n_b, s.f1_c_w, s.f1_c_b, s.f1_a, C, F);
    for (size_t i = 0; i < (size_t)C * F; ++i) x[i] = h[i] + t[i];
    // NarrowBandBlock
    if (stage_ && gi == 0) stage_("cb0_h", (int)u, x, (size_t)C * F);
    nb_attn_(x, s, ss_[gi], u);
    if (stage_ && gi == 0) stage_("nb0_attn", (int)u, x, (size_t)C * F);
    nb_ffn_(x, s, ss_[gi]);
    if (stage_) { char gn[8]; snprintf(gn, sizeof gn, "g%d_out", gi); stage_(gn, (int)u, x, (size_t)C * F); }
}

// ---------------------------------------------------------------- decoder helpers
void BandNet::cs_fusion_(float* dst, const float* x, const float* skip, int dl, int C, int F, long long u) {
    const DecLvl& d = dec_[dl];
    CmState& st = ds_[dl];
    const int Hh = 4, ch = C / Hh, Wn = geo_.window;
    const int cd = st.cd, kdim = st.kdim, vdim = st.vdim;
    float* buf = fscratch_.data();
    float* hsum = buf; buf += (size_t)C * F;                    // x + skip
    float* qp = buf; buf += (size_t)cd * Hh * F;
    float* kpr = buf; buf += (size_t)cd * Hh * F;
    float* vp = buf; buf += (size_t)C * F;
    float* folded = buf; buf += (size_t)(kdim > vdim ? kdim : vdim);
    float* yfold = buf; buf += (size_t)(kdim > vdim ? kdim : vdim);
    float* plane2 = buf; buf += (size_t)C * F;
    float* aout = buf; buf += (size_t)C * F;
    float* gc = buf; buf += (size_t)2 * C * F;
    for (size_t i = 0; i < (size_t)C * F; ++i) hsum[i] = x[i] + skip[i];
    // q/k: conv1x1 -> PReLU -> LN ; v same with C channels
    gemm(qp, d.cm.q_w, hsum, d.cm.q_b, cd * Hh, C, F);
    prelu_plane(qp, d.cm.q_p, cd * Hh, F);
    layernorm_c(qp, d.cm.q_n_w, d.cm.q_n_b, cd * Hh, F);
    gemm(kpr, d.cm.k_w, hsum, d.cm.k_b, cd * Hh, C, F);
    prelu_plane(kpr, d.cm.k_p, cd * Hh, F);
    layernorm_c(kpr, d.cm.k_n_w, d.cm.k_n_b, cd * Hh, F);
    gemm(vp, d.cm.v_w, hsum, d.cm.v_b, C, C, F);
    prelu_plane(vp, d.cm.v_p, C, F);
    layernorm_c(vp, d.cm.v_n_w, d.cm.v_n_b, C, F);

    const float scale = 1.0f / sqrtf((float)kdim);
    const int age_max = (int)std::min<long long>(u + 1, Wn);
    std::vector<float> scores(Wn);
    std::fill(plane2, plane2 + (size_t)C * F, 0.f);
    for (int h = 0; h < Hh; ++h) {
        // fold q/k: folded_qh[f*cd + dd] = qp[(h*cd + dd)*F + f]
        for (int f = 0; f < F; ++f)
            for (int dd = 0; dd < cd; ++dd)
                folded[(size_t)f * cd + dd] = qp[((size_t)h * cd + dd) * F + f];
        for (int f = 0; f < F; ++f)
            for (int dd = 0; dd < cd; ++dd)
                yfold[(size_t)f * cd + dd] = kpr[((size_t)h * cd + dd) * F + f];
        float* kslot = st.kc.data() + ((size_t)h * Wn + (u % Wn)) * kdim;
        std::copy(yfold, yfold + kdim, kslot);
        float* vslot = st.vc.data() + ((size_t)h * Wn + (u % Wn)) * vdim;
        for (int c = 0; c < ch; ++c)                      // plane layout (ch, F): contiguous rows
            std::copy(vp + (size_t)(h * ch + c) * F, vp + (size_t)(h * ch + c + 1) * F,
                      vslot + (size_t)c * F);

        float* qh = folded;
        float mx = -1e30f;
        for (int age = 0; age < age_max; ++age) {
            const long long tp = u - age;
            const float* kp = st.kc.data() + ((size_t)h * Wn + (tp % Wn)) * kdim;
            float acc = 0.f;
            for (int i = 0; i < kdim; ++i) acc += qh[i] * kp[i];
            scores[age] = acc * scale;
            if (scores[age] > mx) mx = scores[age];
        }
        float sum = 0.f;
        for (int age = 0; age < age_max; ++age) scores[age] -= mx;
#if defined(BAND_HAVE_CBLAS) && defined(__aarch64__)
        { int n = age_max; vvexpf(scores.data(), scores.data(), &n); }
#else
        for (int age = 0; age < age_max; ++age) scores[age] = expf(scores[age]);
#endif
        for (int age = 0; age < age_max; ++age) sum += scores[age];
        const float inv = 1.f / sum;
        float* p2 = plane2 + (size_t)h * ch * F;
        for (int age = 0; age < age_max; ++age) {
            const long long tp = u - age;
            const float* vps = st.vc.data() + ((size_t)h * Wn + (tp % Wn)) * vdim;
            const float wgt = scores[age] * inv;
            for (size_t i = 0; i < (size_t)vdim; ++i) p2[i] += wgt * vps[i];
        }
    }
    gemm(aout, d.cm.o_w, plane2, d.cm.o_b, C, C, F);
    prelu_plane(aout, d.cm.o_p, C, F);
    layernorm_c(aout, d.cm.o_n_w, d.cm.o_n_b, C, F);

    // LinearGate on hsum
    float* gbuf = plane2;                                       // reuse as gate output (C, F)
    if (d.gate_down_w) {
        const int F2 = F / 2 + 1;
        float* dn = fscratch_.data() + 300000;                  // (C, F2)
        float* ln = dn + (size_t)C * F2;                        // (C, F2)
        float* lo = ln + (size_t)C * F2;                        // (C, F2)
        float* up = lo + (size_t)C * F2;                        // (C, F+1)
        {
            // gather the two strided input column sets, then two tap-wise passes
            // with contiguous fo loops: dn = W0 @ X0 + W1 @ X1
            float* X0 = up + (size_t)C * (F + 1);        // (C, F2)
            float* X1 = X0 + (size_t)C * F2;             // (C, F2)
            for (int ci = 0; ci < C; ++ci) {
                const float* src = hsum + (size_t)ci * F;
                float* d0 = X0 + (size_t)ci * F2;
                float* d1 = X1 + (size_t)ci * F2;
                for (int fo = 0; fo < F2; ++fo) {
                    const int s0 = 2 * fo - 1, s1 = 2 * fo;
                    d0[fo] = (s0 >= 0 && s0 < F) ? src[s0] : 0.f;
                    d1[fo] = (s1 < F) ? src[s1] : 0.f;
                }
            }
            std::fill(dn, dn + (size_t)C * F2, 0.f);
            for (int kf = 0; kf < 2; ++kf) {
                const float* Xk = kf ? X1 : X0;
                for (int c = 0; c < C; ++c)
                    for (int ci = 0; ci < C; ++ci) {
                        const float w = d.gate_down_w[((size_t)c * C + ci) * 2 + kf];
                        if (w == 0.f) continue;
                        const float* xs = Xk + (size_t)ci * F2;
                        float* o = dn + (size_t)c * F2;
                        for (int fo = 0; fo < F2; ++fo) o[fo] += w * xs[fo];
                    }
            }
        }
        std::copy(dn, dn + (size_t)C * F2, ln);
        layernorm_c(ln, d.gate_n_w, d.gate_n_b, C, F2);
        // lin over frequency per channel: (F2, F2) shared across channels -> one gemm
#ifdef BAND_HAVE_CBLAS
        cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, C, F2, F2,
                    1.f, ln, F2, d.gate_lin_w, F2, 0.f, lo, F2);
        for (int c = 0; c < C; ++c)
            for (int fo = 0; fo < F2; ++fo) lo[(size_t)c * F2 + fo] = sigmoid_(lo[(size_t)c * F2 + fo] + d.gate_lin_b[fo]);
#else
        for (int c = 0; c < C; ++c) {
            for (int fo = 0; fo < F2; ++fo) {
                float acc = d.gate_lin_b[fo];
                const float* wr = d.gate_lin_w + (size_t)fo * F2;
                for (int i = 0; i < F2; ++i) acc += wr[i] * ln[(size_t)c * F2 + i];
                lo[(size_t)c * F2 + fo] = sigmoid_(acc);
            }
        }
#endif
        // up: ConvTranspose (2,1) stride 2 pad 1 outpad 1 -> (C, F+1), crop [0:F]
        const int out_F = (F2 - 1) * 2 - 2 + 2 + 1;
        std::fill(up, up + (size_t)C * out_F, 0.f);
        for (int ci = 0; ci < C; ++ci)
            for (int i = 0; i < F2; ++i)
                for (int kf = 0; kf < 2; ++kf) {
                    const int o = 2 * i + kf - 1;
                    if (o < 0 || o >= out_F) continue;
                    for (int co = 0; co < C; ++co)
                        up[(size_t)co * out_F + o] +=
                            d.gate_up_w[((size_t)ci * C + co) * 2 + kf] * lo[(size_t)ci * F2 + i];
                }
        const int dd = (out_F - F) / 2;
        for (int c = 0; c < C; ++c)
            for (int f = 0; f < F; ++f)
                gbuf[(size_t)c * F + f] = up[(size_t)c * out_F + f + dd];
    } else {
        float* ln = fscratch_.data() + 300000;                  // (C, F)
        std::copy(hsum, hsum + (size_t)C * F, ln);
        layernorm_c(ln, d.gate_n_w, d.gate_n_b, C, F);
        for (int c = 0; c < C; ++c)
            for (int f = 0; f < F; ++f) {
                float acc = d.gate_lin_b[f];
                const float* wr = d.gate_lin_w + (size_t)f * F;
                for (int i = 0; i < F; ++i) acc += wr[i] * ln[(size_t)c * F + i];
                gbuf[(size_t)c * F + f] = sigmoid_(acc);
            }
    }

    // GLU(a * g)
    float* ag = hsum;                                           // reuse as a*g (C, F)
    for (size_t i = 0; i < (size_t)C * F; ++i) ag[i] = aout[i] * gbuf[i];
    gemm(gc, d.glu_conv_w, ag, d.glu_conv_b, 2 * C, C, F);
    for (int c = 0; c < C; ++c)
        for (size_t i = 0; i < (size_t)F; ++i)
            gc[(size_t)c * F + i] *= sigmoid_(gc[(size_t)(C + c) * F + i]);
    gemm(dst, d.glu_pw_w, gc, d.glu_pw_b, C, C, F);
}

void BandNet::su_layer_(float* dst, const float* src, int dl, int Cin, int Cout, int F_next) {
    // Bands are COLUMN ranges of full planes, not contiguous blocks: src is
    // (Cin, Fsrc) row-major with band bd at columns [src_start, +len); dst is
    // (Cout, F_next) with band bd at columns [dst_start, +olen).
    const int lv = 2 - dl;                                      // encoder level that made `src`
    const int strides[3] = {1, 4, 16}, kernels[3] = {3, 4, 16};
    const int Fsrc = geo_.f_dims[lv + 1], Fdst = F_next;
    int src_start[3], dst_start[3];
    src_start[0] = dst_start[0] = 0;
    for (int bd = 0; bd < 2; ++bd) {
        src_start[bd + 1] = src_start[bd] + geo_.len[lv][bd];
        dst_start[bd + 1] = dst_start[bd] + geo_.olen[lv][bd];
    }
    float* tmp = fscratch_.data() + 300000;                     // (Cout, out_F_max)
    for (int bd = 0; bd < 3; ++bd) {
        const int lin = geo_.len[lv][bd], olen = geo_.olen[lv][bd];
        const int s = strides[bd], kk = kernels[bd];
        const int out_F = (lin - 1) * s + kk;
        std::fill(tmp, tmp + (size_t)Cout * out_F, 0.f);
        // gather this band's input columns into a contiguous (Cin, lin) plane
        for (int ci = 0; ci < Cin; ++ci)
            for (int i = 0; i < lin; ++i)
                tmp[(size_t)Cout * out_F + (size_t)ci * lin + i] =
                    src[(size_t)ci * Fsrc + src_start[bd] + i];   // stashed past the tmp region
        const float* X = tmp + (size_t)Cout * out_F;
        const int strides_[3] = {1, 4, 16}, kernels_[3] = {3, 4, 16};
        for (int kf = 0; kf < kk; ++kf) {
            // (Cout, lin) = Wt_kf (Cout, Cin) @ X (Cin, lin)
            gemm(tmp + (size_t)Cout * out_F + (size_t)Cin * lin,
                 dec_[dl].su_wt[bd].data() + (size_t)kf * Cout * Cin, X, nullptr, Cout, Cin, lin);
            const float* t2 = tmp + (size_t)Cout * out_F + (size_t)Cin * lin;
            for (int i = 0; i < lin; ++i) {
                const int o = i * s + kf;
                if (o >= out_F) continue;
                for (int co = 0; co < Cout; ++co)
                    tmp[(size_t)co * out_F + o] += t2[(size_t)co * lin + i];
            }
        }
        (void)strides_; (void)kernels_;
        // bias + center crop to olen
        const int dist = std::abs(olen - out_F) / 2;
        for (int co = 0; co < Cout; ++co)
            for (int f = 0; f < olen; ++f)
                dst[(size_t)co * Fdst + dst_start[bd] + f] = tmp[(size_t)co * out_F + f + dist] + dec_[dl].su_b[bd][co];
    }
}

// ---------------------------------------------------------------- full core for frame u
void BandNet::run_core_(long long u) {
    const Geo& g = geo_;
    const int Fr = g.f_dims[0], K = g.K, ring = 2 * K + 4;
    float* la = s_la_.data();

    // ---- lookahead block ----
    {
        float* gat = scratch_.data();
        float* gat2 = gat + (size_t)72 * Fr;
        for (int ci = 0; ci < 4; ++ci)
            for (int df = 0; df < 3; ++df)
                for (int dt = 0; dt < 6; ++dt) {
                    const long long fr = u + dt - 1;
                    const float* src = (fr >= 0)
                        ? spec_ring_.data() + (size_t)(((fr % ring) + ring) % ring) * 4 * Fr + (size_t)ci * Fr
                        : nullptr;
                    float* dst = gat + ((size_t)ci * 18 + df * 6 + dt) * Fr;
                    for (int f = 0; f < Fr; ++f) {
                        const int ff = f + df - 1;
                        dst[f] = (ff < 0 || ff >= Fr || !src) ? 0.f : src[ff];
                    }
                }
        gemm(la1_out_.data(), la1_w, gat, la1_b, 32, 72, Fr);
        for (size_t i = 0; i < (size_t)32 * Fr; ++i) la1_out_[i] = gelu_(la1_out_[i]);
        std::copy(la1_out_.begin(), la1_out_.end(), la1_ring_.begin() + (size_t)(((u % 3) + 3) % 3) * 32 * Fr);
        for (int ci = 0; ci < 32; ++ci)
            for (int df = 0; df < 3; ++df)
                for (int dt = 0; dt < 3; ++dt) {
                    const long long fr = u + dt - 2;
                    const float* src = la1_ring_.data() + (size_t)(((fr % 3) + 3) % 3) * 32 * Fr + (size_t)ci * Fr;
                    float* dst = gat2 + ((size_t)ci * 9 + df * 3 + dt) * Fr;
                    for (int f = 0; f < Fr; ++f) {
                        const int ff = f + df - 1;
                        dst[f] = (ff < 0 || ff >= Fr) ? 0.f : src[ff];
                    }
                }
        gemm(la, la2_w, gat2, la2_b, 4, 32 * 9, Fr);
        for (size_t i = 0; i < (size_t)4 * Fr; ++i) la[i] = gelu_(la[i]);
    }
    if (stage_) stage_("la_out", (int)(u + K), la, (size_t)4 * Fr);

    // ---- encoder levels ----
    const float* x = la;
    float* skips[3] = {s_skip0_.data(), s_skip1_.data(), s_skip2_.data()};
    float* outs[3] = {s_e0_.data(), s_e1_.data(), s_e2_.data()};
    for (int lv = 0; lv < 3; ++lv) {
        const int Cin = g.dims[lv], Cout = g.dims[lv + 1], F = g.f_dims[lv];
        const int F_out = g.f_dims[lv + 1], hid = g.hidden[lv];
        float* out = outs[lv];
        float* skip = skips[lv];
        const int strides[3] = {1, 4, 16}, kernels[3] = {3, 4, 16};
        size_t band_off = 0;
        for (int bd = 0; bd < 3; ++bd) {
            const int Lo = g.olen[lv][bd], Lb = g.len[lv][bd];
            const int s = strides[bd], kk = kernels[bd];
            const int st0 = g.band_start[lv][bd], pl = g.pad_l[lv][bd];
            const float* w = enc_[lv].sd_w[bd];
            const float* b = enc_[lv].sd_b[bd];
            for (int co = 0; co < Cout; ++co) {
                float* ob = sd_out_.data() + (size_t)co * Lb;
                std::fill(ob, ob + Lb, b[co]);
                for (int fo = 0; fo < Lb; ++fo)
                    for (int ci = 0; ci < Cin; ++ci) {
                        const float* wr = w + ((size_t)co * Cin + ci) * kk;
                        float acc = 0.f;
                        for (int kf = 0; kf < kk; ++kf) {
                            const int sf = st0 + fo * s + kf - pl;
                            acc += wr[kf] * ((sf < st0 || sf >= st0 + Lo) ? 0.f : x[(size_t)ci * F + sf]);
                        }
                        ob[fo] += acc;
                    }
            }
            if (stage_) { char nm[32]; snprintf(nm, sizeof nm, "sd%d_%d", lv, bd); stage_(nm, (int)(u + K), sd_out_.data(), (size_t)Cout * Lb); }
            conv_module_(sd_out_.data(), mod_out_.data(), lv, bd, Cout, hid, Lb);
            if (stage_) { char nm[32]; snprintf(nm, sizeof nm, "mod%d_%d", lv, bd); stage_(nm, (int)(u + K), mod_out_.data(), (size_t)Cout * Lb); }
            for (int c = 0; c < Cout; ++c)
                for (int i = 0; i < Lb; ++i)
                    skip[(size_t)c * F_out + band_off + i] = gelu_(mod_out_[(size_t)c * Lb + i]);
            band_off += (size_t)Lb;
        }
        if (stage_) { char nm[32]; snprintf(nm, sizeof nm, "skippregc%d", lv); stage_(nm, (int)(u + K), skip, (size_t)Cout * F_out); }
        global_conv_(out, skip, lv, Cout, F_out);
        if (stage_) {
            char nm[32];
            snprintf(nm, sizeof nm, "enc%d_out", lv); stage_(nm, (int)(u + K), out, (size_t)Cout * F_out);
            snprintf(nm, sizeof nm, "enc%d_skip", lv); stage_(nm, (int)(u + K), skip, (size_t)Cout * F_out);
        }
        x = out;
    }

    // ---- separation ----
    std::copy(s_e2_.begin(), s_e2_.end(), s_sep_.begin());
    for (int gi = 0; gi < 4; ++gi) sep_group_(s_sep_.data(), gi, u);
    if (stage_) stage_("sep_out", (int)(u + K), s_sep_.data(), (size_t)g.dims[3] * g.sep_f);

    // ---- decoder ----
    std::copy(s_sep_.begin(), s_sep_.end(), s_d0_.begin());
    float* din[4] = {s_d0_.data(), s_d1_.data(), s_d2_.data(), s_d3_.data()};
    for (int dl = 0; dl < 3; ++dl) {
        const int C = g.dims[3 - dl], F = g.f_dims[3 - dl];
        const float* skip = skips[2 - dl];
        cs_fusion_(s_fusion_tmp_.data(), din[dl], skip, dl, C, F, u);
        if (stage_) { char nm[32]; snprintf(nm, sizeof nm, "dec%d_fusion", dl); stage_(nm, (int)(u + K), s_fusion_tmp_.data(), (size_t)C * F); }
        const int Cout = (dl < 2) ? g.dims[2 - dl] : 16;
        su_layer_(din[dl + 1], s_fusion_tmp_.data(), dl, C, Cout, g.f_dims[2 - dl]);
        const int Fn = (dl < 2) ? g.f_dims[2 - dl] : Fr;
        if (stage_) { char nm[32]; snprintf(nm, sizeof nm, "dec%d_su", dl); stage_(nm, (int)(u + K), din[dl + 1], (size_t)Cout * Fn); }
    }

    // ---- synthesis: irfft per stem/channel + OLA ----
    {
        const int N = g.nfft;
        float* sig = s_sig_.data();
        for (int row = 0; row < 8; ++row) {
            const int spec_ch = row * 2;             // source-major layout (B, 4, 4, Fr, T)
            static thread_local std::vector<float> re, im;
            re.assign(N, 0.f); im.assign(N, 0.f);
            for (int f = 0; f < Fr; ++f) {
                const float vr = s_d3_[(size_t)(spec_ch + 0) * Fr + f];
                const float vi = s_d3_[(size_t)(spec_ch + 1) * Fr + f];
                re[f] = vr; im[f] = vi;
                if (f > 0 && f < N - f) { re[N - f] = vr; im[N - f] = -vi; }
            }
            for (int i = 0; i < N; ++i) im[i] = -im[i];
            fft_->impl->p.run(re.data(), im.data());
            const float sc = sqrtf((float)N) / (float)N;   // irfft * sqrt(N) (normalized istft)
            float* o = sig + (size_t)row * N;
            for (int i = 0; i < N; ++i) o[i] = re[i] * sc;
        }
        if (stage_) stage_("sig_frame", (int)(u + K), sig, (size_t)8 * N);
        ola_add_(sig);
    }
}

// ---------------------------------------------------------------- OLA / emit
void BandNet::ola_add_(const float* sig8) {
    const int N = geo_.nfft, Hh = geo_.hop;
    const long long k = frame_index_;
    const long long off = k * Hh - ola_base_;
    const size_t W = ola_den_.size();
    for (int c = 0; c < 8; ++c)
        for (int i = 0; i < N; ++i)
            ola_num_[(size_t)c * W + off + i] += sig8[(size_t)c * N + i];
    for (int i = 0; i < N; ++i) ola_den_[off + i] += 1.f;
    ++frame_index_;
    ++frames_emitted_;
    emit_ready_((k + 1) * Hh);
}

bool BandNet::emit_ready_(long long end) {
    if (end <= next_emit_) return false;
    const size_t lo = (size_t)(next_emit_ - ola_base_);
    const size_t hi = (size_t)(end - ola_base_);
    const size_t W = ola_den_.size();
    for (size_t i = lo; i < hi; ++i) {
        const float d = ola_den_[i] > 1e-8f ? ola_den_[i] : 1e-8f;
        for (int c = 0; c < 8; ++c) out_q_.push_back(ola_num_[c * W + i] / d);
    }
    for (int c = 0; c < 8; ++c) {
        std::copy(ola_num_.begin() + (size_t)c * W + hi, ola_num_.begin() + (size_t)(c + 1) * W,
                  ola_num_.begin() + (size_t)c * W);
        std::fill(ola_num_.begin() + (size_t)c * W + (W - hi), ola_num_.begin() + (size_t)(c + 1) * W, 0.f);
    }
    std::copy(ola_den_.begin() + hi, ola_den_.end(), ola_den_.begin());
    std::fill(ola_den_.begin() + (W - hi), ola_den_.end(), 0.f);
    ola_base_ += hi;
    next_emit_ = end;
    return true;
}
