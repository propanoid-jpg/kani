// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::alloc::{GlobalAlloc, Layout, System};
use std::ffi::c_void;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetProcessHeap() -> *mut c_void;
    fn HeapCreate(flags: u32, initial: usize, maximum: usize) -> *mut std::ffi::c_void;
    fn HeapDestroy(heap: *mut std::ffi::c_void) -> i32;
    fn HeapAlloc(heap: *mut c_void, flags: u32, size: usize) -> *mut c_void;
    fn HeapReAlloc(heap: *mut c_void, flags: u32, ptr: *mut c_void, size: usize) -> *mut c_void;
    fn HeapFree(heap: *mut c_void, flags: u32, ptr: *mut c_void) -> i32;
    fn HeapSize(heap: *mut c_void, flags: u32, ptr: *const c_void) -> usize;
    fn SetLastError(code: u32);
    fn GetLastError() -> u32;
}

#[kani::proof]
fn resize_process_block() {
    unsafe {
        let heap = GetProcessHeap();
        let value: u8 = kani::any();
        SetLastError(42);
        let ptr = HeapAlloc(heap, 8, 2);
        kani::cover!(ptr.is_null(), "allocation refused");
        if ptr.is_null() {
            assert_eq!(GetLastError(), 42);
            return;
        }
        assert_eq!(HeapSize(heap, 0, ptr), 2);
        assert_eq!(*ptr.cast::<u8>(), 0);
        *ptr.cast::<u8>() = value;
        SetLastError(17);
        let next = HeapReAlloc(heap, 8, ptr, 4);
        kani::cover!(next.is_null(), "resize refused");
        kani::cover!(!next.is_null(), "resize succeeded");
        if next.is_null() {
            assert_eq!(GetLastError(), 17);
            assert_eq!(HeapSize(heap, 0, ptr), 2);
            assert_eq!(*ptr.cast::<u8>(), value);
            assert_ne!(HeapFree(heap, 0, ptr), 0);
        } else {
            assert_eq!(HeapSize(heap, 0, next), 4);
            assert_eq!(*next.cast::<u8>(), value);
            assert_eq!(*next.cast::<u8>().add(3), 0);
            assert_ne!(HeapFree(heap, 0, next), 0);
        }
    }
}

#[kani::proof]
fn private_heap_lifetime() {
    unsafe {
        let heap = HeapCreate(0, 0, 0);
        if heap.is_null() {
            assert_ne!(GetLastError(), 0);
            return;
        }
        assert_ne!(heap, GetProcessHeap());
        let private = HeapAlloc(heap, 8, 2);
        let process = HeapAlloc(GetProcessHeap(), 8, 2);
        kani::cover!(!private.is_null() && !process.is_null(), "both heaps allocated");
        assert_ne!(HeapDestroy(heap), 0);
        if !process.is_null() {
            assert_eq!(*process.cast::<u8>(), 0);
            assert_ne!(HeapFree(GetProcessHeap(), 0, process), 0);
        }
    }
}

#[kani::proof]
fn rust_system_allocator() {
    unsafe {
        let layout = Layout::new::<u32>();
        let ptr = System.alloc_zeroed(layout);
        kani::assume(!ptr.is_null());
        assert_eq!(*ptr.cast::<u32>(), 0);
        *ptr = 9;
        let next = System.realloc(ptr, layout, 2);
        if next.is_null() {
            assert_eq!(*ptr, 9);
            System.dealloc(ptr, layout);
        } else {
            assert_eq!(*next, 9);
            System.dealloc(next, Layout::from_size_align(2, layout.align()).unwrap());
        }
    }
}
