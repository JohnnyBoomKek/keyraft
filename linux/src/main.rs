mod check;
#[cfg(test)]
mod hardware;
use evdev::{
    uinput::VirtualDevice as Device, AttributeSet, InputEvent as Event, KeyCode as Key,
    RelativeAxisCode as Axis,
};
use std::{
    fs::File,
    io::{self, Read, Write},
    mem::size_of,
    os::fd::{AsRawFd, FromRawFd},
};
#[repr(C)]
#[derive(Default)]
struct Addr {
    family: u16,
    psm: u16,
    addr: [u8; 6],
    cid: u16,
    kind: u8,
    pad: u8,
}
fn check(n: i32) -> io::Result<i32> {
    if n < 0 {
        Err(io::Error::last_os_error())
    } else {
        Ok(n)
    }
}
fn devices() -> io::Result<(Device, Device)> {
    let keys = AttributeSet::from_iter(
        (1..=111)
            .filter(|k| !matches!(k, 84 | 85))
            .chain([117, 124, 125, 126])
            .map(Key),
    );
    let kb = Device::builder()?
        .name("KeyRaft Keyboard")
        .with_keys(&keys)?
        .build()?;
    let mouse = Device::builder()?
        .name("KeyRaft Mouse")
        .with_keys(&AttributeSet::from_iter((272..=276).map(Key)))?
        .with_relative_axes(&AttributeSet::from_iter([
            Axis(0),
            Axis(1),
            Axis(6),
            Axis(8),
        ]))?
        .build()?;
    Ok((kb, mouse))
}
// Release held keys even when a socket closes halfway through a drag.
struct Held {
    down: [bool; 277],
}
impl Held {
    fn new() -> Self {
        Self { down: [false; 277] }
    }
    fn set(&mut self, code: u16, value: i32) {
        self.down[code as usize] = value != 0;
    }
    fn release(&mut self, mut emit: impl FnMut(u16)) {
        for (code, down) in self.down.iter_mut().enumerate() {
            if std::mem::take(down) {
                emit(code as u16);
            }
        }
    }
}
fn negotiate(stream: &mut File) -> io::Result<bool> {
    let mut hello = [0; 9];
    if stream.read(&mut hello)? != 8 || hello[0] != 0 || hello[2..8] != [0; 6] {
        return Ok(false);
    }
    if hello[1] != 1 {
        stream.write_all(b"V1")?;
        return Ok(false);
    }
    Ok(true)
}
fn session(mut stream: File) -> io::Result<()> {
    let timeout = libc::timeval {
        tv_sec: 2,
        tv_usec: 0,
    };
    unsafe {
        for option in [libc::SO_RCVTIMEO, libc::SO_SNDTIMEO] {
            check(libc::setsockopt(
                stream.as_raw_fd(),
                libc::SOL_SOCKET,
                option,
                &timeout as *const _ as _,
                size_of::<libc::timeval>() as _,
            ))?;
        }
    }
    if !negotiate(&mut stream)? {
        return Ok(());
    }
    let (mut keyboard, mut mouse) = devices()?;
    dispatch(stream, &mut keyboard, &mut mouse)
}
fn dispatch(stream: File, keyboard: &mut Device, mouse: &mut Device) -> io::Result<()> {
    let mut held = Held::new();
    let result = forward(stream, keyboard, mouse, &mut held);
    held.release(|code| {
        let device = if code >= 272 {
            &mut *mouse
        } else {
            &mut *keyboard
        };
        let _ = device.emit(&[Event::new(1, code, 0)]);
    });
    result
}
fn forward(
    mut stream: File,
    keyboard: &mut Device,
    mouse: &mut Device,
    held: &mut Held,
) -> io::Result<()> {
    stream.write_all(b"OK")?;
    let mut buf = [0u8; 65536];
    loop {
        let n = stream.read(&mut buf)?;
        if n == 0 || n % 8 != 0 {
            eprintln!("Closed, final packet size {n}");
            break;
        }
        for data in buf[..n].as_chunks::<8>().0 {
            if data == &[0, 1, 0, 0, 0, 0, 0, 0] {
                stream.write_all(b"OK")?;
            } else {
                emit_frame(data, keyboard, mouse, held)?;
            }
        }
    }
    Ok(())
}
fn emit_frame(
    data: &[u8; 8],
    keyboard: &mut Device,
    mouse: &mut Device,
    held: &mut Held,
) -> io::Result<()> {
    let code = u16::from_le_bytes([data[2], data[3]]);
    let v = i32::from_le_bytes(data[4..8].try_into().unwrap());
    if data[1] != 1 {
        return Err(io::Error::other("Invalid input frame"));
    }
    match data[0] {
        1 if matches!(code, 1..=111 | 117 | 124..=126) && matches!(v, 0 | 1) => {
            held.set(code, v);
            keyboard.emit(&[Event::new(1, code, v)])?
        }
        1 if (272..=276).contains(&code) && matches!(v, 0 | 1) => {
            held.set(code, v);
            mouse.emit(&[Event::new(1, code, v)])?
        }
        2 if matches!(code, 6 | 8) => mouse.emit(&[Event::new(2, code, v.clamp(-100, 100))])?,
        3 => mouse.emit(&[
            Event::new(2, 0, code as i16 as i32),
            Event::new(2, 1, v.clamp(-32768, 32767)),
        ])?,
        _ => return Err(io::Error::other("Invalid input frame")),
    }
    Ok(())
}
fn parse_address(value: &str) -> io::Result<[u8; 6]> {
    let invalid = || {
        io::Error::new(
            io::ErrorKind::InvalidInput,
            "Expected a Bluetooth address like 02:11:22:33:44:55",
        )
    };
    let mut result = [0; 6];
    let mut parts = value.split(':');
    for byte in result.iter_mut().rev() {
        let part = parts.next().ok_or_else(invalid)?;
        if part.len() != 2 || !part.bytes().all(|b| b.is_ascii_hexdigit()) {
            return Err(invalid());
        }
        *byte = u8::from_str_radix(part, 16).map_err(|_| invalid())?;
    }
    if parts.next().is_some() || result == [0; 6] || result == [255; 6] {
        return Err(invalid());
    }
    Ok(result)
}

