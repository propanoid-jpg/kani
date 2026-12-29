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

// x64 SYSTEM_INFO is 48 bytes. Keep unconstrained machine-specific fields
// symbolic instead of guessing CPU counts, addresses or feature masks.
void __kani_win32_GetSystemInfo(void *out) {
    uint32_t fields[12];
    __CPROVER_havoc_object(&fields);
    fields[0] = 9;       // PROCESSOR_ARCHITECTURE_AMD64, reserved = 0
    fields[1] = 4096;    // dwPageSize
    fields[10] = 65536;  // dwAllocationGranularity
    memcpy(out, fields, sizeof(fields));
}
