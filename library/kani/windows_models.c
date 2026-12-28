// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT
#include "kani_lib.c"

int memcmp(const void *, const void *, size_t);
void *memmove(void *, const void *, size_t);
void *memset(void *, int, size_t);

// Force CBMC to load memory models at package time while cl.exe is available.
// The driver replaces this entry point with each proof harness before verification.
void kani_windows_link_models(void) {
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
