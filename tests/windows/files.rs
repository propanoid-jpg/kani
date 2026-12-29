// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::ffi::c_void;
use std::ptr::null_mut;
type Handle = *mut c_void;
const INVALID: Handle = usize::MAX as Handle;
const READ: u32 = 0x8000_0000;
const WRITE: u32 = 0x4000_0000;
const NAME: &[u16] = &[67, 58, 92, 97, 0]; // C:\a

#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateFileW(
        path: *const u16,
        access: u32,
        share: u32,
        security: Handle,
        mode: u32,
        flags: u32,
        template: Handle,
    ) -> Handle;
    fn ReadFile(file: Handle, buf: *mut u8, count: u32, done: *mut u32, overlap: Handle) -> i32;
    fn WriteFile(file: Handle, buf: *const u8, count: u32, done: *mut u32, overlap: Handle) -> i32;
    fn SetFileInformationByHandle(file: Handle, kind: i32, info: *const i64, size: u32) -> i32;
    fn DeleteFileW(path: *const u16) -> i32;
    fn DuplicateHandle(
        from: Handle,
        file: Handle,
        to: Handle,
        out: *mut Handle,
        access: u32,
        inherit: i32,
        flags: u32,
    ) -> i32;
    fn GetCurrentProcess() -> Handle;
    fn GetLastError() -> u32;
    fn CloseHandle(file: Handle) -> i32;
}

fn open(path: &[u16], access: u32, share: u32, mode: u32) -> Handle {
    unsafe { CreateFileW(path.as_ptr(), access, share, null_mut(), mode, 0, null_mut()) }
}

#[kani::proof]
fn share_and_delete() {
    unsafe {
        let held = open(NAME, READ | WRITE, 1, 1);
        assert_ne!(held, INVALID);
        assert_eq!(open(NAME, WRITE, 7, 3), INVALID);
        assert_eq!(GetLastError(), 32);
        assert_eq!(DeleteFileW(NAME.as_ptr()), 0);
        assert_eq!(GetLastError(), 32);
        assert_ne!(CloseHandle(held), 0);
        let file = open(NAME, READ, 7, 3);
        assert_ne!(file, INVALID);
        assert_ne!(DeleteFileW(NAME.as_ptr()), 0);
        assert_eq!(open(NAME, READ, 7, 3), INVALID);
        assert_eq!(GetLastError(), 5);
        assert_ne!(CloseHandle(file), 0);
        assert_eq!(open(NAME, READ, 7, 3), INVALID);
        assert_eq!(GetLastError(), 2);
    }
}

#[kani::proof]
fn duplicated_cursor() {
    unsafe {
        let writer = open(NAME, WRITE, 7, 2);
        let mut n = 0;
        let data = [kani::any::<u8>(), kani::any::<u8>()];
        assert_ne!(WriteFile(writer, data.as_ptr(), 2, &mut n, null_mut()), 0);
        assert_eq!(n, 2);
        assert_ne!(CloseHandle(writer), 0);
        let first = open(NAME, READ, 7, 3);
        let me = GetCurrentProcess();
        let mut second = null_mut();
        let ok = DuplicateHandle(me, first, me, &mut second, 0, 0, 2);
        kani::cover!(ok != 0, "file handle cloned");
        if ok == 0 {
            return;
        }
        let mut byte = 0;
        assert_ne!(ReadFile(first, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(byte, data[0]);
        assert_ne!(DeleteFileW(NAME.as_ptr()), 0);
        assert_ne!(CloseHandle(first), 0);
        assert_ne!(ReadFile(second, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(byte, data[1]);
        assert_ne!(ReadFile(second, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(n, 0);
        assert_eq!(WriteFile(second, data.as_ptr(), 1, &mut n, null_mut()), 0);
        assert_eq!(GetLastError(), 5);
        assert_ne!(CloseHandle(second), 0);
        assert_eq!(ReadFile(second, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(GetLastError(), 6);
    }
}

#[kani::proof]
fn open_always_and_truncate() {
    unsafe {
        let writer = open(NAME, WRITE, 7, 4);
        assert_ne!(writer, INVALID);
        assert_eq!(GetLastError(), 0);
        let mut n = 0;
        assert_ne!(WriteFile(writer, [42].as_ptr(), 1, &mut n, null_mut()), 0);
        assert_eq!(open(NAME, WRITE, 7, 1), INVALID);
        assert_eq!(GetLastError(), 80);
        let again = open(NAME, WRITE | READ, 7, 4);
        assert_eq!(GetLastError(), 183);
        let mut byte = 0;
        assert_ne!(ReadFile(again, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(byte, 42);
        assert_ne!(SetFileInformationByHandle(again, 5, &0, 8), 0);
        let reader = open(NAME, READ, 7, 3);
        assert_ne!(ReadFile(reader, &mut byte, 1, &mut n, null_mut()), 0);
        assert_eq!(n, 0);
        assert_ne!(CloseHandle(reader), 0);
        assert_ne!(CloseHandle(again), 0);
        assert_ne!(CloseHandle(writer), 0);
    }
}
