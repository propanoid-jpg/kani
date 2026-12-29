// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// These definitions are linked only for the x86_64-pc-windows-msvc target.
// Keep the names and signatures in sync with GotocCtx::windows_model.
static __CPROVER_thread_local uint32_t kani_last_error;
static __CPROVER_thread_local __CPROVER_bool kani_error_known;

uint32_t __kani_win32_GetLastError(void) {
    if (!kani_error_known) {
        __CPROVER_havoc_object(&kani_last_error);
        kani_error_known = 1;
    }
    return kani_last_error;
}

void __kani_win32_SetLastError(uint32_t code) {
    kani_last_error = code;
    kani_error_known = 1;
}
