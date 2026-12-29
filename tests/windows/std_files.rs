// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT
// kani-flags: -Zunstable-options --cbmc-args --unwindset find_file.0:5,share_conflict.0:9,handle_slot.0:9,memcmp.0:10,absolute_path.7:10,__kani_win32_CreateFileW.3:5

// Keep the file-model loops separate from the recursion limit on Rust error
// cleanup. Unwinding checks remain enabled for both.
use std::fs::File;
use std::io::{Read, Write};
use std::os::windows::io::{FromRawHandle, RawHandle};
#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateFileW(
        p: *const u16,
        a: u32,
        s: u32,
        sec: RawHandle,
        d: u32,
        f: u32,
        t: RawHandle,
    ) -> RawHandle;
}
fn open(access: u32, mode: u32) -> File {
    unsafe {
        let h = CreateFileW(
            [97u16, 0].as_ptr(),
            access,
            7,
            std::ptr::null_mut(),
            mode,
            0,
            std::ptr::null_mut(),
        );
        assert_ne!(h, usize::MAX as RawHandle);
        File::from_raw_handle(h)
    }
}
#[kani::proof]
#[kani::unwind(1)]
fn rust_file_read_write() {
    let mut writer = open(0x40000000, 1);
    let value = kani::any::<u8>();
    assert!(matches!(writer.write(&[value]), Ok(1)));
    drop(writer);
    let mut reader = open(0x80000000, 3);
    let mut bytes = [0; 2];
    assert!(matches!(reader.read(&mut bytes), Ok(1)));
    assert_eq!(value, bytes[0]);
    assert!(matches!(reader.read(&mut bytes), Ok(0)));
}
