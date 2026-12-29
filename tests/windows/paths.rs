// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::ffi::OsString;
use std::os::windows::ffi::OsStringExt;
use std::os::windows::io::RawHandle;
use std::ptr::null_mut;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetFullPathNameW(
        path: *const u16,
        capacity: u32,
        buffer: *mut u16,
        part: *mut *mut u16,
    ) -> u32;
    fn CreateFileW(
        path: *const u16,
        access: u32,
        share: u32,
        security: RawHandle,
        mode: u32,
        flags: u32,
        template: RawHandle,
    ) -> RawHandle;
    fn DeleteFileW(path: *const u16) -> i32;
    fn CloseHandle(handle: RawHandle) -> i32;
    fn GetLastError() -> u32;
}

fn create(name: &[u16]) {
    unsafe {
        let handle = CreateFileW(name.as_ptr(), 0x4000_0000, 7, null_mut(), 1, 0, null_mut());
        assert_ne!(handle, usize::MAX as RawHandle);
        assert_ne!(CloseHandle(handle), 0);
    }
}

#[kani::proof]
fn drive_and_unc_prefixes() {
    unsafe {
        create(&[92, 92, 63, 92, 67, 58, 92, 88, 0]); // \\?\C:\X
        assert_ne!(DeleteFileW([99, 58, 47, 120, 0].as_ptr()), 0);
        create(&[92, 92, 63, 92, 85, 78, 67, 92, 115, 92, 100, 92, 97, 0]); // \\?\UNC\s\d\a
        assert_ne!(DeleteFileW([92, 92, 115, 92, 100, 92, 97, 0].as_ptr()), 0);
    }
}

#[kani::proof]
fn full_path_buffer() {
    let input = [0xd800u16, 0];
    let mut full = [0u16; 5];
    let mut part = null_mut();
    unsafe {
        assert_eq!(GetFullPathNameW(input.as_ptr(), 0, null_mut(), null_mut()), 5);
        assert_eq!(GetFullPathNameW(input.as_ptr(), 5, full.as_mut_ptr(), &mut part), 4);
        assert_eq!(full, [67, 58, 92, 0xd800, 0]);
        assert_eq!(part, full.as_mut_ptr().add(3));
        assert_eq!(DeleteFileW([0u16].as_ptr()), 0);
        assert_eq!(GetLastError(), 3);
    }
}

#[kani::proof]
#[kani::unwind(16)]
fn unpaired_surrogate_is_not_replaced() {
    create(&[67, 58, 92, 0xd800, 0]);
    let replacement = OsString::from_wide(&[67, 58, 92, 0xfffd]);
    let original = OsString::from_wide(&[67, 58, 92, 0xd800]);
    assert_eq!(std::fs::remove_file(replacement).unwrap_err().raw_os_error(), Some(2));
    assert!(std::fs::remove_file(original).is_ok());
}
