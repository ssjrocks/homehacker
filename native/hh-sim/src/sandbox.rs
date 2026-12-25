//! Every connection an emulator opens is caught before it leaves, and led to where the game's own
//! network says: another chip, a laptop, or nowhere. Nothing reaches the player's real network.
//!
//! The kernel does the catching (seccomp with a listener, Linux 5.9 or newer): the emulator's
//! `connect` waits until the game has connected the socket itself. Where that isn't allowed, the
//! emulator runs with its outgoing connections switched off instead.

use crate::air::{self, Way};
use crate::bt;
use std::io::{Error, Result};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::fs::FileExt;
use std::process::{Child, Command};

unsafe extern "C" {
    fn prctl(option: i32, ...) -> i32;
    fn syscall(number: i64, ...) -> i64;
    fn dup2(from: i32, to: i32) -> i32;
    fn ioctl(fd: i32, request: u64, ...) -> i32;
    fn connect(fd: i32, addr: *const u8, len: u32) -> i32;
    fn bind(fd: i32, addr: *const u8, len: u32) -> i32;
    fn getsockname(fd: i32, addr: *mut u8, len: *mut u32) -> i32;
    fn getsockopt(fd: i32, level: i32, name: i32, value: *mut i32, len: *mut u32) -> i32;
    fn poll(fds: *mut PollFd, n: u64, timeout: i32) -> i32;
    fn sendto(fd: i32, data: *const u8, len: usize, flags: i32, addr: *const u8, alen: u32) -> isize;
}

/// The emulator keeps its end of the listener here, where the game fetches it.
const SPOT: i32 = 200;
const CONNECT: i32 = 42;
const SENDTO: i32 = 44;
const BIND: i32 = 49;

#[repr(C)]
struct Filter {
    code: u16,
    yes: u8,
    no: u8,
    k: u32,
}

const fn load(at: u32) -> Filter {
    Filter { code: 0x20, yes: 0, no: 0, k: at }
}
const fn is(k: i32, yes: u8, no: u8) -> Filter {
    Filter { code: 0x15, yes, no, k: k as u32 }
}
const fn end(k: u32) -> Filter {
    Filter { code: 0x06, yes: 0, no: 0, k }
}
const ALLOW: u32 = 0x7FFF_0000;
const ASK: u32 = 0x7FC0_0000;
const DENY: u32 = 0x0005_0001;

/// Asks the game about connect, bind and a sendto with an address. Other ways out are shut.
static PROGRAM: [Filter; 18] = [
    load(4),
    is(0xC000_003Eu32 as i32, 1, 0), // x86-64
    end(DENY),
    load(0),
    is(CONNECT, 10, 0),
    is(BIND, 9, 0),
    is(SENDTO, 4, 0),
    is(46, 8, 0),  // sendmsg
    is(307, 7, 0), // sendmmsg
    is(425, 6, 0), // io_uring_setup
    end(ALLOW),
    load(48), // the address, in two halves
    is(0, 0, 2),
    load(52),
    is(0, 2, 0),
    end(ASK),
    end(DENY),
    end(ALLOW),
];

#[repr(C)]
struct Program {
    len: u16,
    filter: *const Filter,
}

#[repr(C)]
#[derive(Default)]
struct Call {
    id: u64,
    pid: u32,
    flags: u32,
    nr: i32,
    arch: u32,
    ip: u64,
    args: [u64; 6],
}

#[repr(C)]
struct Answer {
    id: u64,
    val: i64,
    error: i32,
    flags: u32,
}

#[repr(C)]
struct PollFd {
    fd: i32,
    events: i16,
    got: i16,
}

/// Has a program's connections caught from its first instruction on. `watch` must follow.
pub fn arm(cmd: &mut Command) {
    use std::os::unix::process::CommandExt;
    // SAFETY: only system calls, which may be made between fork and exec.
    unsafe {
        cmd.pre_exec(|| {
            const NO_NEW_PRIVS: i32 = 38;
            const SECCOMP: i64 = 317;
            let program = Program { len: PROGRAM.len() as u16, filter: PROGRAM.as_ptr() };
            // Set a filter (1), with a listener (8).
            if prctl(NO_NEW_PRIVS, 1u64, 0u64, 0u64, 0u64) != 0 {
                return Err(Error::last_os_error());
            }
            let fd = syscall(SECCOMP, 1u64, 8u64, &program as *const Program);
            if fd < 0 || dup2(fd as i32, SPOT) < 0 { Err(Error::last_os_error()) } else { Ok(()) }
        });
    }
}

fn fetch(pidfd: &OwnedFd, fd: i32) -> Result<OwnedFd> {
    const PIDFD_GETFD: i64 = 438;
    // SAFETY: a new descriptor of our own, or an error.
    unsafe {
        let got = syscall(PIDFD_GETFD, pidfd.as_raw_fd() as i64, fd as i64, 0i64);
        if got < 0 { Err(Error::last_os_error()) } else { Ok(OwnedFd::from_raw_fd(got as i32)) }
    }
}

