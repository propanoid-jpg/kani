// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT
//
//! Check support for `sysconf`.

#![cfg_attr(not(windows), feature(rustc_private))]
#[cfg(not(windows))]
extern crate libc;

#[cfg(not(windows))]
#[kani::proof]
fn main() {
    let page_size = unsafe { libc::sysconf(libc::_SC_PAGESIZE) } as usize;
}

#[cfg(windows)]
#[kani::proof]
fn native_page_size() {
    #[repr(C)]
    struct SystemInfo {
        architecture: u16,
        reserved: u16,
        page_size: u32,
        rest: [usize; 5],
    }
    unsafe extern "system" {
        fn GetSystemInfo(out: *mut SystemInfo);
    }
    let mut info = std::mem::MaybeUninit::uninit();
    unsafe { GetSystemInfo(info.as_mut_ptr()) };
    let info = unsafe { info.assume_init() };
    assert_eq!(info.architecture, 9);
    assert_eq!(info.page_size, 4096);
}
