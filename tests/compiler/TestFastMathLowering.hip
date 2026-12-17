// Compiled by TestFastMathLowering.bash, which checks the SPIR-V of each kernel.
#include <hip/hip_runtime.h>

#define KERNEL(NAME, EXPR)                                                     \
  extern "C" __global__ void NAME(float *o, float a, float b) { *o = (EXPR); }
#define KERNEL_F64(NAME, EXPR)                                                 \
  extern "C" __global__ void NAME(double *o, double a, double b) {             \
    *o = (EXPR);                                                               \
  }
#define KERNEL_SINCOS(NAME, FUNC)                                              \
  extern "C" __global__ void NAME(float *o, float a) { FUNC(a, o, o + 1); }

// Operators.
KERNEL(op_div, a / b)
KERNEL(op_addsub, (a + b) - a)
KERNEL(op_isnan, a != a ? 1.0f : 0.0f)

// Every spelling of the math functions.
KERNEL(f_cos, cosf(a))
KERNEL(o_cos, cos(a))
KERNEL(s_cos, std::cos(a))
KERNEL(f_exp, expf(a))
KERNEL(o_exp, exp(a))
KERNEL(s_exp, std::exp(a))
KERNEL(f_exp10, exp10f(a))
KERNEL(o_exp10, exp10(a))
KERNEL(f_exp2, exp2f(a))
KERNEL(o_exp2, exp2(a))
KERNEL(s_exp2, std::exp2(a))
KERNEL(f_log, logf(a))
KERNEL(o_log, log(a))
KERNEL(s_log, std::log(a))
KERNEL(f_log10, log10f(a))
KERNEL(o_log10, log10(a))
KERNEL(s_log10, std::log10(a))
KERNEL(f_log2, log2f(a))
KERNEL(o_log2, log2(a))
KERNEL(s_log2, std::log2(a))
KERNEL(f_pow, powf(a, b))
KERNEL(o_pow, pow(a, b))
KERNEL(s_pow, std::pow(a, b))
KERNEL(f_rsqrt, rsqrtf(a))
KERNEL(o_rsqrt, rsqrt(a))
KERNEL(f_sin, sinf(a))
KERNEL(o_sin, sin(a))
KERNEL(s_sin, std::sin(a))
KERNEL(f_sqrt, sqrtf(a))
KERNEL(o_sqrt, sqrt(a))
KERNEL(s_sqrt, std::sqrt(a))
KERNEL(f_tan, tanf(a))
KERNEL(o_tan, tan(a))
KERNEL(s_tan, std::tan(a))
KERNEL_SINCOS(f_sincos, sincosf)

// Arguments that are not all float select the double functions.
KERNEL(m_pow_int, pow(a, 2))
KERNEL(m_pow_double, pow(a, 2.5))
KERNEL_F64(d_sqrt, sqrt(a))
KERNEL_F64(d_pow, pow(a, b))

// Fast intrinsics.
KERNEL(i_cos, __cosf(a))
KERNEL(i_exp, __expf(a))
KERNEL(i_exp10, __exp10f(a))
KERNEL(i_log, __logf(a))
KERNEL(i_log10, __log10f(a))
KERNEL(i_log2, __log2f(a))
KERNEL(i_tan, __tanf(a))
KERNEL(i_div, __fdividef(a, b))
KERNEL(i_pow, __powf(a, b))
KERNEL_SINCOS(i_sincos, __sincosf)

// Intrinsics with a stated rounding. r_error is the rounding error of a + b,
// which is zero once the operations are reassociated.
KERNEL(r_add, __fadd_rn(a, b))
KERNEL(r_sub, __fsub_rn(a, b))
KERNEL(r_mul, __fmul_rn(a, b))
KERNEL(r_div, __fdiv_rn(a, b))
KERNEL(r_div_const, __fdiv_rn(a, 3.0f))
KERNEL(r_rcp, __frcp_rn(a))
KERNEL(r_sqrt, __fsqrt_rn(a))
KERNEL(r_rsqrt, __frsqrt_rn(a))
KERNEL(r_fma, __fmaf_rn(a, b, a))
KERNEL(r_muladd, __fadd_rn(__fmul_rn(a, b), a))
KERNEL(r_error, __fsub_rn(__fadd_rn(a, b), a))
KERNEL_F64(r_f64_add, __dadd_rn(a, b))
KERNEL_F64(r_f64_div, __ddiv_rn(a, 3.0))
KERNEL_F64(r_f64_rcp, __drcp_rn(a))
KERNEL_F64(r_f64_sqrt, __dsqrt_rn(a))
KERNEL_F64(r_f64_error, __dsub_rn(__dadd_rn(a, b), a))

int main() { return 0; }
