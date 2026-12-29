// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::os::windows::io::{AsRawHandle, FromRawHandle, OwnedHandle, RawHandle};
use std::ptr::null_mut;

#[link(name = "kernel32")]
unsafe extern "system" {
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
    fn SetHandleInformation(handle: RawHandle, mask: u32, flags: u32) -> i32;
    fn GetLastError() -> u32;
}

fn duplicate(source: RawHandle, options: u32) -> Option<RawHandle> {
    let mut out = null_mut();
    unsafe {
        let process = GetCurrentProcess();
        if DuplicateHandle(process, source, process, &mut out, 0, 0, options) == 0 {
            return None;
        }
    }
    assert!(!out.is_null());
    Some(out)
}

#[kani::proof]
fn duplicate_and_drop() {
    unsafe {
        let process = GetCurrentProcess();
        let first = duplicate(process, 2);
        kani::cover!(first.is_none(), "duplicate refused");
        let Some(raw) = first else {
            assert_ne!(GetLastError(), 0);
            return;
        };
        let owner = OwnedHandle::from_raw_handle(raw);
        let other = owner.try_clone();
        kani::cover!(other.is_ok(), "independent duplicate");
        let mut flags = 0;
        assert_ne!(GetHandleInformation(raw, &mut flags), 0);
        drop(owner);
        assert_eq!(GetHandleInformation(raw, &mut flags), 0);
        assert_eq!(GetLastError(), 6);
        if let Ok(other) = other {
            assert_ne!(GetHandleInformation(other.as_raw_handle(), &mut flags), 0);
            drop(other);
        }
    }
}

#[kani::proof]
fn close_source_on_failure_too() {
    unsafe {
        let Some(raw) = duplicate(GetCurrentProcess(), 2) else { return };
        let copy = duplicate(raw, 3);
        kani::cover!(copy.is_none(), "close source on failure");
        let mut flags = 0;
        assert_eq!(GetHandleInformation(raw, &mut flags), 0);
        assert_eq!(GetLastError(), 6);
        if let Some(other) = copy {
            assert_ne!(CloseHandle(other), 0);
        }
    }
}

#[kani::proof]
fn protected_handle() {
    unsafe {
        let Some(raw) = duplicate(GetCurrentProcess(), 2) else { return };
        assert_ne!(SetHandleInformation(raw, 3, 3), 0);
        assert_eq!(CloseHandle(raw), 0);
        assert_ne!(SetHandleInformation(raw, 2, 0), 0);
        let mut flags = 0;
        assert_ne!(GetHandleInformation(raw, &mut flags), 0);
        assert_eq!(flags, 1);
        assert_ne!(CloseHandle(raw), 0);
    }
}
