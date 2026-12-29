// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Single-thread protocol checks. Never invent another thread to release a
// lock. SRWLOCK is one pointer-sized word, including the static zero initializer.
#define SRW_EXCLUSIVE UINTPTR_MAX

static uintptr_t srw_state(void *lock) {
    uintptr_t state;
    memcpy(&state, lock, sizeof(state));
    return state;
}

static void set_srw(void *lock, uintptr_t state) {
    memcpy(lock, &state, sizeof(state));
}

void __kani_win32_InitializeSRWLock(void *lock) {
    set_srw(lock, 0);
}

uint8_t __kani_win32_TryAcquireSRWLockExclusive(void *lock) {
    if (srw_state(lock)) return 0;
    set_srw(lock, SRW_EXCLUSIVE);
    return 1;
}

uint8_t __kani_win32_TryAcquireSRWLockShared(void *lock) {
    uintptr_t state = srw_state(lock);
    if (state == SRW_EXCLUSIVE) return 0;
    __KANI_assert(state < SRW_EXCLUSIVE - 1, "SRW shared count overflow");
    set_srw(lock, state + 1);
    return 1;
}

void __kani_win32_AcquireSRWLockExclusive(void *lock) {
    __KANI_assert(!srw_state(lock), "exclusive SRW acquisition would block");
    set_srw(lock, SRW_EXCLUSIVE);
}

void __kani_win32_AcquireSRWLockShared(void *lock) {
    __KANI_assert(srw_state(lock) != SRW_EXCLUSIVE, "shared SRW acquisition would block");
    __kani_win32_TryAcquireSRWLockShared(lock);
}

void __kani_win32_ReleaseSRWLockExclusive(void *lock) {
    __KANI_assert(srw_state(lock) == SRW_EXCLUSIVE, "SRW lock is not exclusively held");
    set_srw(lock, 0);
}

void __kani_win32_ReleaseSRWLockShared(void *lock) {
    uintptr_t state = srw_state(lock);
    __KANI_assert(state && state != SRW_EXCLUSIVE, "SRW lock is not shared");
    set_srw(lock, state - 1);
}

// CRITICAL_SECTION is 40 bytes on x64. Its internal representation is
// opaque. Track initialized addresses independently of caller-owned bytes.
#define CS_LIMIT 4
static void *sections[CS_LIMIT];
static uint32_t depth[CS_LIMIT];

static unsigned section_slot(void *section) {
    __KANI_assert(section && __CPROVER_w_ok(section, 40), "invalid critical section storage");
    for (unsigned i = 0; i < CS_LIMIT; ++i)
        if (sections[i] == section) return i;
    return CS_LIMIT;
}

void __kani_win32_InitializeCriticalSection(void *section) {
    __KANI_assert(section_slot(section) == CS_LIMIT, "critical section already initialized");
    for (unsigned i = 0; i < CS_LIMIT; ++i) {
        if (sections[i]) continue;
        sections[i] = section;
        depth[i] = 0;
        return;
    }
    __KANI_assert(0, "critical section model bound exceeded");
}

static unsigned initialized_section(void *section) {
    unsigned i = section_slot(section);
    __KANI_assert(i < CS_LIMIT, "expected an initialized critical section");
    return i;
}

void __kani_win32_EnterCriticalSection(void *section) {
    unsigned i = initialized_section(section);
    __KANI_assert(depth[i] != UINT32_MAX, "critical section recursion overflow");
    ++depth[i];
}

int __kani_win32_TryEnterCriticalSection(void *section) {
    __kani_win32_EnterCriticalSection(section);
    return 1;
}

void __kani_win32_LeaveCriticalSection(void *section) {
    unsigned i = initialized_section(section);
    __KANI_assert(depth[i], "critical section is not held");
    --depth[i];
}

void __kani_win32_DeleteCriticalSection(void *section) {
    unsigned i = initialized_section(section);
    __KANI_assert(!depth[i], "cannot delete a held critical section");
    sections[i] = 0;
}
