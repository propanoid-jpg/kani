// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Synchronous regular files only. Both API layers use the same description.
static open_file *lookup_file(void *handle) {
    unsigned i = handle_slot(handle);
    if (i == KANI_HANDLE_LIMIT || !handle_live[i] || !handle_file[i]) return 0;
    return &descriptions[handle_file[i] - 1];
}

static uint32_t transfer(void *handle, void *buffer, uint32_t count, uint32_t *done,
                         const int64_t *offset, int writing) {
    *done = 0;
    open_file *open = lookup_file(handle);
    if (!open) return ERROR_INVALID_HANDLE;
    if (!(open->access & (writing ? SHARE_WRITE : SHARE_READ))) return ERROR_ACCESS_DENIED;
    file_entry *file = &files[open->entry];
    uint64_t pos = open->offset;
    if (offset) {
        __KANI_assert(*offset >= 0, "unsupported Win32 special file offset");
        pos = *offset;
    }
    if (!count) return 0;
    if (writing) {
        if (open->append) pos = file->length;
        __KANI_assert(pos <= file->length, "unsupported Win32 sparse write");
        __KANI_assert(count <= KANI_FILE_BYTES - pos, "Win32 file byte model bound exceeded");
        memcpy(file->bytes + pos, buffer, count);
        if (pos + count > file->length) file->length = (unsigned)(pos + count);
    } else {
        if (pos >= file->length) return 0;
        if (count > file->length - pos) count = (uint32_t)(file->length - pos);
        memcpy(buffer, file->bytes + pos, count);
    }
    open->offset = (unsigned)(pos + count);
    *done = count;
    return 0;
}

int __kani_win32_ReadFile(void *handle, void *data, uint32_t size, uint32_t *done, void *overlap) {
    __KANI_assert(!overlap, "unsupported Win32 overlapped read");
    uint32_t error = transfer(handle, data, size, done, 0, 0);
    return error ? fail_handle(error) : succeed_handle();
}

int __kani_win32_WriteFile(void *handle, const void *data, uint32_t size, uint32_t *done,
                            void *overlap) {
    __KANI_assert(!overlap, "unsupported Win32 overlapped write");
    uint32_t error = transfer(handle, (void *)data, size, done, 0, 1);
    return error ? fail_handle(error) : succeed_handle();
}

// Rust uses FileAllocationInfo or FileEndOfFileInfo to truncate an existing
// file after OPEN_ALWAYS. A larger allocation is not a change of EOF.
int __kani_win32_SetFileInformationByHandle(void *handle, int kind, void *info, uint32_t size) {
    open_file *open = lookup_file(handle);
    if (!open) return fail_handle(ERROR_INVALID_HANDLE);
    if (!(open->access & SHARE_WRITE)) return fail_handle(ERROR_ACCESS_DENIED);
    __KANI_assert((kind == 5 || kind == 6) && size == sizeof(int64_t),
                  "unsupported Win32 file information class");
    int64_t end = *(const int64_t *)info;
    file_entry *file = &files[open->entry];
    __KANI_assert(end >= 0 && (uint64_t)end <= file->length, "unsupported Win32 file extension");
    file->length = (unsigned)end;
    return succeed_handle();
}

// The pinned Rust standard library uses synchronous NT I/O even for
// std::io::{Read, Write}. NTSTATUS does not use the Win32 last-error slot.
#define STATUS_INVALID_HANDLE ((int32_t)0xc0000008u)
#define STATUS_ACCESS_DENIED ((int32_t)0xc0000022u)
#define STATUS_END_OF_FILE ((int32_t)0xc0000011u)

static int32_t nt_transfer(void *handle, void *event, void *apc, const void *context,
                           void *status_block, void *data, uint32_t size,
                           const int64_t *offset, const uint32_t *key, int writing) {
    __KANI_assert(!event && !apc && !context && !key, "unsupported asynchronous NT file I/O");
    uint32_t done;
    uint32_t error = transfer(handle, data, size, &done, offset, writing);
    int32_t status = 0;
    if (error == ERROR_INVALID_HANDLE) status = STATUS_INVALID_HANDLE;
    else if (error == ERROR_ACCESS_DENIED) status = STATUS_ACCESS_DENIED;
    else if (!writing && size && !done) status = STATUS_END_OF_FILE;
    // IO_STATUS_BLOCK on x64 is a pointer-sized union followed by ULONG_PTR.
    uintptr_t result[2] = {(uint32_t)status, done};
    memcpy(status_block, result, sizeof(result));
    return status;
}

int32_t __kani_win32_NtReadFile(void *handle, void *event, void *apc, const void *context,
                                void *status, void *data, uint32_t size,
                                const int64_t *offset, const uint32_t *key) {
    return nt_transfer(handle, event, apc, context, status, data, size, offset, key, 0);
}

int32_t __kani_win32_NtWriteFile(void *handle, void *event, void *apc, const void *context,
                                 void *status, const void *data, uint32_t size,
                                 const int64_t *offset, const uint32_t *key) {
    return nt_transfer(handle, event, apc, context, status, (void *)data, size, offset, key, 1);
}

uint32_t __kani_win32_RtlNtStatusToDosError(int32_t status) {
    if (!status) return 0;
    if (status == STATUS_INVALID_HANDLE) return ERROR_INVALID_HANDLE;
    if (status == STATUS_ACCESS_DENIED) return ERROR_ACCESS_DENIED;
    if (status == STATUS_END_OF_FILE) return 38;
    __KANI_assert(0, "unsupported NT status conversion");
    return 0;
}
