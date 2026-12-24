//! The files on an SD card's image: makes an empty card, and reads what a sketch wrote.

use std::fs::File;
use std::io::{Error, Read, Result, Seek, SeekFrom, Write};
use std::path::Path;

const SECTOR: usize = 512;
/// 128 MB, as cards for microcontrollers once were.
pub const SECTORS: u32 = 262_144;
const START: u32 = 2048;
const PER_CLUSTER: u8 = 8;
const FAT_SECTORS: u16 = 127;
const ROOT_ENTRIES: u16 = 512;

/// Writes the image of a new card: one FAT16 partition, no files. The file only takes the room of
/// what is written to it.
pub fn format(path: &Path) -> Result<()> {
    let mut f = File::create(path)?;
    f.set_len(SECTORS as u64 * SECTOR as u64)?;
    let mut mbr = [0u8; SECTOR];
    mbr[446..462].copy_from_slice(&[0, 0xFE, 0xFF, 0xFF, 0x06, 0xFE, 0xFF, 0xFF, 0, 0, 0, 0, 0, 0, 0, 0]);
    mbr[454..458].copy_from_slice(&START.to_le_bytes());
    mbr[458..462].copy_from_slice(&(SECTORS - START).to_le_bytes());
    mbr[510..].copy_from_slice(&[0x55, 0xAA]);
    f.write_all(&mbr)?;
    let mut b = [0u8; SECTOR];
    b[..11].copy_from_slice(b"\xEB\x3C\x90MSDOS5.0");
    b[11..13].copy_from_slice(&(SECTOR as u16).to_le_bytes());
    b[13] = PER_CLUSTER;
    b[14] = 1; // reserved sectors
    b[16] = 2; // copies of the table
    b[17..19].copy_from_slice(&ROOT_ENTRIES.to_le_bytes());
    b[21] = 0xF8;
    b[22..24].copy_from_slice(&FAT_SECTORS.to_le_bytes());
    b[24] = 63;
    b[26] = 255;
    b[28..32].copy_from_slice(&START.to_le_bytes());
    b[32..36].copy_from_slice(&(SECTORS - START).to_le_bytes());
    b[36] = 0x80;
    b[38] = 0x29;
    b[39..43].copy_from_slice(b"HHSD");
    b[43..62].copy_from_slice(b"NO NAME    FAT16   ");
    b[510..].copy_from_slice(&[0x55, 0xAA]);
    f.seek(SeekFrom::Start(START as u64 * SECTOR as u64))?;
    f.write_all(&b)?;
    for copy in 0..2 {
        f.seek(SeekFrom::Start((START as u64 + 1 + copy * FAT_SECTORS as u64) * SECTOR as u64))?;
        f.write_all(&[0xF8, 0xFF, 0xFF, 0xFF])?;
    }
    Ok(())
}

/// A file on the card.
#[derive(Clone, Debug, PartialEq)]
pub struct Entry {
    /// With its folders, as "logs/flight.csv".
    pub path: String,
    pub size: u32,
    first: u32,
}

struct Volume {
    f: File,
    wide: bool,
    per_cluster: u64,
    fat_at: u64,
    root_at: u64,
    root_sectors: u64,
    root_cluster: u32,
    data_at: u64,
    clusters: u32,
}

impl Volume {
    fn open(path: &Path) -> Result<Self> {
        let mut f = File::open(path)?;
        let mut s = [0u8; SECTOR];
        f.read_exact(&mut s)?;
        let word = |s: &[u8], at: usize| u16::from_le_bytes([s[at], s[at + 1]]) as u32;
        let long = |s: &[u8], at: usize| u32::from_le_bytes(s[at..at + 4].try_into().unwrap());
        let mut start = 0;
        if word(&s, 11) != SECTOR as u32 {
            start = long(&s, 454) as u64;
            f.seek(SeekFrom::Start(start * SECTOR as u64))?;
            f.read_exact(&mut s)?;
        }
        if word(&s, 11) != SECTOR as u32 || s[13] == 0 || word(&s, 510) != 0xAA55 {
            return Err(Error::other("the card isn't formatted"));
        }
        let small = word(&s, 22);
        let fat = if small != 0 { small } else { long(&s, 36) } as u64;
        let total = if word(&s, 19) != 0 { word(&s, 19) } else { long(&s, 32) } as u64;
        let fat_at = start + word(&s, 14) as u64;
        let root_at = fat_at + fat * s[16] as u64;
        let root_sectors = (word(&s, 17) as u64 * 32).div_ceil(SECTOR as u64);
        let data_at = root_at + root_sectors;
        let clusters = ((start + total).saturating_sub(data_at) / s[13] as u64) as u32;
        Ok(Self {
            f,
            wide: small == 0,
            per_cluster: s[13] as u64,
            fat_at,
            root_at,
            root_sectors,
            root_cluster: long(&s, 44),
            data_at,
            clusters,
        })
    }

    fn sectors(&mut self, at: u64, n: u64) -> Result<Vec<u8>> {
        let mut b = vec![0; n as usize * SECTOR];
        self.f.seek(SeekFrom::Start(at * SECTOR as u64))?;
        self.f.read_exact(&mut b)?;
        Ok(b)
    }

