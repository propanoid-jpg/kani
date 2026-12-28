// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Forced include for the CaDiCaL library only. MSVC has no GNU format
// attributes. The omitted prefetches are cache hints.
#define __PRETTY_FUNCTION__ __FUNCSIG__
#define __attribute__(x)
#define __builtin_unreachable() __assume(0)
#define __builtin_prefetch(a,b,c) ((void)0)
#include <intrin.h>

// Count leading zeroes without requiring LZCNT on the target CPU.
static inline int __builtin_clz(unsigned x) {
  unsigned long i;
  return _BitScanReverse(&i, x) ? 31 - (int)i : 32;
}
