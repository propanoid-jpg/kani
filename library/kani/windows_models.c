// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT
#include "kani_lib.c"

int memcmp(const void *, const void *, size_t);
void *memmove(void *, const void *, size_t);
void *memset(void *, int, size_t);

__CPROVER_bool __VERIFIER_nondet___CPROVER_bool(void);

#include "windows_api.c"
#include "windows_heap.c"
#include "windows_handles.c"
#include "windows_paths.c"
#include "windows_files.c"
#include "windows_io.c"
#include "windows_tls.c"
#include "windows_locks.c"
#include "windows_wait.c"

// Use CBMC's library implementations for both Rust floating point widths.
// Force model selection before removing the packaging entry point.
#define DECLARE_MATH(name) \
    double name(double);   \
    float name##f(float)
DECLARE_MATH(ceil);
DECLARE_MATH(floor);
DECLARE_MATH(round);
DECLARE_MATH(trunc);
DECLARE_MATH(sqrt);
DECLARE_MATH(fabs);

static void link_math_models(double x) {
#define LINK_MATH(name) \
    (void)name(x);       \
    (void)name##f((float)x)
    LINK_MATH(ceil);
    LINK_MATH(floor);
    LINK_MATH(round);
    LINK_MATH(trunc);
    LINK_MATH(sqrt);
    LINK_MATH(fabs);
}

// Force CBMC to load memory models at package time while cl.exe is available.
// The driver replaces this entry point with each proof harness before verification.
void kani_windows_link_models(void) {
    link_math_models(1.0);
    void *a = malloc(1);
    void *b = calloc(1, 1);
    if (a && b) {
        memset(a, 0, 1);
        memcpy(a, b, 1);
        memmove(b, a, 1);
        (void)memcmp(a, b, 1);
    }
    free(a);
    free(b);
}
