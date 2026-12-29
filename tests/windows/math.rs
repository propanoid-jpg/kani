// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#[kani::proof]
fn native_math_models() {
    let x = if kani::any() { 1.5_f32 } else { -1.5_f32 };
    let y = f64::from(x);
    assert_eq!(x.ceil() - x.floor(), 1.0);
    assert_eq!(y.ceil() - y.floor(), 1.0);
    assert_eq!(x.round().abs(), 2.0);
    assert_eq!(y.round().abs(), 2.0);
    assert_eq!(x.trunc().abs(), 1.0);
    assert_eq!(y.trunc().abs(), 1.0);
    assert_eq!((x * x).sqrt(), 1.5);
    assert_eq!((y * y).sqrt(), 1.5);
}
