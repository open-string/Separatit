#include "portable_math.h"
#include <Eigen/Core>

void vvtanhf(float* y, const float* x, const int* n) {
    Eigen::Map<Eigen::ArrayXf>(y, *n) = Eigen::Map<const Eigen::ArrayXf>(x, *n).tanh();
}
void vvexpf(float* y, const float* x, const int* n) {
    Eigen::Map<Eigen::ArrayXf>(y, *n) = Eigen::Map<const Eigen::ArrayXf>(x, *n).exp();
}

void cblas_sgemm(ScnetBlasOrder, ScnetTranspose ta, ScnetTranspose tb, int m, int n, int k,
                 float alpha, const float* a, int lda, const float* b, int ldb, float beta, float* c, int ldc) {
    using Matrix = Eigen::Matrix<float, Eigen::Dynamic, Eigen::Dynamic, Eigen::RowMajor>;
    using Stride = Eigen::OuterStride<>;
    using Input = Eigen::Map<const Matrix, Eigen::Unaligned, Stride>;
    const Input lhs(a, ta == CblasTrans ? k : m, ta == CblasTrans ? m : k, Stride(lda));
    const Input rhs(b, tb == CblasTrans ? n : k, tb == CblasTrans ? k : n, Stride(ldb));
    Eigen::Map<Matrix, Eigen::Unaligned, Stride> dst(c, m, n, Stride(ldc));
    auto multiply = [&](const auto& left, const auto& right) {
        if (beta == 0) dst.noalias() = alpha * left * right;
        else {
            if (beta != 1) dst *= beta;
            dst.noalias() += alpha * left * right;
        }
    };
    if (ta == CblasTrans) {
        if (tb == CblasTrans) multiply(lhs.transpose(), rhs.transpose());
        else multiply(lhs.transpose(), rhs);
    } else if (tb == CblasTrans) multiply(lhs, rhs.transpose());
    else multiply(lhs, rhs);
}
