// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::os::windows::io::RawHandle;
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
    fn CreateEventW(attrs: RawHandle, manual: i32, initial: i32, name: *const u16) -> RawHandle;
    fn SetEvent(h: RawHandle) -> i32;
    fn ResetEvent(h: RawHandle) -> i32;
    fn WaitForSingleObject(h: RawHandle, timeout: u32) -> u32;
    fn CloseHandle(h: RawHandle) -> i32;
    fn WaitOnAddress(value: *const u32, other: *const u32, size: usize, timeout: u32) -> i32;
    fn WakeByAddressSingle(value: *mut u32);
    fn WakeByAddressAll(value: *mut u32);
    fn GetLastError() -> u32;
}

#[kani::proof]
fn event_transitions() {
    unsafe {
        let manual: bool = kani::any();
        let h = CreateEventW(null_mut(), manual as i32, 0, null_mut());
        if h.is_null() {
            return;
        }
        let me = GetCurrentProcess();
        let mut copy = null_mut();
        if DuplicateHandle(me, h, me, &mut copy, 0, 0, 2) == 0 {
            CloseHandle(h);
            return;
        }
        kani::cover!(manual, "manual reset event");
        kani::cover!(!manual, "auto reset event");
        assert_eq!(WaitForSingleObject(h, 0), 258);
        assert_ne!(SetEvent(copy), 0);
        assert_eq!(WaitForSingleObject(h, u32::MAX), 0);
        assert_ne!(CloseHandle(h), 0);
        assert_eq!(WaitForSingleObject(copy, 0), if manual { 0 } else { 258 });
        assert_ne!(ResetEvent(copy), 0);
        assert_eq!(WaitForSingleObject(copy, 10), 258);
        assert_ne!(CloseHandle(copy), 0);
        assert_eq!(WaitForSingleObject(copy, 0), u32::MAX);
        assert_eq!(GetLastError(), 6);
    }
}

#[kani::proof]
fn address_wait() {
    let mut value = 1;
    unsafe {
        assert_ne!(WaitOnAddress(&value, &2, 4, u32::MAX), 0);
        if WaitOnAddress(&value, &1, 4, 1) == 0 {
            assert_eq!(GetLastError(), 1460);
        }
        WakeByAddressSingle(&mut value);
        WakeByAddressAll(&mut value);
        assert_eq!(value, 1);
    }
}
