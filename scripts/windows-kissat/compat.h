// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#include <intrin.h>
#define __attribute__(x)
#define __builtin_prefetch(a,b,c) ((void)0)
#define __BYTE_ORDER__ 1234
#define __ORDER_BIG_ENDIAN__ 4321
#define __builtin_clzl __builtin_clz
static inline int __builtin_clz(unsigned x) {
  unsigned long i;
  return _BitScanReverse(&i, x) ? 31 - (int)i : 32;
}
static inline int __builtin_clzll(unsigned long long x) {
  unsigned long i;
  return _BitScanReverse64(&i, x) ? 63 - (int)i : 64;
}
