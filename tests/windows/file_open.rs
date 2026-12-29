// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::fs::File;

#[kani::proof]
#[kani::unwind(5)]
fn rust_open_missing() {
    match File::open(r"C:\m") {
        Ok(_) => panic!("unexpected file"),
        Err(error) => assert_eq!(error.raw_os_error(), Some(2)),
    }
}

#[kani::proof]
#[kani::unwind(5)]
fn rust_create() {
    match File::create(r"C:\m") {
        Ok(file) => drop(file),
        Err(_) => panic!("create failed"),
    }
}