    fn next(&mut self, cluster: u32) -> Result<Option<u32>> {
        let bytes = if self.wide { 4 } else { 2 };
        let at = cluster as u64 * bytes;
        let s = self.sectors(self.fat_at + at / SECTOR as u64, 1)?;
        let i = at as usize % SECTOR;
        let n = if self.wide {
            u32::from_le_bytes(s[i..i + 4].try_into().unwrap()) & 0x0FFF_FFFF
        } else {
            u16::from_le_bytes([s[i], s[i + 1]]) as u32
        };
        Ok((2..self.clusters + 2).contains(&n).then_some(n))
    }

    /// The contents of a chain of clusters, `most` bytes at most.
    fn chain(&mut self, first: u32, most: usize) -> Result<Vec<u8>> {
        let mut out = Vec::new();
        let mut at = (2..self.clusters + 2).contains(&first).then_some(first);
        let mut left = self.clusters; // a broken table can lead in circles
        while let (Some(c), true, true) = (at, out.len() < most, left > 0) {
            out.extend(self.sectors(self.data_at + (c as u64 - 2) * self.per_cluster, self.per_cluster)?);
            at = self.next(c)?;
            left -= 1;
        }
        out.truncate(most);
        Ok(out)
    }

    fn folder(&mut self, data: &[u8], path: &str, depth: usize, out: &mut Vec<Entry>) -> Result<()> {
        let mut long: Vec<u16> = Vec::new();
        for e in data.chunks_exact(32) {
            match (e[0], e[11]) {
                (0, _) => break,
                (0xE5, _) => long.clear(),
                (n, 0x0F) => {
                    if n & 0x40 != 0 {
                        long.clear();
                    }
                    let part = [&e[1..11], &e[14..26], &e[28..32]].concat();
                    let units = part.chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]]));
                    long.splice(0..0, units.take_while(|&u| u != 0 && u != 0xFFFF));
                }
                (_, kind) => {
                    let text = |b: &[u8]| String::from_utf8_lossy(b).trim_end().to_string();
                    let mut name = String::from_utf16_lossy(&std::mem::take(&mut long));
                    if name.is_empty() {
                        // Two bits say whether the short name was typed in small letters.
                        let case = |s: String, bit: u8| if e[12] & bit != 0 { s.to_lowercase() } else { s };
                        let (stem, ext) = (case(text(&e[..8]), 8), case(text(&e[8..11]), 16));
                        name = if ext.is_empty() { stem } else { format!("{stem}.{ext}") };
                    }
                    if kind & 0x08 != 0 || name.starts_with('.') {
                        continue;
                    }
                    let first = u16::from_le_bytes([e[26], e[27]]) as u32
                        | if self.wide { (u16::from_le_bytes([e[20], e[21]]) as u32) << 16 } else { 0 };
                    let path = format!("{path}{name}");
                    if kind & 0x10 == 0 {
                        out.push(Entry { path, size: u32::from_le_bytes(e[28..32].try_into().unwrap()), first });
                    } else if depth < 8 {
                        let inside = self.chain(first, 1 << 20)?;
                        self.folder(&inside, &format!("{path}/"), depth + 1, out)?;
                    }
                }
            }
        }
        Ok(())
    }

    fn list(&mut self) -> Result<Vec<Entry>> {
        let root = if self.wide {
            self.chain(self.root_cluster, 1 << 20)?
        } else {
            self.sectors(self.root_at, self.root_sectors)?
        };
        let mut out = Vec::new();
        self.folder(&root, "", 0, &mut out)?;
        Ok(out)
    }
}

/// All files on a card.
pub fn list(image: &Path) -> Result<Vec<Entry>> {
    Volume::open(image)?.list()
}

/// The contents of one of them.
pub fn read(image: &Path, path: &str) -> Result<Vec<u8>> {
    let mut v = Volume::open(image)?;
    let e = v.list()?.into_iter().find(|e| e.path == path).ok_or_else(|| Error::other("no such file on the card"))?;
    v.chain(e.first, e.size as usize)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_card_is_empty_and_holds_files() {
        let p = std::env::temp_dir().join(format!("hh-card-{}.img", std::process::id()));
        format(&p).unwrap();
        assert_eq!(list(&p).unwrap(), []);
        // A file of two clusters that aren't neighbours, by hand.
        let mut f = File::options().write(true).open(&p).unwrap();
        let mut put = |sector: u64, at: u64, b: &[u8]| {
            f.seek(SeekFrom::Start(sector * 512 + at)).unwrap();
            f.write_all(b).unwrap();
        };
        let (fat, root) = (START as u64 + 1, START as u64 + 1 + 254);
        put(fat, 4, &[5, 0]);
        put(fat, 10, &[0xFF, 0xFF]);
        let mut e = *b"FLIGHT  CSV\x20\x00\0\0\0\0\0\0\0\0\0\0\0\0\0\x02\0\x02\x10\0\0";
        e[12] = 0x18;
        put(root, 0, &e);
        let data = root + 32;
        put(data, 0, &[b'a'; 4096]);
        put(data + 3 * 8, 0, b"zz");
        let l = list(&p).unwrap();
        assert_eq!((l[0].path.as_str(), l[0].size), ("flight.csv", 4098));
        let d = read(&p, "flight.csv").unwrap();
        assert_eq!((d.len(), &d[4095..]), (4098, &b"azz"[..]));
        std::fs::remove_file(&p).unwrap();
    }
}
