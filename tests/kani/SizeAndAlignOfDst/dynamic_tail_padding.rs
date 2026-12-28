// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

trait Read {
    fn value(&self) -> u64;
}

impl Read for u64 {
    fn value(&self) -> u64 {
        *self
    }
}

#[repr(C)]
struct Packet<T: ?Sized> {
    prefix: u8,
    tail: T,
}

#[kani::proof]
fn dynamic_tail_padding() {
    let value: u64 = kani::any();
    let packet = Packet { prefix: 1, tail: Packet { prefix: 2, tail: value } };
    let erased: &Packet<Packet<dyn Read>> = &packet;
    assert_eq!(std::mem::size_of_val(erased), std::mem::size_of_val(&packet));
    assert_eq!(std::mem::align_of_val(erased), std::mem::align_of_val(&packet));
    assert_eq!(erased.tail.prefix, 2);
    assert_eq!(erased.tail.tail.value(), value);
}
