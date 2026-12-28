// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#[kani::proof]
#[kani::unwind(5)]
fn heap_round_trip() {
    let value: u32 = kani::any();
    let mut data = Vec::with_capacity(1);
    data.push(value);
    data.push(value.wrapping_add(1));
    assert_eq!(data.pop(), Some(value.wrapping_add(1)));
    assert_eq!(data.pop(), Some(value));
}

#[kani::proof]
#[kani::should_panic]
fn finds_counterexample() {
    let value: u8 = kani::any();
    assert!(value != 42);
}
