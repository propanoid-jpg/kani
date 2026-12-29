// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::ffi::c_void;
use std::ptr::null_mut;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn TlsAlloc() -> u32;
    fn TlsSetValue(key: u32, value: *mut c_void) -> i32;
    fn TlsGetValue(key: u32) -> *mut c_void;
    fn TlsFree(key: u32) -> i32;
    fn SetLastError(code: u32);
    fn GetLastError() -> u32;
}

#[kani::proof]
fn tls_slots() {
    unsafe {
        let first = TlsAlloc();
        kani::cover!(first == u32::MAX, "TLS allocation refused");
        if first == u32::MAX {
            assert_ne!(GetLastError(), 0);
            return;
        }
        SetLastError(42);
        assert!(TlsGetValue(first).is_null());
        assert_eq!(GetLastError(), 0);
        let mut byte = kani::any::<u8>();
        assert_ne!(TlsSetValue(first, (&raw mut byte).cast()), 0);
        let second = TlsAlloc();
        kani::cover!(second != u32::MAX, "two TLS keys allocated");
        if second != u32::MAX {
            assert_ne!(first, second);
            assert!(TlsGetValue(second).is_null());
            assert_ne!(TlsFree(second), 0);
        }
        assert_eq!(*TlsGetValue(first).cast::<u8>(), byte);
        assert_ne!(TlsSetValue(first, null_mut()), 0);
        assert!(TlsGetValue(first).is_null());
        assert_ne!(TlsFree(first), 0);
    }
}
