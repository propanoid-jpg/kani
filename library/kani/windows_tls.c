// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// One modeled thread. Retire freed keys so stale indices remain detectable.
#define TLS_LIMIT 8
#define ERROR_INVALID_PARAMETER 87u
static unsigned tls_count;
static __CPROVER_bool tls_live[TLS_LIMIT];
static __CPROVER_thread_local void *tls_values[TLS_LIMIT];

uint32_t __kani_win32_TlsAlloc(void) {
    if (__VERIFIER_nondet___CPROVER_bool()) {
        __kani_win32_SetLastError(ERROR_NOT_ENOUGH_MEMORY);
        return UINT32_MAX;
    }
    __KANI_assert(tls_count < TLS_LIMIT, "Win32 TLS key model bound exceeded");
    unsigned key = tls_count++;
    tls_live[key] = 1;
    tls_values[key] = 0;
    kani_error_known = 0;
    return key;
}

static void check_tls(uint32_t key) {
    __KANI_assert(key < tls_count && tls_live[key], "Win32 expected a live TLS key");
}

void *__kani_win32_TlsGetValue(uint32_t key) {
    check_tls(key);
    __kani_win32_SetLastError(0);
    return tls_values[key];
}

int __kani_win32_TlsSetValue(uint32_t key, void *value) {
    check_tls(key);
    tls_values[key] = value;
    return succeed_handle();
}

int __kani_win32_TlsFree(uint32_t key) {
    check_tls(key);
    tls_live[key] = 0;
    tls_values[key] = 0;
    return succeed_handle();
}
