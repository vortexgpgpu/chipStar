#!/bin/bash
# Check what fast math changes in the device code, and what it must not:
#  - the fast-math options, their order, and the commands they are no use to;
#  - the float math functions: one result for every spelling;
#  - the fast intrinsics, which CHIP_NATIVE_FAST_INTRINSICS also affects;
#  - the intrinsics with a stated rounding (__fadd_rn, ...), which stay exact.
set -eu

SRC=@CMAKE_CURRENT_SOURCE_DIR@/TestFastMathLowering.hip
OUT_DIR=@CMAKE_CURRENT_BINARY_DIR@/TestFastMathLowering.d
HIPCC=@CMAKE_BINARY_DIR@/bin/hipcc
LLVM_SPIRV=@LLVM_SPIRV@
NATIVE_INTRINSICS=@CHIP_NATIVE_FAST_INTRINSICS@

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
cd "$OUT_DIR"
failures=0

# Prints "<kernel>: <operation>..." for each kernel: its FP operations in order,
# with an "f64." prefix on those that return a double and, after a colon, the
# freedom their FPFastMathMode gives the driver.
list_operations() {
  awk '
    function has(mode, bit) { return int(mode / bit) % 2 }
    function freedom(mode,    fast, text) {
      fast = has(mode, 16)
      if (fast || has(mode, 8)) text = text ",recip"
      if (fast || has(mode, 131072)) text = text ",reassoc"
      if (fast || has(mode, 65536)) text = text ",contract"
      return text == "" ? "" : ":" substr(text, 2)
    }
    $2 == "Name" { gsub(/"/, "", $4); name[$3] = $4 }
    $2 == "Decorate" && $4 == "FPFastMathMode" { mode[$3] = $5 }
    $2 == "TypeFloat" && $4 == 64 { width[$3] = "f64." }
    $2 == "Function" { kernel = name[$4]; operations = "" }
    $2 == "ExtInst" { operations = operations " " width[$3] $6 }
    $2 ~ /^(F(Add|Sub|Mul|Div|maKHR)|Unordered|IsNan)$/ {
      operations = operations " " width[$3] $2 freedom(mode[$4])
    }
    $2 == "FunctionEnd" && kernel != "" { print kernel ":" operations }'
}

# compile <mode> [<hipcc option>...]
compile() {
  mode=$1
  shift
  mkdir "$mode"
  (cd "$mode" && "$HIPCC" -O2 --save-temps "$@" -c "$SRC" -o test.o \
    > hipcc.log 2>&1) || { cat "$mode/hipcc.log"; exit 1; }
  "$LLVM_SPIRV" --to-text "$mode"/*.out -o "$mode/spirv.txt"
  list_operations < "$mode/spirv.txt" > "$mode/operations.txt"
}

# expect <kernel> [<operation>...], in the last compiled mode
expect() {
  local kernel=$1 actual
  shift
  actual=$(sed -n "s/^$kernel: *//p" "$mode/operations.txt")
  if ! grep -q "^$kernel:" "$mode/operations.txt" || [ "$actual" != "$*" ]; then
    echo "FAIL: $mode: $kernel: expected '$*', got '$actual'"
    failures=$((failures + 1))
  fi
}

# The float functions: "" for OpenCL's accurate ones, or native_.
expect_functions() {
  local prefix=$1 freedom=$2 f
  for f in cos exp log sin sqrt tan exp2 log10 log2; do
    expect f_$f $prefix$f
    expect o_$f $prefix$f
    expect s_$f $prefix$f
  done
  for f in exp10 rsqrt; do
    expect f_$f $prefix$f
    expect o_$f $prefix$f
  done
  if [ -z "$prefix" ]; then
    expect f_pow pow
    expect s_pow pow
    expect f_sincos sincos
  else
    for f in f_pow o_pow s_pow; do
      expect $f native_log2 FMul:$freedom native_exp2
    done
    expect f_sincos native_sin native_cos
  fi
  expect d_sqrt f64.sqrt
  expect d_pow f64.pow
}

expect_fast_intrinsics() {
  local prefix=$1 freedom=$2 f
  for f in cos exp exp10 log log10 log2 tan; do
    expect i_$f $prefix$f
  done
  expect i_pow ${prefix}log2 FMul:$freedom ${prefix}exp2
  if [ -z "$prefix" ]; then
    expect i_div FDiv:$freedom
    expect i_sincos sincos
  else
    expect i_div native_divide
    expect i_sincos native_sin native_cos
  fi
}

# The same in every mode.
expect_rounded_intrinsics() {
  expect r_add FAdd
  expect r_sub FSub
  expect r_mul FMul
  expect r_div FDiv
  expect r_div_const FDiv
  expect r_rcp FDiv
  expect r_sqrt sqrt
  expect r_rsqrt sqrt FDiv
  expect r_fma FmaKHR
  expect r_muladd FMul FAdd
  expect r_error FAdd FSub
  expect r_f64_add f64.FAdd
  expect r_f64_div f64.FDiv
  expect r_f64_rcp f64.FDiv
  expect r_f64_sqrt f64.sqrt
  expect r_f64_error f64.FAdd f64.FSub
}

expect_default() {
  expect op_div FDiv:contract
  expect op_addsub FAdd:contract FSub:contract
  expect op_isnan Unordered
  expect_functions "" contract
  expect_rounded_intrinsics
  if [ "$NATIVE_INTRINSICS" = ON ]; then
    expect_fast_intrinsics native_ contract
  else
    expect_fast_intrinsics "" contract
  fi
}

compile default
expect_default

# A divide may use a reciprocal; NaNs and the order of operations stay.
compile use_fast_math --use_fast_math
expect op_div FDiv:recip,contract
expect op_addsub FAdd:recip,contract FSub:recip,contract
expect op_isnan Unordered
expect_functions native_ recip,contract
expect_fast_intrinsics native_ recip,contract
expect_rounded_intrinsics

compile ffast_math -ffast-math
expect op_div FDiv:recip,reassoc,contract
expect op_addsub
expect op_isnan
expect_functions native_ recip,reassoc,contract
expect_fast_intrinsics native_ recip,reassoc,contract
expect_rounded_intrinsics

# Later options override -ffast-math.
compile no_finite_math_only -ffast-math -fno-finite-math-only
expect op_div FDiv:recip,reassoc,contract
expect op_isnan Unordered
compile no_fast_math -ffast-math -fno-fast-math
expect_default

# An option behind -Xarch_device is clang's own.
compile xarch_device -Xarch_device -ffast-math
expect op_div FDiv:recip,reassoc,contract

# Commands without HIP sources have no use for the device options.
echo 'int main(void) { return 0; }' > main.c
for option in -ffast-math --use_fast_math; do
  "$HIPCC" $option -Werror=unused-command-line-argument -c main.c -o main.o
  "$HIPCC" $option -Werror=unused-command-line-argument main.o -o main
done

if [ $failures -ne 0 ]; then
  echo "FAILED: $failures checks"
  exit 1
fi
echo "PASSED"
