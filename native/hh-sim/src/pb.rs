//! The little of protobuf that the emulator's co-simulation bus needs.

#[derive(Default)]
pub struct Out(pub Vec<u8>);

impl Out {
    pub fn new() -> Self {
        Self::default()
    }

    fn varint(&mut self, mut n: u64) {
        while n >= 0x80 {
            self.0.push(n as u8 | 0x80);
            n >>= 7;
        }
        self.0.push(n as u8);
    }

    pub fn int(mut self, field: u32, v: u64) -> Self {
        self.varint((field << 3) as u64);
        self.varint(v);
        self
    }

    /// Four bytes, for the fields that always have so many.
    pub fn fixed(mut self, field: u32, v: u32) -> Self {
        self.varint((field << 3 | 5) as u64);
        self.0.extend_from_slice(&v.to_le_bytes());
        self
    }

    /// One entry of a packed list.
    pub fn raw(mut self, v: u64) -> Self {
        self.varint(v);
        self
    }

    pub fn bytes(mut self, field: u32, v: &[u8]) -> Self {
        self.varint((field << 3 | 2) as u64);
        self.varint(v.len() as u64);
        self.0.extend_from_slice(v);
        self
    }

    pub fn msg(self, field: u32, m: Out) -> Self {
        self.bytes(field, &m.0)
    }
}

pub enum Value<'a> {
    Int(u64),
    Bytes(&'a [u8]),
}

impl<'a> Value<'a> {
    pub fn int(&self) -> u64 {
        if let Value::Int(v) = self { *v } else { 0 }
    }

    pub fn bytes(&self) -> &'a [u8] {
        if let Value::Bytes(b) = self { b } else { &[] }
    }
}

/// Walks the fields of a message; stops at the first malformed one.
pub struct Fields<'a>(pub &'a [u8]);

fn varint(b: &mut &[u8]) -> Option<u64> {
    let mut v = 0;
    for shift in (0..64).step_by(7) {
        let (&x, rest) = b.split_first()?;
        *b = rest;
        v |= ((x & 0x7f) as u64) << shift;
        if x & 0x80 == 0 {
            return Some(v);
        }
    }
    None
}

impl<'a> Iterator for Fields<'a> {
    type Item = (u32, Value<'a>);

    fn next(&mut self) -> Option<Self::Item> {
        let key = varint(&mut self.0)?;
        let n = match key & 7 {
            0 => return Some(((key >> 3) as u32, Value::Int(varint(&mut self.0)?))),
            1 => 8,
            2 => varint(&mut self.0)? as usize,
            5 => 4,
            _ => return None,
        };
        let (v, rest) = self.0.split_at_checked(n)?;
        self.0 = rest;
        Some(((key >> 3) as u32, Value::Bytes(v)))
    }
}

/// First occurrence of an integer field, or 0 (protobuf leaves out zeros).
pub fn int(msg: &[u8], field: u32) -> u64 {
    Fields(msg).find(|(f, _)| *f == field).map_or(0, |(_, v)| v.int())
}

pub fn bytes(msg: &[u8], field: u32) -> &[u8] {
    Fields(msg).find(|(f, _)| *f == field).map_or(&[], |(_, v)| v.bytes())
}

/// The entries of a packed list of integers.
pub fn packed(mut b: &[u8]) -> Vec<u64> {
    std::iter::from_fn(|| varint(&mut b)).collect()
}
