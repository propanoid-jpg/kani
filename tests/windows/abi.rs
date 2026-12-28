// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#[cfg(not(all(target_os = "windows", target_arch = "x86_64", target_env = "msvc")))]
compile_error!("This smoke test requires native Windows x64 MSVC");

#[repr(C)]
struct Record {
    tag: std::ffi::c_long,
    flags: u32,
    address: *const u8,
}

#[kani::proof]
fn windows_llp64() {
    use std::mem::{align_of, offset_of, size_of};
    assert_eq!(size_of::<std::ffi::c_long>(), 4);
    assert_eq!(size_of::<usize>(), 8);
    assert_eq!(offset_of!(Record, flags), 4);
    assert_eq!(offset_of!(Record, address), 8);
    assert_eq!(size_of::<Record>(), 16);
    assert_eq!(align_of::<Record>(), 8);
}
