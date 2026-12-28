// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

//! Run a fixture script with the arguments intended for the replaced tool.
use std::env;
use std::process::{Command, exit};

fn main() {
    let status = Command::new(env::var_os("KANI_FIXTURE_INTERPRETER").unwrap())
        .arg(env::var_os("KANI_FIXTURE_SCRIPT").unwrap())
        // MSYS parses unquoted backslashes as escapes in native arguments.
        .args(env::args().skip(1).map(|arg| match arg.strip_prefix(r"\\?\") {
            Some(path) => path.replace('\\', "/"),
            None => arg,
        }))
        .status()
        .unwrap();
    exit(status.code().unwrap_or(1));
}
