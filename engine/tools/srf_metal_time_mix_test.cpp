#include "ggml-metal.h"
#include "ggml.h"

#include <cmath>
#include <cstdio>
#include <memory>
#include <vector>

namespace {

using Context = std::unique_ptr<ggml_context, decltype(&ggml_free)>;
using Buffer = std::unique_ptr<ggml_backend_buffer, decltype(&ggml_backend_buffer_free)>;

std::vector<float> signal(size_t count, float phase, float amplitude) {
    std::vector<float> data(count);
    for (size_t i = 0; i < count; ++i) data[i] = amplitude * std::sin(float(i) * 0.193f + phase);
    return data;
}

bool check(ggml_context* ctx, ggml_backend_t backend, ggml_tensor* result,
           const std::vector<float>& expected, const char* operation) {
    auto* graph = ggml_new_graph(ctx);
    ggml_build_forward_expand(graph, result);
    if (ggml_backend_graph_compute(backend, graph) != GGML_STATUS_SUCCESS) return false;

    std::vector<float> got(expected.size());
    ggml_backend_tensor_get(result, got.data(), 0, got.size() * sizeof(float));
    for (size_t i = 0; i < got.size(); ++i) {
        if (!(std::abs(got[i] - expected[i]) <= 3e-5f * (1.0f + std::abs(expected[i])))) {
            std::fprintf(stderr, "%s disagrees at element %zu: %.8g vs %.8g\n",
                         operation, i, got[i], expected[i]);
            return false;
        }
    }
    return true;
}

bool check_depthwise(ggml_backend_t backend, int frames) {
    constexpr int channels = 128, bands = 3, tap_count = 7;
    constexpr float eps = 1e-5f;
    const auto input = signal(channels * frames * bands, 0.17f, 1.3f);
    const auto bias = signal(channels, 0.8f, 0.21f);
    const auto scale = signal(channels, 0.53f, 1.17f);
    const auto weights = signal(channels * tap_count, 0.23f, 0.45f);
    std::vector<ggml_fp16_t> taps(weights.size());
    for (size_t i = 0; i < weights.size(); ++i) taps[i] = ggml_fp32_to_fp16(weights[i]);

    Context ctx(ggml_init({2 << 20, nullptr, true}), ggml_free);
    if (!ctx) return false;
    auto* x = ggml_new_tensor_3d(ctx.get(), GGML_TYPE_F32, channels, frames, bands);
    auto* w = ggml_new_tensor_2d(ctx.get(), GGML_TYPE_F16, channels, tap_count);
    auto* b = ggml_new_tensor_1d(ctx.get(), GGML_TYPE_F32, channels);
    auto* s = ggml_new_tensor_1d(ctx.get(), GGML_TYPE_F32, channels);
    auto* result = ggml_srf_depthwise_rms(ctx.get(), x, w, b, s, eps);
    Buffer buffer(ggml_backend_alloc_ctx_tensors(ctx.get(), backend), ggml_backend_buffer_free);
    if (!buffer) return false;
    ggml_backend_tensor_set(x, input.data(), 0, ggml_nbytes(x));
    ggml_backend_tensor_set(w, taps.data(), 0, ggml_nbytes(w));
    ggml_backend_tensor_set(b, bias.data(), 0, ggml_nbytes(b));
    ggml_backend_tensor_set(s, scale.data(), 0, ggml_nbytes(s));

    std::vector<float> expected(input.size());
    for (int band = 0; band < bands; ++band)
        for (int f = 0; f < frames; ++f) {
            const int row = (band * frames + f) * channels;
            float squares = 0.0f;
            for (int c = 0; c < channels; ++c) {
                float y = bias[c];
                for (int tap = 0; tap < tap_count; ++tap) {
                    const int src = f + tap - 3;
                    if (src < 0 || src >= frames) continue;
                    const float sample = input[(band * frames + src) * channels + c];
                    const float rounded = ggml_fp16_to_fp32(ggml_fp32_to_fp16(sample));
                    y += rounded * ggml_fp16_to_fp32(taps[tap * channels + c]);
                }
                expected[row + c] = y;
                squares += y * y;
            }
            const float inv_rms = 1.0f / std::sqrt(squares / channels + eps);
            for (int c = 0; c < channels; ++c) expected[row + c] *= inv_rms * scale[c];
        }
    return check(ctx.get(), backend, result, expected, "depthwise RMS");
}

bool check_grn(ggml_backend_t backend, int valid, int first, int count) {
    constexpr int channels = 341, frames = 51, bands = 3;
    const auto input = signal(channels * frames * bands, 0.15f, 0.27f);
    const auto gamma = signal(channels, 0.61f, 1.2f);
    const auto beta = signal(channels, 0.95f, 0.34f);
    Context ctx(ggml_init({2 << 20, nullptr, true}), ggml_free);
    if (!ctx) return false;
    auto* x = ggml_new_tensor_3d(ctx.get(), GGML_TYPE_F32, channels, frames, bands);
    auto* g = ggml_new_tensor_1d(ctx.get(), GGML_TYPE_F32, channels);
    auto* b = ggml_new_tensor_1d(ctx.get(), GGML_TYPE_F32, channels);
    auto* result = ggml_srf_grn(ctx.get(), x, g, b, valid, first, count);
    Buffer buffer(ggml_backend_alloc_ctx_tensors(ctx.get(), backend), ggml_backend_buffer_free);
    if (!buffer) return false;
    ggml_backend_tensor_set(x, input.data(), 0, ggml_nbytes(x));
    ggml_backend_tensor_set(g, gamma.data(), 0, ggml_nbytes(g));
    ggml_backend_tensor_set(b, beta.data(), 0, ggml_nbytes(b));

    std::vector<float> expected(channels * count * bands);
    for (int band = 0; band < bands; ++band) {
        float norms[channels], sum = 0.0f;
        for (int c = 0; c < channels; ++c) {
            float squares = 0.0f;
            for (int f = frames - valid; f < frames; ++f) {
                const float v = input[(band * frames + f) * channels + c];
                squares += v * v;
            }
            norms[c] = std::sqrt(squares);
            sum += norms[c];
        }
        const float mean = sum / channels + 1e-6f;
        for (int f = 0; f < count; ++f)
            for (int c = 0; c < channels; ++c) {
                const float v = input[(band * frames + first + f) * channels + c];
                expected[(band * count + f) * channels + c] = ((v * (norms[c] / mean)) * gamma[c] + beta[c]) + v;
            }
    }
    return check(ctx.get(), backend, result, expected, "global response normalization");
}

} // namespace

int main() {
    std::unique_ptr<ggml_backend, decltype(&ggml_backend_free)> backend(ggml_backend_metal_init(), ggml_backend_free);
    if (!backend || !ggml_backend_metal_supports_family(backend.get(), 7)) return 77;
    return check_depthwise(backend.get(), 1) && check_depthwise(backend.get(), 51) &&
           check_grn(backend.get(), 51, 0, 51) && check_grn(backend.get(), 24, 23, 24) ? 0 : 1;
}
