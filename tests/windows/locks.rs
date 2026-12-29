// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

use std::sync::RwLock;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn InitializeCriticalSection(cs: *mut [usize; 5]);
    fn EnterCriticalSection(cs: *mut [usize; 5]);
    fn TryEnterCriticalSection(cs: *mut [usize; 5]) -> i32;
    fn LeaveCriticalSection(cs: *mut [usize; 5]);
    fn DeleteCriticalSection(cs: *mut [usize; 5]);
    fn InitializeSRWLock(lock: *mut usize);
    fn AcquireSRWLockShared(lock: *mut usize);
    fn TryAcquireSRWLockShared(lock: *mut usize) -> bool;
    fn ReleaseSRWLockShared(lock: *mut usize);
    fn AcquireSRWLockExclusive(lock: *mut usize);
    fn TryAcquireSRWLockExclusive(lock: *mut usize) -> bool;
    fn ReleaseSRWLockExclusive(lock: *mut usize);
}

#[kani::proof]
fn critical_section_recursion() {
    let mut cs = [0usize; 5];
    unsafe {
        InitializeCriticalSection(&mut cs);
        EnterCriticalSection(&mut cs);
        assert_ne!(TryEnterCriticalSection(&mut cs), 0);
        LeaveCriticalSection(&mut cs);
        LeaveCriticalSection(&mut cs);
        DeleteCriticalSection(&mut cs);
        InitializeCriticalSection(&mut cs);
        DeleteCriticalSection(&mut cs);
    }
}

#[kani::proof]
fn srw_modes() {
    let mut lock = 0;
    unsafe {
        InitializeSRWLock(&mut lock);
        AcquireSRWLockShared(&mut lock);
        assert!(!TryAcquireSRWLockExclusive(&mut lock));
        ReleaseSRWLockShared(&mut lock);
        AcquireSRWLockExclusive(&mut lock);
        assert!(!TryAcquireSRWLockShared(&mut lock));
        assert!(!TryAcquireSRWLockExclusive(&mut lock));
        ReleaseSRWLockExclusive(&mut lock);
        assert!(TryAcquireSRWLockShared(&mut lock));
        ReleaseSRWLockShared(&mut lock);
    }
}

#[kani::proof]
fn rust_rwlock() {
    let value = kani::any::<u8>();
    let lock = RwLock::new(0u8);
    let mut guard = lock.write().unwrap();
    *guard = value;
    assert!(lock.try_read().is_err());
    drop(guard);
    let reader = lock.read().unwrap();
    assert_eq!(*reader, value);
    assert!(lock.try_write().is_err());
}
