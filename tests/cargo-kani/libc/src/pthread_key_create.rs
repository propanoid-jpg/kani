// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT
//
//! Check that Kani doesn't crash if it invokes calls to pthread_key_create.
//!
//! The declaration of `pthread_key_create` in the libc crate differs in type from the C one.
//! The rust libc crate uses `Option<unsafe extern "C" fn(*mut u8)>` to represent the optional
//! destructor, while the C one takes a function pointer.
//!
//! See <https://github.com/model-checking/kani/issues/1781> for more details.
//!
//! Until we add full support to C-FFI, functions that are not explicitly declared in the Kani
//! compiler setup will be codegen as unsupported.
//!
//! This test ensures that a harness only fails during verification if the call is reachable.
#[cfg(not(windows))]
use libc::pthread_key_create;

// MSVC libc does not expose pthreads. Preserve the optional callback ABI
// and the unsupported-call diagnostic without linking a POSIX runtime.
#[cfg(windows)]
unsafe extern "C" {
    fn pthread_key_create(key: *mut u32, destructor: Option<unsafe extern "C" fn(*mut u8)>) -> i32;
}

#[kani::proof]
pub fn check_create() {
    let mut key = 0;
    let _res = unsafe { pthread_key_create(&mut key, None) };
}
