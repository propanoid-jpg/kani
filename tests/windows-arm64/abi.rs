// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

//! Compile-only probe. This does not run Kani on ARM64.
#![no_std]
#![crate_type = "lib"]

#[cfg(not(all(target_arch = "aarch64", target_os = "windows", target_env = "msvc")))]
compile_error!("requires aarch64-pc-windows-msvc");

use core::ffi::{c_long, c_void};
use core::mem::{align_of, offset_of, size_of};

#[repr(C)]
pub struct IoStatusBlock {
    pub status_or_pointer: *mut c_void,
    pub information: usize,
}

#[repr(C)]
pub struct SecurityAttributes {
    pub length: u32,
    pub descriptor: *mut c_void,
    pub inherit: i32,
}

const _: () = {
    assert!(size_of::<c_long>() == 4);
    assert!(size_of::<usize>() == 8);
    assert!(size_of::<IoStatusBlock>() == 16);
    assert!(align_of::<IoStatusBlock>() == 8);
    assert!(offset_of!(IoStatusBlock, information) == 8);
    assert!(size_of::<SecurityAttributes>() == 24);
    assert!(offset_of!(SecurityAttributes, descriptor) == 8);
    assert!(offset_of!(SecurityAttributes, inherit) == 16);
};

#[unsafe(no_mangle)]
pub extern "system" fn kani_probe_length(info: &IoStatusBlock) -> usize {
    info.information
}
