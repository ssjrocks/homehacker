//! Makes room for Bluetooth in a program for the ESP32 or ESP32-S3.
//!
//! On a real chip Bluetooth runs in a task of its own. The emulator instead calls the program's
//! Bluetooth functions from whatever task is running, which is mostly the idle task, and that has
//! only 1 KB of stack on these two: too little, so the program would crash at the first connection.
//! So a copy of the program goes into the chip in which the idle task asks for 2 KB. Nothing else
//! changes, and the sketch's own files stay as they are.

/// `movi aN, 0x43c` and `movi aN, 0x7fc` without their first byte, which says which register.
const SMALL: [u8; 2] = [0xA4, 0x3C];
const LARGE: [u8; 2] = [0xA7, 0xFC];

/// The program with more stack for its idle task, or as it was if it isn't one of those.
pub fn roomier(mut image: Vec<u8>, elf: &[u8]) -> Vec<u8> {
    let at = crate::gdb::symbols(elf, &["vApplicationGetIdleTaskMemory"]).first().map(|s| s.1);
    if let Some(done) = at.and_then(|at| patched(&image, at)) {
        image = done;
    }
    image
}

fn patched(image: &[u8], function: u32) -> Option<Vec<u8>> {
    let word = |i: usize| Some(u32::from_le_bytes(image.get(i..i + 4)?.try_into().ok()?));
    if image.first() != Some(&0xE9) {
        return None;
    }
    // A header of 24 bytes, then parts with where they go and how long they are.
    let mut out = image.to_vec();
    let mut at = 24;
    let mut sum = 0xEF;
    let mut changed = 0;
    for _ in 0..image[1] {
        let (to, len) = (word(at)?, word(at + 4)? as usize);
        let from = at + 8;
        if (to..to + len as u32).contains(&function) {
            let start = from + (function - to) as usize;
            for i in start..(start + 0x3C).min(from + len - 2) {
                if out[i] & 0xF == 2 && out[i + 1..i + 3] == SMALL {
                    out[i + 1..i + 3].copy_from_slice(&LARGE);
                    changed += 1;
                }
            }
        }
        at = from + len;
        sum = out.get(from..at)?.iter().fold(sum, |s, b| s ^ b);
    }
    // Once to ask for the memory, and once to say how much it is.
    if changed != 2 {
        return None;
    }
    // One byte of checksum at the end of a block of 16, then a hash of everything, if it has one.
    let end = (at + 16) & !15;
    *out.get_mut(end - 1)? = sum;
    if image[23] == 1 {
        let hash = crate::hash::sha256(&out[..end]);
        out.get_mut(end..end + 32)?.copy_from_slice(&hash);
    }
    Some(out)
}

#[test]
fn only_two_instructions_and_the_sums_change() {
    // One part of 64 bytes that goes to 0x4000, with the function at 0x4010.
    let mut image = vec![0u8; 24];
    (image[0], image[1], image[23]) = (0xE9, 1, 1);
    image.extend(0x4000u32.to_le_bytes());
    image.extend(64u32.to_le_bytes());
    let mut code = [7u8; 64];
    code[16 + 3..16 + 6].copy_from_slice(&[0xA2, 0xA4, 0x3C]);
    code[16 + 30..16 + 33].copy_from_slice(&[0x82, 0xA4, 0x3C]);
    image.extend(code);
    image.resize((image.len() + 16) & !15, 0);
    let end = image.len();
    image.extend([0; 32]);
    let new = patched(&image, 0x4010).unwrap();
    let differ: Vec<usize> = (0..end - 1).filter(|i| new[*i] != image[*i]).collect();
    assert_eq!(differ, [52, 53, 79, 80]);
    assert_eq!(new[end - 1], new[32..96].iter().fold(0xEF, |s, b| s ^ b));
    assert_eq!(new[end..], crate::hash::sha256(&new[..end]));
    assert!(patched(&image, 0x9000).is_none());
}
