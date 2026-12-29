// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Heap pointers are real CBMC allocations, so the normal
// bounds and lifetime checks still apply to loads and stores from Rust.
#define HEAP_ZERO_MEMORY 8u
#define HEAP_REALLOC_IN_PLACE_ONLY 16u
#define KANI_HEAP_SLOTS 8

#define KANI_PRIVATE_HEAPS 4

static unsigned heaps_created;
static __CPROVER_bool heap_live[KANI_PRIVATE_HEAPS];
static void *block_owner[KANI_HEAP_SLOTS];
static void *live_blocks[KANI_HEAP_SLOTS];

void *__kani_win32_GetProcessHeap(void) {
    return (void *)(uintptr_t)0x10000;
}

static void *private_heap(unsigned slot) {
    return (void *)(uintptr_t)(0x20000 + slot * 16u);
}

void *__kani_win32_HeapCreate(uint32_t flags, size_t initial, size_t maximum) {
    __KANI_assert(flags == 0 && maximum == 0, "only serialized growable heaps are modeled");
    if (__VERIFIER_nondet___CPROVER_bool()) {
        __kani_win32_SetLastError(8); // ERROR_NOT_ENOUGH_MEMORY
        return 0;
    }
    __KANI_assert(heaps_created < KANI_PRIVATE_HEAPS, "Win32 private heap model bound exceeded");
    unsigned i = heaps_created++;
    heap_live[i] = 1;
    kani_error_known = 0;
    return private_heap(i);
}

static unsigned private_slot(void *heap) {
    for (unsigned i = 0; i < KANI_PRIVATE_HEAPS; ++i) {
        if (heap == private_heap(i) && heap_live[i]) return i;
    }
    __KANI_assert(0, "Win32 expected a live private heap");
    return 0;
}

int __kani_win32_HeapDestroy(void *heap) {
    unsigned slot = private_slot(heap);
    for (unsigned i = 0; i < KANI_HEAP_SLOTS; ++i) {
        if (live_blocks[i] && block_owner[i] == heap) {
            free(live_blocks[i]);
            live_blocks[i] = 0;
        }
    }
    heap_live[slot] = 0;
    kani_error_known = 0;
    return 1;
}

static void check_heap(void *heap, uint32_t flags, uint32_t supported) {
    if (heap != __kani_win32_GetProcessHeap()) private_slot(heap);
    __KANI_assert((flags & ~supported) == 0, "unsupported Win32 heap flags");
}

// Looking up NULL reserves a free slot. Never turn a model bound into an
// allocation failure, which could make the success branch unreachable.
static unsigned block_slot(void *heap, const void *ptr) {
    for (unsigned i = 0; i < KANI_HEAP_SLOTS; ++i) {
        if (live_blocks[i] == ptr) {
            __KANI_assert(!ptr || block_owner[i] == heap, "Win32 heap block belongs to another heap");
            return i;
        }
    }
    __KANI_assert(ptr != 0, "Win32 live heap block model bound exceeded");
    __KANI_assert(0, "Win32 expected a live heap block at its base address");
    return 0;
}

void *__kani_win32_HeapAlloc(void *heap, uint32_t flags, size_t size) {
    check_heap(heap, flags, HEAP_ZERO_MEMORY);
    if (__VERIFIER_nondet___CPROVER_bool()) return 0;
    void *ptr = flags & HEAP_ZERO_MEMORY ? calloc(1, size) : malloc(size);
    if (ptr) {
        unsigned i = block_slot(heap, 0);
        block_owner[i] = heap;
        live_blocks[i] = ptr;
    }
    return ptr;
}

size_t __kani_win32_HeapSize(void *heap, uint32_t flags, const void *ptr) {
    check_heap(heap, flags, 0);
    __KANI_assert(ptr != 0, "HeapSize requires a non-null block");
    block_slot(heap, ptr);
    return __CPROVER_OBJECT_SIZE(ptr);
}

int __kani_win32_HeapFree(void *heap, uint32_t flags, void *ptr) {
    check_heap(heap, flags, 0);
    __KANI_assert(ptr != 0, "HeapFree requires a non-null block");
    live_blocks[block_slot(heap, ptr)] = 0;
    free(ptr);
    return 1;
}

void *__kani_win32_HeapReAlloc(void *heap, uint32_t flags, void *ptr, size_t size) {
    check_heap(heap, flags, HEAP_ZERO_MEMORY | HEAP_REALLOC_IN_PLACE_ONLY);
    __KANI_assert(ptr != 0, "HeapReAlloc requires a non-null block");
    unsigned slot = block_slot(heap, ptr);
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
