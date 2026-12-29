// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

//! Every harness must fail for the reason checked by test-windows-negative.ps1.
use std::os::windows::io::RawHandle;
use std::ptr::null_mut;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateFileW(
        path: *const u16,
        access: u32,
        share: u32,
        security: RawHandle,
        mode: u32,
        flags: u32,
        template: RawHandle,
    ) -> RawHandle;
    fn WriteFile(
        file: RawHandle,
        data: *const u8,
        bytes: u32,
        done: *mut u32,
        overlap: RawHandle,
    ) -> i32;
    fn DeleteFileW(path: *const u16) -> i32;
    fn AcquireSRWLockExclusive(lock: *mut usize);
    fn ReleaseSRWLockShared(lock: *mut usize);
    fn InitializeCriticalSection(cs: *mut [usize; 5]);
    fn EnterCriticalSection(cs: *mut [usize; 5]);
    fn DeleteCriticalSection(cs: *mut [usize; 5]);
    fn TlsAlloc() -> u32;
    fn TlsFree(key: u32) -> i32;
    fn TlsGetValue(key: u32) -> RawHandle;
    fn WaitForSingleObject(h: RawHandle, timeout: u32) -> u32;
    fn GetProcessHeap() -> RawHandle;
    fn HeapCreate(flags: u32, initial: usize, maximum: usize) -> *mut std::ffi::c_void;
    fn HeapDestroy(heap: *mut std::ffi::c_void) -> i32;
    fn HeapAlloc(heap: RawHandle, flags: u32, bytes: usize) -> RawHandle;
    fn HeapFree(heap: RawHandle, flags: u32, ptr: RawHandle) -> i32;
    fn HeapReAlloc(heap: RawHandle, flags: u32, ptr: RawHandle, bytes: usize) -> RawHandle;
    fn GetCurrentProcess() -> RawHandle;
    fn DuplicateHandle(
        from: RawHandle,
        source: RawHandle,
        to: RawHandle,
        out: *mut RawHandle,
        access: u32,
        inherit: i32,
        options: u32,
    ) -> i32;
    fn CloseHandle(handle: RawHandle) -> i32;
    fn GetHandleInformation(handle: RawHandle, flags: *mut u32) -> i32;
}

fn block() -> (RawHandle, RawHandle) {
    unsafe {
        let heap = GetProcessHeap();
        let p = HeapAlloc(heap, 8, 1);
        kani::assume(!p.is_null());
        (heap, p)
    }
}

#[kani::proof]
fn double_free() {
    let (heap, p) = block();
    unsafe {
        HeapFree(heap, 0, p);
        HeapFree(heap, 0, p);
    }
}

#[kani::proof]
fn wrong_heap() {
    let (_, p) = block();
    unsafe {
        let other = HeapCreate(0, 0, 0);
        kani::assume(!other.is_null());
        HeapFree(other, 0, p);
    }
}

#[kani::proof]
fn destroyed_heap() {
    unsafe {
        let heap = HeapCreate(0, 0, 0);
        kani::assume(!heap.is_null());
        HeapDestroy(heap);
        HeapAlloc(heap, 0, 1);
    }
}

#[kani::proof]
fn released_by_destroy() {
    unsafe {
        let heap = HeapCreate(0, 0, 0);
        kani::assume(!heap.is_null());
        let p = HeapAlloc(heap, 0, 1);
        kani::assume(!p.is_null());
        HeapDestroy(heap);
        *p.cast::<u8>() = 7;
    }
}

#[kani::proof]
fn out_of_bounds() {
    let (_, p) = block();
    unsafe { *p.cast::<u8>().add(1) = 3 };
}

#[kani::proof]
fn use_after_free() {
    let (heap, p) = block();
    unsafe {
        HeapFree(heap, 0, p);
        *p.cast::<u8>() = 1;
    }
}

#[kani::proof]
fn stale_after_resize() {
    let (heap, p) = block();
    unsafe {
        let next = HeapReAlloc(heap, 0, p, 2);
        kani::assume(!next.is_null() && next != p);
        *p.cast::<u8>() = 2;
    }
}

fn closed() -> RawHandle {
    unsafe {
        let me = GetCurrentProcess();
        let mut handle = null_mut();
        kani::assume(DuplicateHandle(me, me, me, &mut handle, 0, 0, 2) != 0);
        CloseHandle(handle);
        handle
    }
}

#[kani::proof]
fn double_close() {
    unsafe { CloseHandle(closed()) };
}

#[kani::proof]
fn close_borrowed_heap() {
    unsafe { CloseHandle(GetProcessHeap()) };
}

#[kani::proof]
fn stale_handle() {
    let mut flags = 0;
    let valid = unsafe { GetHandleInformation(closed(), &mut flags) };
    assert!(valid != 0, "stale handle was rejected");
}

const PATH: &[u16] = &[120, 0];

fn create_exclusive() -> RawHandle {
    let file = unsafe { CreateFileW(PATH.as_ptr(), 0x4000_0000, 0, null_mut(), 1, 0, null_mut()) };
    assert_ne!(file, usize::MAX as RawHandle);
    file
}

#[kani::proof]
fn stale_file_write() {
    unsafe {
        let file = create_exclusive();
        CloseHandle(file);
        let mut n = 0;
        let ok = WriteFile(file, [1u8].as_ptr(), 1, &mut n, null_mut());
        assert!(ok != 0, "write through closed file was rejected");
    }
}

#[kani::proof]
fn incompatible_delete() {
    let _file = create_exclusive();
    let ok = unsafe { DeleteFileW(PATH.as_ptr()) };
    assert!(ok != 0, "exclusive file blocked deletion");
}

#[kani::proof]
fn oversized_file() {
    let mut n = 0;
    unsafe { WriteFile(create_exclusive(), [0u8; 65].as_ptr(), 65, &mut n, null_mut()) };
}

#[kani::proof]
fn recursive_srw() {
    let mut lock = 0;
    unsafe {
        AcquireSRWLockExclusive(&mut lock);
        AcquireSRWLockExclusive(&mut lock);
    }
}

#[kani::proof]
fn wrong_release() {
    let mut lock = 0;
    unsafe {
        AcquireSRWLockExclusive(&mut lock);
        ReleaseSRWLockShared(&mut lock);
    }
}

#[kani::proof]
fn delete_busy_section() {
    let mut cs = [0; 5];
    unsafe {
        InitializeCriticalSection(&mut cs);
        EnterCriticalSection(&mut cs);
        DeleteCriticalSection(&mut cs);
    }
}

#[kani::proof]
fn stale_tls_key() {
    unsafe {
        let key = TlsAlloc();
        kani::assume(key != u32::MAX);
        TlsFree(key);
        TlsGetValue(key);
    }
}

#[kani::proof]
fn wait_on_self() {
    unsafe { WaitForSingleObject(GetCurrentProcess(), u32::MAX) };
}
