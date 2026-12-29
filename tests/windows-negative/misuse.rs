// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

//! Every harness must fail for the reason checked by test-windows-negative.ps1.
use std::os::windows::io::RawHandle;
use std::ptr::null_mut;

#[link(name = "kernel32")]
unsafe extern "system" {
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
