// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

//! Cargo on Windows needs a native executable as its compiler wrapper.
use std::env;
use std::ffi::OsStr;
use std::path::Path;
use std::process::{Command, exit};

fn main() {
    let mut args = env::args_os().skip(1);
    let compiler = args.next().unwrap();
    if Path::new(&compiler).file_stem() == Some(OsStr::new("kani-compiler")) {
        let marker = env::current_exe().unwrap().with_file_name("wrapper-was-called");
        std::fs::write(marker, b"kani-compiler").unwrap();
    }
    let status = Command::new(compiler).args(args).status().unwrap();
    exit(status.code().unwrap_or(1));
}
