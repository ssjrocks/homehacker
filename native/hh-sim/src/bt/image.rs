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
        let hash = sha256(&out[..end]);
        out.get_mut(end..end + 32)?.copy_from_slice(&hash);
    }
    Some(out)
}

fn sha256(data: &[u8]) -> [u8; 32] {
    // The first 32 bits after the point of the square and cube roots of the first primes.
    let primes = (2u32..).filter(|n| (2..*n).take_while(|d| d * d <= *n).all(|d| n % d != 0));
    let part = |n: u32, root: u32| {
        // The largest x with x^root <= n * 2^(32 * root), of which the lowest 32 bits count.
        let (mut low, mut high) = (0u128, 1u128 << 36);
        while high - low > 1 {
            let mid = (low + high) / 2;
            let fits = if root == 2 { mid * mid <= (n as u128) << 64 } else { mid * mid * mid <= (n as u128) << 96 };
            if fits { low = mid } else { high = mid }
        }
        low as u32
    };
    let k: Vec<u32> = primes.clone().take(64).map(|p| part(p, 3)).collect();
    let mut h: Vec<u32> = primes.take(8).map(|p| part(p, 2)).collect();
    let mut all = data.to_vec();
    all.push(0x80);
    all.resize((all.len() + 8).next_multiple_of(64) - 8, 0);
    all.extend((data.len() as u64 * 8).to_be_bytes());
    for block in all.chunks(64) {
        let mut w: Vec<u32> = block.chunks(4).map(|b| u32::from_be_bytes([b[0], b[1], b[2], b[3]])).collect();
        for i in 16..64 {
            let (a, b) = (w[i - 15], w[i - 2]);
            let s0 = a.rotate_right(7) ^ a.rotate_right(18) ^ (a >> 3);
            let s1 = b.rotate_right(17) ^ b.rotate_right(19) ^ (b >> 10);
            w.push(w[i - 16].wrapping_add(s0).wrapping_add(w[i - 7]).wrapping_add(s1));
        }
        let mut v = h.clone();
        for i in 0..64 {
            let s1 = v[4].rotate_right(6) ^ v[4].rotate_right(11) ^ v[4].rotate_right(25);
            let choice = (v[4] & v[5]) ^ (!v[4] & v[6]);
            let t1 = v[7].wrapping_add(s1).wrapping_add(choice).wrapping_add(k[i]).wrapping_add(w[i]);
            let s0 = v[0].rotate_right(2) ^ v[0].rotate_right(13) ^ v[0].rotate_right(22);
            let most = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]);
            v.rotate_right(1);
            v[4] = v[4].wrapping_add(t1);
            v[0] = t1.wrapping_add(s0).wrapping_add(most);
        }
        h.iter_mut().zip(v).for_each(|(h, v)| *h = h.wrapping_add(v));
    }
    let mut out = [0; 32];
    out.chunks_mut(4).zip(h).for_each(|(o, h)| o.copy_from_slice(&h.to_be_bytes()));
    out
}

#[test]
fn a_known_hash() {
    let hex = |d: &[u8]| sha256(d).iter().map(|b| format!("{b:02x}")).collect::<String>();
    assert_eq!(hex(b"abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    assert_eq!(hex(b""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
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
    assert_eq!(new[end..], sha256(&new[..end]));
    assert!(patched(&image, 0x9000).is_none());
}
