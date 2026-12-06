// band_stream.h — BandSCNetCausal engine adapter (see band_stream.cpp).  48 kHz planar stereo
// in, finalized planar 8-channel (stem*2 + ch) out; the 44.1 kHz model runs behind streaming
// polyphase resamplers.
#pragma once
#include <memory>
#include <string>

#include "band_net.h"

namespace srf {
namespace band {

class BandEngine {
public:
    static constexpr int kHostRate = 48000;
    static constexpr int kChannels = 8;            // 4 stems * 2

    static std::unique_ptr<BandEngine> open(const char* gguf_path, std::string& err);
    ~BandEngine();   // out of line: BandResamplers is incomplete in this header

    // Planar stereo 48 kHz in; finalized 8-channel planar samples accumulate for read().
    void push(const float* L, const float* R, int n);

    // Host-domain (48 kHz) samples from an input sample to its fully emitted output.
    long long latency_host_samples() const;

    // Reset drops all stream state; the weights are reloaded (BandNet has no reset).
    bool reset(std::string& err);

    // End of stream: complete the partial hop with silence, release the model's lookahead
    // frames and drain everything the latency still holds back.
    void flush();

    // Move up to `max` finalized samples per channel into out8 (planar [ch][t]); returns count.
    int read(float* out8, int max);

    long long steps() const { return steps_; }
    double step_ms_p95() const { return p95_; }
    double step_ms_total() const { return total_ms_; }

private:
    BandEngine(const char* gguf_path, std::unique_ptr<BandNet> net);
    void run_ready_();
    void pump_out_();
    void note_step_(double ms);

    std::string gguf_path_;
    std::unique_ptr<BandNet> net_;
    std::unique_ptr<struct BandResamplers> res_;   // down_ x2, up_ x8 (defined in the .cpp)
    std::vector<float> in_[2], mid_[2];
    std::vector<float> out_[kChannels];
    std::vector<float> frame8_, up_scratch_;
    std::vector<double> window_ms_;   // rolling step-time window for the p95
    long long steps_ = 0;
    double p95_ = 0.0, total_ms_ = 0.0;
};

}  // namespace band
}  // namespace srf
