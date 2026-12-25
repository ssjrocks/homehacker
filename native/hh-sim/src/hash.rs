//! The hashes that firmware images carry and that updates over the air are signed with.

use std::sync::OnceLock;

/// Splits a message into blocks of 64 bytes, with its length in bits at the end.
fn blocks(data: &[u8], end: [u8; 8]) -> Vec<u8> {
    let mut all = data.to_vec();
    all.push(0x80);
    all.resize((all.len() + 8).next_multiple_of(64) - 8, 0);
    all.extend(end);
    all
}

/// The first 32 bits after the point of the cube roots of the first 64 primes, and of the square
/// roots of the first 8.
fn constants() -> &'static (Vec<u32>, Vec<u32>) {
    static ALL: OnceLock<(Vec<u32>, Vec<u32>)> = OnceLock::new();
    ALL.get_or_init(|| {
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
        (primes.clone().take(64).map(|p| part(p, 3)).collect(), primes.take(8).map(|p| part(p, 2)).collect())
    })
}

pub fn sha256(data: &[u8]) -> [u8; 32] {
    let (k, h) = constants();
    let mut h: [u32; 8] = h[..].try_into().unwrap();
    for block in blocks(data, (data.len() as u64 * 8).to_be_bytes()).chunks(64) {
        let mut w = [0u32; 64];
        for (w, b) in w.iter_mut().zip(block.chunks(4)) {
            *w = u32::from_be_bytes([b[0], b[1], b[2], b[3]]);
        }
        for i in 16..64 {
            let (a, b) = (w[i - 15], w[i - 2]);
            let s0 = a.rotate_right(7) ^ a.rotate_right(18) ^ (a >> 3);
            let s1 = b.rotate_right(17) ^ b.rotate_right(19) ^ (b >> 10);
            w[i] = w[i - 16].wrapping_add(s0).wrapping_add(w[i - 7]).wrapping_add(s1);
        }
        let mut v = h;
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

pub fn md5(data: &[u8]) -> [u8; 16] {
    const TURNS: [[u32; 4]; 4] = [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]];
    let mut h = [0x6745_2301u32, 0xEFCD_AB89, 0x98BA_DCFE, 0x1032_5476];
    let sines: Vec<u32> = (1..=64).map(|i| ((i as f64).sin().abs() * 4294967296.0) as u32).collect();
    for block in blocks(data, (data.len() as u64 * 8).to_le_bytes()).chunks(64) {
        let w: Vec<u32> = block.chunks(4).map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect();
        let [mut a, mut b, mut c, mut d] = h;
        for i in 0..64 {
            let (f, g) = match i / 16 {
                0 => ((b & c) | (!b & d), i),
                1 => ((d & b) | (!d & c), (5 * i + 1) % 16),
                2 => (b ^ c ^ d, (3 * i + 5) % 16),
                _ => (c ^ (b | !d), 7 * i % 16),
            };
            let sum = a.wrapping_add(f).wrapping_add(sines[i]).wrapping_add(w[g]);
            (a, d, c) = (d, c, b);
            b = b.wrapping_add(sum.rotate_left(TURNS[i / 16][i % 4]));
        }
        h.iter_mut().zip([a, b, c, d]).for_each(|(h, v)| *h = h.wrapping_add(v));
    }
    let mut out = [0; 16];
    out.chunks_mut(4).zip(h).for_each(|(o, h)| o.copy_from_slice(&h.to_le_bytes()));
    out
}

/// PBKDF2 with HMAC-SHA256: the first 32 bytes.
pub fn stretch(password: &[u8], salt: &[u8], rounds: u32) -> [u8; 32] {
    let mut key = [0; 64];
    if password.len() > 64 {
        key[..32].copy_from_slice(&sha256(password));
    } else {
        key[..password.len()].copy_from_slice(password);
    }
    let sign = |text: &[u8]| {
        let inner = sha256(&[&key.map(|b| b ^ 0x36)[..], text].concat());
        sha256(&[&key.map(|b| b ^ 0x5C)[..], &inner[..]].concat())
    };
    let mut u = sign(&[salt, &[0, 0, 0, 1]].concat());
    let mut out = u;
    for _ in 1..rounds {
        u = sign(&u);
        out.iter_mut().zip(u).for_each(|(o, u)| *o ^= u);
    }
    out
}

pub fn hex(data: &[u8]) -> String {
    data.iter().map(|b| format!("{b:02x}")).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_hashes() {
        assert_eq!(hex(&sha256(b"abc")), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
        assert_eq!(hex(&sha256(b"")), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
        assert_eq!(hex(&md5(b"")), "d41d8cd98f00b204e9800998ecf8427e");
        assert_eq!(hex(&md5(b"The quick brown fox jumps over the lazy dog")), "9e107d9d372bb6826bd81d3542a419d6");
        assert_eq!(hex(&stretch(b"password", b"salt", 2)), "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43");
    }
}
