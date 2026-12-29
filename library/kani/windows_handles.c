// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Single-process handle table. Each successful duplication gets a fresh
// identity so a closed token cannot accidentally become live again.
#define KANI_HANDLE_LIMIT 8
#define INHERIT 1u
#define PROTECT_FROM_CLOSE 2u
#define DUPLICATE_CLOSE_SOURCE 1u
#define DUPLICATE_SAME_ACCESS 2u
#define ERROR_INVALID_HANDLE 6u
#define ERROR_NOT_ENOUGH_MEMORY 8u

static unsigned handle_count;
static uint32_t handle_flags[KANI_HANDLE_LIMIT];
static __CPROVER_bool handle_live[KANI_HANDLE_LIMIT];

void *__kani_win32_GetCurrentProcess(void) {
    return (void *)(intptr_t)-1;
}

static int fail_handle(uint32_t code) {
    __kani_win32_SetLastError(code);
    return 0;
}

static int succeed_handle(void) {
    // The API does not guarantee preservation of last error on success.
    kani_error_known = 0;
    return 1;
}

// Numeric tokens are opaque. A caller cannot dereference a token to read
// the model's private flags, and no symbolic loop bound is needed.
static void *handle_token(unsigned i) {
    return (void *)(uintptr_t)(4u * (i + 1u));
}

static unsigned handle_slot(void *handle) {
    for (unsigned i = 0; i < KANI_HANDLE_LIMIT; ++i) {
        if (i < handle_count && handle == handle_token(i)) return i;
    }
    return KANI_HANDLE_LIMIT;
}

int __kani_win32_GetHandleInformation(void *handle, uint32_t *flags) {
    unsigned i = handle_slot(handle);
    if (i == KANI_HANDLE_LIMIT || !handle_live[i]) return fail_handle(ERROR_INVALID_HANDLE);
    *flags = handle_flags[i];
    return succeed_handle();
}

int __kani_win32_SetHandleInformation(void *handle, uint32_t mask, uint32_t flags) {
    unsigned i = handle_slot(handle);
    if (i == KANI_HANDLE_LIMIT || !handle_live[i]) return fail_handle(ERROR_INVALID_HANDLE);
    __KANI_assert(!(mask & ~(INHERIT | PROTECT_FROM_CLOSE)), "unsupported Win32 handle flags");
    handle_flags[i] = (handle_flags[i] & ~mask) | (flags & mask);
    return succeed_handle();
}

int __kani_win32_CloseHandle(void *handle) {
    unsigned i = handle_slot(handle);
    __KANI_assert(i != KANI_HANDLE_LIMIT, "CloseHandle requires an owned Win32 handle");
    __KANI_assert(handle_live[i], "CloseHandle called on an already closed handle");
    if (handle_flags[i] & PROTECT_FROM_CLOSE) return fail_handle(ERROR_INVALID_HANDLE);
    handle_live[i] = 0;
    return succeed_handle();
}

int __kani_win32_DuplicateHandle(void *from, void *source, void *to, void **out,
                                 uint32_t access, int inherit, uint32_t options) {
    void *self = __kani_win32_GetCurrentProcess();
    __KANI_assert(from == self && to == self, "unsupported cross-process duplication");
    __KANI_assert(out != 0, "Win32 model requires a duplicate output pointer");
    __KANI_assert((options & DUPLICATE_SAME_ACCESS) && !(options & ~3u),
                  "Win32 model requires DUPLICATE_SAME_ACCESS");
    if (source != self) {
        unsigned i = handle_slot(source);
        if (i == KANI_HANDLE_LIMIT || !handle_live[i]) return fail_handle(ERROR_INVALID_HANDLE);
        if (options & DUPLICATE_CLOSE_SOURCE) {
            __KANI_assert(!(handle_flags[i] & PROTECT_FROM_CLOSE),
                          "unsupported protected DUPLICATE_CLOSE_SOURCE");
            // Windows consumes the source even when duplication fails.
            handle_live[i] = 0;
        }
    }
    if (__VERIFIER_nondet___CPROVER_bool()) return fail_handle(ERROR_NOT_ENOUGH_MEMORY);
    __KANI_assert(handle_count < KANI_HANDLE_LIMIT, "Win32 handle model bound exceeded");
    unsigned i = handle_count++;
    handle_flags[i] = inherit ? INHERIT : 0;
    handle_live[i] = 1;
    *out = handle_token(i);
    return succeed_handle();
}
