//! The emulator's debug port: stopping the firmware where one of its functions begins, looking at
//! what it was asked, and calling another function in its place. A request takes the emulator a
//! millisecond however many arrive together, so they are sent in bunches.

use std::io::{Read, Write};
use std::net::TcpStream;
use std::time::Duration;

pub struct Gdb {
    pub stream: TcpStream,
    buf: Vec<u8>,
    /// Answers still to come that nobody waits for.
    skip: usize,
}

fn unhex(h: &[u8]) -> Vec<u8> {
    // The emulator writes x where a register can't be read.
    let d = |c: u8| (c as char).to_digit(16).unwrap_or(0) as u8;
    h.chunks_exact(2).map(|c| d(c[0]) << 4 | d(c[1])).collect()
}

fn hex(b: &[u8]) -> String {
    b.iter().map(|b| format!("{b:02x}")).collect()
}

impl Gdb {
    pub fn new(stream: TcpStream) -> std::io::Result<Self> {
        stream.set_read_timeout(Some(Duration::from_secs(3)))?;
        let mut g = Self { stream, buf: Vec::new(), skip: 0 };
        g.ask(&["QStartNoAckMode".into()]).ok_or_else(|| std::io::Error::other("the debug port is silent"))?;
        Ok(g)
    }

    fn post(&mut self, requests: &[String]) -> Option<()> {
        let mut m = Vec::new();
        for r in requests {
            let sum = r.bytes().fold(0u8, |a, b| a.wrapping_add(b));
            m.extend(format!("${r}#{sum:02x}").bytes());
        }
        self.stream.write_all(&m).ok()
    }

    /// The next answer, if a whole one is here.
    fn take(&mut self) -> Option<Vec<u8>> {
        loop {
            let start = self.buf.iter().position(|&c| c == b'$')?;
            let end = start + self.buf[start..].iter().position(|&c| c == b'#')?;
            if self.buf.len() < end + 3 {
                return None;
            }
            let r = self.buf[start + 1..end].to_vec();
            self.buf.drain(..end + 3);
            if self.skip == 0 {
                return Some(r);
            }
            self.skip -= 1;
        }
    }

    /// Waits for an answer, or for the chip to stop.
    pub fn reply(&mut self) -> Option<Vec<u8>> {
        loop {
            if let Some(r) = self.take() {
                return Some(r);
            }
            self.fetch()?;
        }
    }

    /// Waits for more from the emulator.
    fn fetch(&mut self) -> Option<()> {
        let mut b = [0; 4096];
        loop {
            match self.stream.read(&mut b) {
                Ok(n @ 1..) => {
                    self.buf.extend_from_slice(&b[..n]);
                    return Some(());
                }
                Err(e) if e.kind() == std::io::ErrorKind::Interrupted => {}
                _ => return None,
            }
        }
    }

    /// Whether the chip has stopped by itself. Reads only what is there already.
    pub fn stopped(&mut self) -> std::io::Result<Option<Vec<u8>>> {
        let mut b = [0; 4096];
        self.stream.set_nonblocking(true)?;
        let end = loop {
            match self.stream.read(&mut b) {
                Ok(0) => break Err(std::io::ErrorKind::UnexpectedEof.into()),
                Ok(n) => self.buf.extend_from_slice(&b[..n]),
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => break Ok(()),
                Err(e) => break Err(e),
            }
        };
        self.stream.set_nonblocking(false)?;
        end.map(|()| self.take())
    }

    pub fn ask(&mut self, requests: &[String]) -> Option<Vec<Vec<u8>>> {
        self.post(requests)?;
        requests.iter().map(|_| self.reply()).collect()
    }

    /// Sends requests without waiting for their answers, then lets the chip run on.
    pub fn go_on(&mut self, mut requests: Vec<String>) -> Option<()> {
        // A question whose answer tells `halt` that the emulator has read everything up to here.
        requests.push("qC".into());
        self.skip += requests.len();
        requests.push("c".into());
        self.post(&requests)
    }

    /// Stops the chip. Gives what it had stopped at by itself, if it was quicker.
    ///
    /// When the emulator (1.6.0) reads this together with the `c` before it, it lets the chip run and
    /// only thinks of stopping when something else arrives. So first everything has to be answered.
    /// And a chip that stands already says so once more: both answers have to be taken, or all later
    /// ones are taken for the wrong question.
    pub fn halt(&mut self) -> Option<Option<Vec<u8>>> {
        // The answers come before the chip runs on, so what is behind the last one is a stop.
        let mut by_itself = self.take();
        while self.skip > 0 {
            self.fetch()?;
            by_itself = self.take();
        }
        self.stream.write_all(b"\x03").ok()?;
        loop {
            match self.reply()? {
                r if r.starts_with(b"T02") => return Some(by_itself),
                r => by_itself = Some(r),
            }
        }
    }

    pub fn read(&mut self, addr: u32, len: usize) -> Option<Vec<u8>> {
        let b = unhex(&self.ask(&[format!("m{addr:x},{len:x}")])?[0]);
        (b.len() == len).then_some(b)
    }

    /// The request that writes memory.
    pub fn poke(addr: u32, data: &[u8]) -> String {
        format!("M{addr:x},{:x}:{}", data.len(), hex(data))
    }

    pub fn write(&mut self, addr: u32, data: &[u8]) -> Option<()> {
        self.ask(&[Self::poke(addr, data)]).map(|_| ())
    }
}

/// The processor, stopped at the first instruction of a function or right behind a call of one.
/// Hides how the two instruction sets hand over arguments.
pub struct Cpu {
    regs: Vec<u32>,
    xtensa: bool,
    /// How far an Xtensa call turned the register window, in fours.
    turn: u32,
    changed: Vec<usize>,
}

