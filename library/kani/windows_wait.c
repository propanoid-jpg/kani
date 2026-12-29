// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Sequential waits can observe the current state or expire. A wait that
// needs another thread for progress cannot be proved by this backend.
#define WAIT_TIMEOUT 258u
#define WAIT_FAILED UINT32_MAX
#define ERROR_TIMEOUT 1460u
static __CPROVER_bool event_manual[KANI_HANDLE_LIMIT];
static __CPROVER_bool event_set[KANI_HANDLE_LIMIT];

void *__kani_win32_CreateEventW(const void *security, int manual, int initial, const uint16_t *name) {
    __KANI_assert(!security && !name, "only unnamed Win32 events are modeled");
    if (__VERIFIER_nondet___CPROVER_bool()) {
        fail_handle(ERROR_NOT_ENOUGH_MEMORY);
        return 0;
    }
    unsigned i = handle_count;
    void *handle = issue_handle(0, 0);
    handle_event[i] = i + 1;
    event_manual[i] = manual != 0;
    event_set[i] = initial != 0;
    kani_error_known = 0;
    return handle;
}

static int signal_event(void *handle, int signaled) {
    unsigned i = handle_slot(handle);
    if (i == KANI_HANDLE_LIMIT || !handle_live[i] || !handle_event[i])
        return fail_handle(ERROR_INVALID_HANDLE);
    event_set[handle_event[i] - 1] = signaled != 0;
    return succeed_handle();
}

int __kani_win32_SetEvent(void *handle) {
    return signal_event(handle, 1);
}

int __kani_win32_ResetEvent(void *handle) {
    return signal_event(handle, 0);
}

uint32_t __kani_win32_WaitForSingleObject(void *handle, uint32_t timeout) {
    if (handle != __kani_win32_GetCurrentProcess()) {
        unsigned i = handle_slot(handle);
        if (i == KANI_HANDLE_LIMIT || !handle_live[i]) {
            fail_handle(ERROR_INVALID_HANDLE);
            return WAIT_FAILED;
        }
        __KANI_assert(!handle_file[i], "waiting on file I/O is not modeled");
        if (handle_event[i]) {
            unsigned id = handle_event[i] - 1;
            if (event_set[id]) {
                if (!event_manual[id]) event_set[id] = 0;
                return 0;
            }
        }
    }
    __KANI_assert(timeout != UINT32_MAX, "infinite wait requires another thread");
    return WAIT_TIMEOUT;
}

int __kani_win32_WaitOnAddress(const void *address, const void *compare, size_t size,
                                uint32_t timeout) {
    if (size != 1 && size != 2 && size != 4 && size != 8)
        return fail_handle(ERROR_INVALID_PARAMETER);
    if (memcmp(address, compare, size)) return succeed_handle();
    __KANI_assert(timeout != UINT32_MAX, "address wait requires another thread");
    // The Win32 contract allows early wakeups even without a value change.
    return __VERIFIER_nondet___CPROVER_bool() ? succeed_handle() : fail_handle(ERROR_TIMEOUT);
}

void __kani_win32_WakeByAddressSingle(void *address) {
    // No other modeled threads can be waiting.
}

void __kani_win32_WakeByAddressAll(void *address) {
    // No other modeled threads can be waiting.
}
