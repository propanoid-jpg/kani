// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Process heap only. Heap pointers are real CBMC allocations, so the normal
// bounds and lifetime checks still apply to loads and stores from Rust.
#define HEAP_ZERO_MEMORY 8u
#define HEAP_REALLOC_IN_PLACE_ONLY 16u
#define KANI_HEAP_SLOTS 8

static char process_heap;
static void *live_blocks[KANI_HEAP_SLOTS];

void *__kani_win32_GetProcessHeap(void) {
    return &process_heap;
}

static void check_heap(void *heap, uint32_t flags, uint32_t supported) {
    __KANI_assert(heap == &process_heap, "Win32 expected the process heap");
    __KANI_assert((flags & ~supported) == 0, "unsupported Win32 heap flags");
}

// Looking up NULL reserves a free slot. Never turn a model bound into an
// allocation failure, which could make the success branch unreachable.
static unsigned block_slot(void *ptr) {
    for (unsigned i = 0; i < KANI_HEAP_SLOTS; ++i) {
        if (live_blocks[i] == ptr) return i;
    }
    __KANI_assert(ptr != 0, "Win32 live heap block model bound exceeded");
    __KANI_assert(0, "Win32 expected a live process heap block at its base address");
    return 0;
}

void *__kani_win32_HeapAlloc(void *heap, uint32_t flags, size_t size) {
    check_heap(heap, flags, HEAP_ZERO_MEMORY);
    if (__VERIFIER_nondet___CPROVER_bool()) return 0;
    void *ptr = flags & HEAP_ZERO_MEMORY ? calloc(1, size) : malloc(size);
    if (ptr) live_blocks[block_slot(0)] = ptr;
    return ptr;
}

size_t __kani_win32_HeapSize(void *heap, uint32_t flags, const void *ptr) {
    check_heap(heap, flags, 0);
    __KANI_assert(ptr != 0, "HeapSize requires a non-null block");
    block_slot((void *)ptr);
    return __CPROVER_OBJECT_SIZE(ptr);
}

int __kani_win32_HeapFree(void *heap, uint32_t flags, void *ptr) {
    check_heap(heap, flags, 0);
    __KANI_assert(ptr != 0, "HeapFree requires a non-null block");
    live_blocks[block_slot(ptr)] = 0;
    free(ptr);
    return 1;
}

void *__kani_win32_HeapReAlloc(void *heap, uint32_t flags, void *ptr, size_t size) {
    check_heap(heap, flags, HEAP_ZERO_MEMORY | HEAP_REALLOC_IN_PLACE_ONLY);
    __KANI_assert(ptr != 0, "HeapReAlloc requires a non-null block");
    unsigned slot = block_slot(ptr);
    size_t old_size = __CPROVER_OBJECT_SIZE(ptr);
    // CBMC allocation sizes are fixed. Do not prove an in-place resize by
    // modelling it as an unconditional failure.
    __KANI_assert(!(flags & HEAP_REALLOC_IN_PLACE_ONLY) || size == old_size,
                  "unsupported Win32 in-place size change");
    if (__VERIFIER_nondet___CPROVER_bool()) return 0;
    if (size == old_size && ((flags & HEAP_REALLOC_IN_PLACE_ONLY) ||
                             __VERIFIER_nondet___CPROVER_bool())) return ptr;

    uint8_t *next = malloc(size);
    if (!next) return 0;
    size_t common = old_size < size ? old_size : size;
    if (common) memcpy(next, ptr, common);
    if ((flags & HEAP_ZERO_MEMORY) && size > old_size)
        memset(next + old_size, 0, size - old_size);
    live_blocks[slot] = next;
    free(ptr);
    return next;
}
