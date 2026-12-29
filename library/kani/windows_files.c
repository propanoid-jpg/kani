// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Initially empty, per-proof regular files. Named entries persist across
// CloseHandle. A duplicate refers to the same open description and offset.
#define KANI_FILES 4
#define KANI_FILE_BYTES 64
#define ERROR_SHARING_VIOLATION 32u
#define ERROR_FILE_EXISTS 80u
#define ERROR_ALREADY_EXISTS 183u
#define SHARE_READ 1u
#define SHARE_WRITE 2u
#define SHARE_DELETE 4u
#define INVALID_FILE ((void *)(intptr_t)-1)

typedef struct {
    uint16_t name[KANI_PATH_UNITS + 1];
    unsigned units, length, opens;
    int pending;
    uint8_t bytes[KANI_FILE_BYTES];
} file_entry;

typedef struct {
    unsigned entry, refs, offset, access, share;
    int append;
} open_file;

static file_entry files[KANI_FILES];
static open_file descriptions[KANI_HANDLE_LIMIT];

static void retain_open(unsigned id) {
    ++descriptions[id - 1].refs;
}

static void release_open(unsigned id) {
    open_file *open = &descriptions[id - 1];
    if (--open->refs) return;
    file_entry *file = &files[open->entry];
    if (!--file->opens && file->pending) file->units = 0;
}

static unsigned find_file(const uint16_t *key, unsigned units) {
    for (unsigned i = 0; i < KANI_FILES; ++i) {
        if (files[i].units == units &&
            !memcmp(files[i].name, key, units * sizeof(uint16_t))) return i;
    }
    return KANI_FILES;
}

static int share_conflict(unsigned entry, unsigned access, unsigned share) {
    for (unsigned i = 0; i < KANI_HANDLE_LIMIT; ++i) {
        open_file *other = &descriptions[i];
        if (other->refs && other->entry == entry &&
            ((access & ~other->share) || (other->access & ~share))) return 1;
    }
    return 0;
}

int __kani_win32_DeleteFileW(const uint16_t *path) {
    uint16_t key[KANI_PATH_UNITS + 1];
    unsigned units = absolute_path(path, key, 1);
    if (!units) return fail_handle(ERROR_PATH_NOT_FOUND);
    unsigned entry = find_file(key, units);
    if (entry == KANI_FILES) return fail_handle(ERROR_FILE_NOT_FOUND);
    file_entry *file = &files[entry];
    if (file->pending) return fail_handle(ERROR_ACCESS_DENIED);
    if (share_conflict(entry, SHARE_DELETE, 7)) return fail_handle(ERROR_SHARING_VIOLATION);
    if (file->opens) file->pending = 1;
    else file->units = 0;
    return succeed_handle();
}

static void *fail_open(uint32_t error) {
    fail_handle(error);
    return INVALID_FILE;
}

void *__kani_win32_CreateFileW(const uint16_t *path, uint32_t desired, uint32_t share,
                                const void *security, uint32_t disposition,
                                uint32_t flags, void *template_file) {
    uint16_t key[KANI_PATH_UNITS + 1];
    unsigned units = absolute_path(path, key, 1);
    if (!units) return fail_open(ERROR_PATH_NOT_FOUND);
    unsigned entry = find_file(key, units);
    int exists = entry != KANI_FILES;
    if (exists && files[entry].pending) return fail_open(ERROR_ACCESS_DENIED);
    __KANI_assert(!security && !template_file && !(flags & ~0x00200080u),
                  "unsupported Win32 file attributes or asynchronous I/O");
    __KANI_assert(disposition >= 1 && disposition <= 5 && !(share & ~7u),
                  "unsupported Win32 creation or sharing mode");
    // GENERIC_READ, GENERIC_WRITE and Rust's FILE_GENERIC_WRITE without
    // FILE_WRITE_DATA for append mode.
    int append = (desired & 0x7fffffffu) == 0x120114u;
    __KANI_assert(append || !(desired & ~0xc0000000u), "unsupported Win32 file access");
    unsigned access = (desired & 0x80000000u ? SHARE_READ : 0) |
                      ((desired & 0x40000000u) || append ? SHARE_WRITE : 0);
    if (disposition == 1 && exists) return fail_open(ERROR_FILE_EXISTS);
    if (!exists && (disposition == 3 || disposition == 5))
        return fail_open(ERROR_FILE_NOT_FOUND);
    if ((disposition == 2 || disposition == 5) && !(access & SHARE_WRITE))
        return fail_open(ERROR_ACCESS_DENIED);
    if (exists && share_conflict(entry, access, share)) return fail_open(ERROR_SHARING_VIOLATION);
    if (!exists) {
        for (entry = 0; entry < KANI_FILES; ++entry)
            if (!files[entry].units) break;
        __KANI_assert(entry < KANI_FILES, "Win32 file model bound exceeded");
        memcpy(files[entry].name, key, units * sizeof(uint16_t));
        files[entry].units = units;
        files[entry].pending = 0;
    }
    file_entry *file = &files[entry];
    if (!exists || disposition == 2 || disposition == 5) file->length = 0;
    ++file->opens;
    __KANI_assert(handle_count < KANI_HANDLE_LIMIT, "Win32 handle model bound exceeded");
    unsigned index = handle_count;
    descriptions[index] = (open_file){entry, 0, 0, access, share, append};
    if (disposition == 2 || disposition == 4)
        __kani_win32_SetLastError(exists ? ERROR_ALREADY_EXISTS : 0);
    else
        kani_error_known = 0;
    return issue_handle(index + 1, 0);
}
