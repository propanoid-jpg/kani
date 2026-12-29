// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetLastError() -> u32;
    fn SetLastError(code: u32);
}

#[kani::proof]
fn last_error_round_trip() {
    let code: u32 = kani::any();
    unsafe {
        SetLastError(code);
        assert_eq!(GetLastError(), code);
        assert_eq!(std::io::Error::last_os_error().raw_os_error(), Some(code as i32));
        SetLastError(0);
        assert_eq!(GetLastError(), 0);
    }
}