/// Answers for the connections of an emulator that was started with `arm`, until it ends.
pub fn watch(child: &Child, chip: u32) -> Result<()> {
    const PIDFD_OPEN: i64 = 434;
    // SAFETY: as in `fetch`.
    let pidfd = unsafe {
        let fd = syscall(PIDFD_OPEN, child.id() as i64, 0i64);
        if fd < 0 {
            return Err(Error::last_os_error());
        }
        OwnedFd::from_raw_fd(fd as i32)
    };
    let listener = fetch(&pidfd, SPOT)?;
    let mem = std::fs::File::open(format!("/proc/{}/mem", child.id()))?;
    std::thread::spawn(move || {
        let mut fds = [listener.as_raw_fd(), pidfd.as_raw_fd()].map(|fd| PollFd { fd, events: 1, got: 0 });
        loop {
            // SAFETY: plain system calls on structures laid out as the kernel has them.
            unsafe {
                poll(fds.as_mut_ptr(), 2, -1);
                if fds[1].got != 0 || fds[0].got & 1 == 0 {
                    return; // it ended
                }
                let mut call = Call::default();
                if ioctl(listener.as_raw_fd(), 0xC050_2100, &mut call as *mut Call) != 0 {
                    continue;
                }
                let mut answer = Answer { id: call.id, val: 0, error: 0, flags: 0 };
                match decide(&call, &pidfd, &mem, chip) {
                    Ok(Some(v)) => answer.val = v,
                    Ok(None) => answer.flags = 1, // the kernel goes ahead with it
                    Err(e) => answer.error = -e.raw_os_error().unwrap_or(1),
                }
                ioctl(listener.as_raw_fd(), 0xC018_2101, &answer as *const Answer);
            }
        }
    });
    Ok(())
}

fn local(port: u16) -> [u8; 16] {
    let mut a = [0; 16];
    a[0] = 2;
    a[2..4].copy_from_slice(&port.to_be_bytes());
    a[4..8].copy_from_slice(&[127, 0, 0, 1]);
    a
}

fn check(result: i32) -> Result<Option<i64>> {
    if result < 0 { Err(Error::last_os_error()) } else { Ok(Some(result as i64)) }
}

fn decide(call: &Call, pidfd: &OwnedFd, mem: &std::fs::File, chip: u32) -> Result<Option<i64>> {
    let [fd, data, len, ..] = call.args;
    let (at, size) = if call.nr == SENDTO { (call.args[4], call.args[5]) } else { (data, len) };
    let mut a = [0; 16];
    if size < 16 {
        return Err(Error::from_raw_os_error(1));
    }
    mem.read_exact_at(&mut a, at)?;
    let port = u16::from_be_bytes([a[2], a[3]]);
    let ip = [a[4], a[5], a[6], a[7]];
    let unreachable = || Error::from_raw_os_error(101);
    if a[0] != 2 {
        return Err(unreachable()); // only IPv4 is played
    }
    let sock = fetch(pidfd, fd as i32)?;
    let sock = sock.as_raw_fd();
    if call.nr == BIND {
        // Its debug port would be open to the player's whole network.
        // SAFETY: as below.
        return check(unsafe { bind(sock, local(port).as_ptr(), 16) });
    }
    // SAFETY: system calls on a descriptor that is open for as long as this function runs.
    unsafe {
        let (mut kind, mut n) = (0i32, 4u32);
        getsockopt(sock, 1, 3, &mut kind, &mut n);
        let udp = kind == 2;
        let own_port = || {
            let (mut own, mut n) = (local(0), 16u32);
            getsockname(sock, own.as_mut_ptr(), &mut n);
            u16::from_be_bytes([own[2], own[3]])
        };
        if udp {
            if own_port() == 0 {
                bind(sock, local(0).as_ptr(), 16);
            }
            let to = local(air::datagrams(chip, ip, port, own_port())?);
            if call.nr == CONNECT {
                return check(connect(sock, to.as_ptr(), 16));
            }
            let mut d = vec![0; (len as usize).min(65536)];
            mem.read_exact_at(&mut d, data)?;
            return check(sendto(sock, d.as_ptr(), d.len(), 0, to.as_ptr(), 16) as i32);
        }
        if ip == [127, 0, 0, 1] && bt::port(chip) == Some(port) {
            return check(connect(sock, local(port).as_ptr(), 16)); // its Bluetooth controller
        }
        match air::route(chip, ip, port, false) {
            Way::To(target, host) => {
                if own_port() == 0 {
                    check(bind(sock, local(0).as_ptr(), 16))?;
                }
                let hub = local(air::expect(own_port(), chip, target, host)?);
                check(connect(sock, hub.as_ptr(), 16))
            }
            Way::Refused => Err(Error::from_raw_os_error(111)),
            // Nobody answers: the socket goes on trying, and the sketch gives up by itself.
            Way::Silent => Err(Error::from_raw_os_error(115)),
        }
    }
}
