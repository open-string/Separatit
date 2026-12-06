// band_net.h -- BandSCNetCausal streaming inference (plain C++, no deps beyond gguf_min.h).
// Faithful port of models/scnet/band_scnet_causal.py at 44.1 kHz, one hop frame per step.
#pragma once
#include <functional>
#include <memory>
#include <string>
#include <vector>

class BandNet {
public:
    // Stage callback for validation: called once per frame; data holds `n` floats.
    // Frame index matches make_band_refs.py naming (spec_in uses the raw frame, the
    // core stages use frame+K).
    using StageFn = std::function<void(const char* name, int frame, const float* data, size_t n)>;
    void set_stage_fn(StageFn fn) { stage_ = std::move(fn); }

    static std::unique_ptr<BandNet> open(const char* gguf_path, std::string& err);
    ~BandNet();

    void push(const float* L, const float* R, int n);   // planar stereo @44100
    void flush_tail();                                  // end-of-stream drain
    int  drain(float* out8, int max_per_ch);            // planar [stem*2+ch][t]
    int  pending() const { return (int)(out_q_.size() / 8); }

    int nfft() const { return geo_.nfft; }
    int hop() const { return geo_.hop; }
    int lookahead() const { return geo_.K; }
    int algorithmic_latency_samples() const { return geo_.nfft - geo_.hop + geo_.K * geo_.hop; }
    long long frames_seen() const { return frames_seen_; }
    long long frames_emitted() const { return frames_emitted_; }

private:
    BandNet() = default;
    struct Geo {
        int nfft = 4096, hop = 1024, K = 4;
        int dims[4] = {4, 32, 64, 128};
        int f_dims[4] = {2049, 0, 0, 0};
        int band_start[3][3] = {};
        int olen[3][3] = {}, len[3][3] = {};
        int pad_l[3][3] = {}, pad_r[3][3] = {};
        int depth[3] = {3, 2, 1};
        int hidden[3] = {8, 16, 32};
        int heads = 4, window = 256, groups = 8;
        int sep_f = 0;
    } geo_;

    struct ConvModuleW {
        const float *n0_w = nullptr, *n0_b = nullptr;
        const float *c1_w = nullptr, *c1_b = nullptr;      // (2hid, C, 3)
        const float *c2_w = nullptr, *c2_b = nullptr;      // (hid, 1, 3)
        const float *n1_w = nullptr, *n1_b = nullptr;
        const float *pw_w = nullptr, *pw_b = nullptr;      // (C, hid, 1)
    };
    struct EncoderLvl {
        const float *sd_w[3] = {}, *sd_b[3] = {};
        std::vector<ConvModuleW> mods[3];                   // [band][layer]
        const float *gc_w = nullptr, *gc_b = nullptr;
    };
    struct CmhsaW {
        const float *q_w = nullptr, *q_b = nullptr, *q_p = nullptr, *q_n_w = nullptr, *q_n_b = nullptr;
        const float *k_w = nullptr, *k_b = nullptr, *k_p = nullptr, *k_n_w = nullptr, *k_n_b = nullptr;
        const float *v_w = nullptr, *v_b = nullptr, *v_p = nullptr, *v_n_w = nullptr, *v_n_b = nullptr;
        const float *o_w = nullptr, *o_b = nullptr, *o_p = nullptr, *o_n_w = nullptr, *o_n_b = nullptr;
    };
    struct DecLvl {
        CmhsaW cm;
        const float *gate_down_w = nullptr, *gate_up_w = nullptr;
        const float *gate_n_w = nullptr, *gate_n_b = nullptr;
        const float *gate_lin_w = nullptr, *gate_lin_b = nullptr;
        const float *glu_conv_w = nullptr, *glu_conv_b = nullptr;
        const float *glu_pw_w = nullptr, *glu_pw_b = nullptr;
        const float *su_w[3] = {}, *su_b[3] = {};
        std::vector<float> su_wt[3];   // per band, tap-major (Cout, Cin) planes: [kf][co*Cin+ci]
    };
    struct SepGroup {
        const float *f0_n_w = nullptr, *f0_n_b = nullptr, *f0_c_w = nullptr, *f0_c_b = nullptr, *f0_a = nullptr;
        const float *sq_w = nullptr, *sq_b = nullptr;
        const float *band_w[8] = {}, *band_b[8] = {};
        const float *us_w = nullptr, *us_b = nullptr;
        const float *f1_n_w = nullptr, *f1_n_b = nullptr, *f1_c_w = nullptr, *f1_c_b = nullptr, *f1_a = nullptr;
        const float *n1_w = nullptr, *n1_b = nullptr;
        const float *qkv_w = nullptr, *qkv_b = nullptr, *att_w = nullptr, *att_b = nullptr;
        const float *n2_w = nullptr, *n2_b = nullptr;
        const float *fc1_w = nullptr, *fc1_b = nullptr, *fc2_w = nullptr, *fc2_b = nullptr;
        const float *tc_w[3] = {}, *tc_b[3] = {};
        const float *gn_w = nullptr, *gn_b = nullptr;
    };
    EncoderLvl enc_[3];
    DecLvl dec_[3];
    SepGroup sep_[4];
    const float *la1_w = nullptr, *la1_b = nullptr, *la2_w = nullptr, *la2_b = nullptr;
    struct GgufHolder;
    std::unique_ptr<GgufHolder> gguf_;