fn main() -> io::Result<()> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args == ["--check"] || args == ["--check-input"] {
        if args == ["--check"] {
            check::bluetooth()?;
            println!("Bluetooth adapter is powered on");
        } else {
            println!("Checking input only. Bluetooth has not been tested.");
        }
        let _pair = devices().map_err(|e| {
            io::Error::other(format!(
                "Cannot create input devices. Check access to /dev/uinput ({e})."
            ))
        })?;
        println!("Virtual keyboard and mouse created successfully");
        return Ok(());
    }
    if args.is_empty() || args == ["--help"] {
        println!(
            "keyraft --check | keyraft --check-input | keyraft MAC_ADDRESS [--disconnect-on-exit]"
        );
        return Ok(());
    }
    let allowed = parse_address(&args[0])?;
    let disconnect = args.get(1).is_some_and(|s| s == "--disconnect-on-exit");
    if args.len() > 1 + usize::from(disconnect) {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "Unknown argument",
        ));
    }
    let server = listen(0x1009)?;
    eprintln!("Waiting for paired sender");
    loop {
        let Some(conn) = accept(&server, allowed)? else {
            continue;
        };
        eprintln!("Paired sender connected");
        if let Err(e) = session(conn) {
            eprintln!("Session ended: {e}")
        }
        // macOS retains a stale PSM mapping until the peer link closes.
        if disconnect {
            let _ = std::process::Command::new("/usr/bin/bluetoothctl")
                .args(["disconnect", &args[0]])
                .output();
        }
    }
}
fn listen(psm: u16) -> io::Result<File> {
    let addr = Addr {
        family: libc::AF_BLUETOOTH as u16,
        psm: psm.to_le(),
        ..Default::default()
    };
    unsafe {
        let fd = check(libc::socket(
            libc::AF_BLUETOOTH,
            libc::SOCK_SEQPACKET | libc::SOCK_CLOEXEC,
            0,
        ))?;
        let socket = File::from_raw_fd(fd);
        let security = [3u8, 0]; // BT_SECURITY_HIGH: authenticated, encrypted link
        check(libc::setsockopt(fd, 274, 4, security.as_ptr() as _, 2))?;
        check(libc::bind(
            fd,
            &addr as *const _ as _,
            size_of::<Addr>() as _,
        ))?;
        check(libc::listen(fd, 1))?;

        Ok(socket)
    }
}
fn accept(server: &File, allowed: [u8; 6]) -> io::Result<Option<File>> {
    let fd = server.as_raw_fd();
    unsafe {
        let mut peer = Addr::default();
        let mut len = size_of::<Addr>() as u32;
        let conn = File::from_raw_fd(check(libc::accept(fd, &mut peer as *mut _ as _, &mut len))?);
        if peer.addr != allowed {
            return Ok(None);
        }

        Ok(Some(conn))
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn wire_order() {
        assert_eq!(
            parse_address("02:11:22:33:44:aB").unwrap(),
            [171, 68, 51, 34, 17, 2]
        );
    }
    #[test]
    fn invalid_peers() {
        for peer in [
            "",
            "00:00:00:00:00:00",
            "02:11:22:33:44",
            "FF:FF:FF:FF:FF:FF",
            "02:11:22:33:44:GG",
            "02:11:22:33:44:55:66",
        ] {
            assert!(parse_address(peer).is_err())
        }
    }
    #[test]
    fn release_on_drop() {
        let mut held = Held::new();
        let codes = [29, 42, 54, 56, 97, 100, 125, 126, 272, 273, 274, 275, 276];
        for code in codes {
            held.set(code, 1);
        }
        held.set(30, 1);
        held.set(30, 0);
        let mut releases = Vec::new();
        held.release(|k| releases.push(k));
        held.release(|_| panic!("duplicate release"));
        assert_eq!(releases, codes);
    }
    #[test]
    fn supported_versions() {
        use std::os::unix::net::UnixStream;
        for version in [0, 1, 2, 255] {
            let (mut a, b) = UnixStream::pair().unwrap();
            a.write_all(&[0, version, 0, 0, 0, 0, 0, 0]).unwrap();
            let mut file = File::from(std::os::fd::OwnedFd::from(b));
            assert_eq!(negotiate(&mut file).unwrap(), version == 1);
            if version != 1 {
                let mut reply = [0; 2];
                a.read_exact(&mut reply).unwrap();
                assert_eq!(&reply, b"V1");
            }
        }
    }
    #[test]
    fn rejects_invalid_handshake() {
        use std::os::unix::net::UnixStream;
        let (mut a, b) = UnixStream::pair().unwrap();
        a.write_all(&[1, 1, 30, 0, 1, 0, 0, 0]).unwrap();
        session(File::from(std::os::fd::OwnedFd::from(b))).unwrap();
    }
}