/// Registers to be put back later: where to return to, and the arguments. Not by number: when the
/// firmware has done something else in between, Xtensa's window can be at another place.
pub struct Kept {
    back: u32,
    args: Vec<u32>,
}

const XT_WINDOW: usize = 69;
const XT_PS: usize = 73;

impl Cpu {
    /// Reads the registers of the core that stopped.
    pub fn new(g: &mut Gdb, stop: &[u8], xtensa: bool) -> Option<Self> {
        let stop = String::from_utf8_lossy(stop);
        let core = stop.split("thread:").nth(1).and_then(|t| t.split(';').next()).unwrap_or("1").to_string();
        let r = g.ask(&[format!("Hg{core}"), "g".into()])?;
        let regs: Vec<u32> = unhex(&r[1]).chunks_exact(4).map(|c| u32::from_le_bytes(c.try_into().unwrap())).collect();
        if regs.len() < if xtensa { XT_PS + 1 } else { 33 } {
            return None;
        }
        let turn = if xtensa { regs[XT_PS] >> 16 & 3 } else { 0 };
        Some(Self { regs, xtensa, turn, changed: Vec::new() })
    }

    fn window(&self, a: u32) -> usize {
        1 + ((self.regs[XT_WINDOW] * 4 + a) % 64) as usize
    }

    fn arg_at(&self, n: usize) -> usize {
        if self.xtensa { self.window(self.turn * 4 + 2 + n as u32) } else { 10 + n }
    }

    fn back_at(&self) -> usize {
        if self.xtensa { self.window(self.turn * 4) } else { 1 }
    }

    fn set(&mut self, reg: usize, v: u32) {
        if self.regs[reg] != v {
            self.regs[reg] = v;
            self.changed.push(reg);
        }
    }

    pub fn pc(&self) -> u32 {
        self.regs[if self.xtensa { 0 } else { 32 }]
    }

    pub fn sp(&self) -> u32 {
        self.regs[if self.xtensa { self.window(1) } else { 2 }]
    }

    pub fn turn(&self) -> u32 {
        self.turn
    }

    /// Behind a call, the window has turned back, and only the caller knew how far it was.
    pub fn set_turn(&mut self, turn: u32) {
        self.turn = turn;
        if self.xtensa {
            let ps = self.regs[XT_PS] & !(3 << 16) | turn << 16;
            self.set(XT_PS, ps);
        }
    }

    /// An argument, or behind the call (as number 0) the result.
    pub fn arg(&self, n: usize) -> u32 {
        self.regs[self.arg_at(n)]
    }

    pub fn set_arg(&mut self, n: usize, v: u32) {
        self.set(self.arg_at(n), v);
    }

    /// Where the function will return to.
    pub fn back(&self) -> u32 {
        let v = self.regs[self.back_at()];
        if self.xtensa { v & 0x3FFF_FFFF | self.pc() & 0xC000_0000 } else { v }
    }

    /// Returns from the function at once, with this result.
    pub fn leave(&mut self, result: u32) {
        let back = self.back();
        self.set_arg(0, result);
        self.set(if self.xtensa { 0 } else { 32 }, back);
    }

    /// Goes to a function instead, which will return to this very place. Gives what to restore then.
    pub fn call(&mut self, function: u32, args: &[u32]) -> Kept {
        let args_kept = (0..if self.xtensa { 6 } else { 8 }).map(|n| self.arg(n)).collect();
        let kept = Kept { back: self.regs[self.back_at()], args: args_kept };
        let here = self.pc();
        let back = if self.xtensa { here & 0x3FFF_FFFF | self.turn << 30 } else { here };
        self.set(self.back_at(), back);
        args.iter().enumerate().for_each(|(n, &a)| self.set_arg(n, a));
        self.set(if self.xtensa { 0 } else { 32 }, function);
        kept
    }

    pub fn restore(&mut self, kept: Kept) {
        self.set(self.back_at(), kept.back);
        kept.args.into_iter().enumerate().for_each(|(n, v)| self.set_arg(n, v));
    }

    /// The requests that write back what changed.
    pub fn changes(self) -> Vec<String> {
        self.changed.iter().map(|&r| format!("P{r:x}={}", hex(&self.regs[r].to_le_bytes()))).collect()
    }
}

/// Addresses of the functions in an ELF file that the simulator deals with.
pub fn symbols(elf: &[u8], wanted: &[&str]) -> Vec<(String, u32)> {
    let u32_at = |i: usize| elf.get(i..i + 4).map_or(0, |b| u32::from_le_bytes(b.try_into().unwrap())) as usize;
    let u16_at = |i: usize| elf.get(i..i + 2).map_or(0, |b| u16::from_le_bytes(b.try_into().unwrap())) as usize;
    let mut out = Vec::new();
    if !elf.starts_with(b"\x7fELF\x01\x01") {
        return out;
    }
    let (table, size, count) = (u32_at(32), u16_at(46), u16_at(48));
    let section = |n: usize| table + n * size;
    for s in (0..count).map(section).filter(|&s| u32_at(s + 4) == 2) {
        let (from, len, names) = (u32_at(s + 16), u32_at(s + 20), u32_at(section(u32_at(s + 24)) + 16));
        for e in (from..from + len).step_by(16) {
            let name = elf.get(names + u32_at(e)..).unwrap_or_default();
            let name = &name[..name.iter().take(64).position(|&c| c == 0).unwrap_or(0)];
            if let Some(w) = wanted.iter().find(|w| w.as_bytes() == name)
                && u32_at(e + 4) != 0
            {
                out.push((w.to_string(), u32_at(e + 4) as u32));
            }
        }
    }
    out
}