    struct FFT { struct Impl; std::unique_ptr<Impl> impl; FFT(); ~FFT(); };
    std::unique_ptr<FFT> fft_;

    std::vector<float> win_[2];
    long long frames_seen_ = 0, total_fed_ = 0, frames_emitted_ = 0;
    int pending_ = 0;
    bool flushed_ = false;

    std::vector<float> spec_ring_;                 // (K+2) x 4 x Fr
    std::vector<float> la1_ring_;                  // 3 x 32 x Fr

    struct BandCmState {
        std::vector<float> c1s, c2s;               // (depth, 2, C|hid, Fb)
    };
    struct EncLvlState {
        std::vector<BandCmState> band;
        std::vector<float> gc_state;               // (C, F+2, 2)
    };
    EncLvlState es_[3];

    struct SepState {
        std::vector<float> kc, vc;                 // F*H*W*dh rings
        std::vector<int> kfill;                    // unused (window semantics implicit)
        std::vector<float> t_state[3];             // per tconv: (4, 256, F)
    };
    SepState ss_[4];

    struct CmState {
        std::vector<float> kc, vc;                 // H*W*(kdim|vdim)
        std::vector<int> kpos;
        int kdim = 0, vdim = 0, cd = 0;
    };
    CmState ds_[3];

    std::vector<float> ola_num_, ola_den_;
    long long ola_base_ = 0, next_emit_ = 0, frame_index_ = 0;
    std::vector<float> out_q_;
    StageFn stage_;

    std::vector<float> s_spec_, s_la_, s_e0_, s_e1_, s_e2_, s_sep_;
    std::vector<float> s_d0_, s_d1_, s_d2_, s_d3_;
    std::vector<float> s_skip0_, s_skip1_, s_skip2_, s_fusion_tmp_, s_sig_;
    std::vector<float> la1_out_, scratch_, cscratch_, sd_out_, fscratch_, mod_out_;

    void process_hop_(const float* L, const float* R);
    void run_core_(long long u);
    void conv_module_(const float* x, float* out, int lv, int bd, int C, int hid, int Lb);
    void global_conv_(float* out, const float* in, int lv, int C, int F);
    void fconv_(float* dst, const float* src, const float* n_w, const float* n_b,
                const float* c_w, const float* c_b, const float* act, int C, int F);
    void fbl_(float* dst, const float* src, const SepGroup& s, int C, int F);
    void nb_attn_(float* x, const SepGroup& s, SepState& st, long long u);
    void nb_ffn_(float* x, const SepGroup& s, SepState& st);
    void sep_group_(float* x, int gi, long long u);
    void cs_fusion_(float* dst, const float* x, const float* skip, int dl, int C, int F, long long u);
    void su_layer_(float* dst, const float* src, int dl, int Cin, int Cout, int F_next);
    void ola_add_(const float* sig8);
    bool emit_ready_(long long end);
};
