// Opt-in tests only. Observe exclusively the two temporary KeyRaft devices.
// Never accept an event node from the user or use a physical input device.
use super::*;
use std::io::{BufRead, BufReader};
use std::os::unix::net::UnixStream;
use std::process::{Command, Stdio};
use std::time::Instant;

fn with_observer(run: impl FnOnce(&mut Device, &mut Device, &mut dyn BufRead)) {
    let (mut keyboard, mut mouse) = devices().unwrap();
    let mut cmd = Command::new("docker");
    cmd.args([
        "run",
        "--rm",
        "--pull=never",
        "--network=none",
        "--cap-drop=ALL",
        "--read-only",
        "--security-opt=no-new-privileges",
    ]);
    for (dev, label) in [(&mut keyboard, "keyboard"), (&mut mouse, "mouse")] {
        let path = dev
            .enumerate_dev_nodes_blocking()
            .unwrap()
            .next()
            .unwrap()
            .unwrap();
        let sys = dev.get_syspath().unwrap().canonicalize().unwrap();
        assert!(sys.starts_with("/sys/devices/virtual/input"));
        assert!(sys.join(path.file_name().unwrap()).exists());
        cmd.arg(format!("--device={}:/{label}:r", path.display()));
    }
    let mut observer = cmd
        .args([
            "rust:1.100",
            "python3",
            "-u",
            "-c",
            include_str!("observe.py"),
        ])
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut events = BufReader::new(observer.stdout.take().unwrap());
    let mut line = String::new();
    events.read_line(&mut line).unwrap();
    assert_eq!(line.trim(), "exclusive");
    run(&mut keyboard, &mut mouse, &mut events);
    drop((keyboard, mouse));
    assert!(observer.wait().unwrap().success());
}

fn event(events: &mut dyn BufRead, expected: &str) {
    let mut line = String::new();
    events.read_line(&mut line).unwrap();
    assert_eq!(line.trim(), expected);
}

#[test]
#[ignore = "needs writable uinput and local rust:1.100 container image"]
fn disconnect() {
    with_observer(|kb, mouse, events| {
        let (mut tx, rx) = UnixStream::pair().unwrap();
        let codes: [u16; 13] = [29, 42, 54, 56, 97, 100, 125, 126, 272, 273, 274, 275, 276];
        std::thread::scope(|scope| {
            let task = scope
                .spawn(move || dispatch(File::from(std::os::fd::OwnedFd::from(rx)), kb, mouse));
            let mut ok = [0; 2];
            tx.read_exact(&mut ok).unwrap();
            assert_eq!(&ok, b"OK");
            for code in [86u16, 89, 93, 94, 95, 117, 124] {
                for value in [1u8, 0] {
                    tx.write_all(&[1, 1, code as u8, 0, value, 0, 0, 0])
                        .unwrap();
                    event(events, &format!("1 {code} {value}"));
                }
            }
            for code in codes {
                tx.write_all(&[1, 1, code as u8, (code >> 8) as u8, 1, 0, 0, 0])
                    .unwrap();
                event(events, &format!("1 {code} 1"));
            }
            for axis in [6, 8] {
                tx.write_all(&[2, 1, axis, 0, 1, 0, 0, 0]).unwrap();
                event(events, &format!("2 {axis} 1"));
            }
            drop(tx);
            task.join().unwrap().unwrap();
        });
        let mut released = Vec::new();
        for _ in codes {
            let mut line = String::new();
            events.read_line(&mut line).unwrap();
            let fields: Vec<u16> = line
                .split_whitespace()
                .map(|v| v.parse().unwrap())
                .collect();
            assert_eq!((fields[0], fields[2]), (1, 0));
            released.push(fields[1]);
        }
        released.sort_unstable();
        assert_eq!(released, codes);
        println!("Kernel confirmed 8 modifier and 5 button releases after disconnect");
    });
}

#[test]
#[ignore = "paired Bluetooth benchmark with the KeyRaft Mac client"]
fn latency() {
    let allowed = parse_address(&std::env::var("KEYRAFT_MAC").unwrap()).unwrap();
    with_observer(|kb, mouse, events| {
        let server = listen(0x100d).unwrap();
        println!("Ready for paired benchmark");
        let mut channel = accept(&server, allowed).unwrap().expect("Unexpected peer");
        let mut security = [0u8; 2];
        let mut length = 2;
        unsafe {
            check(libc::getsockopt(
                channel.as_raw_fd(),
                274,
                4,
                security.as_mut_ptr() as _,
                &mut length,
            ))
            .unwrap();
        }
        assert!(security[0] >= 3, "Expected BT_SECURITY_HIGH");
        let mut hello = [0; 9];
        let size = channel.read(&mut hello).unwrap();
        assert_eq!(&hello[..size], b"KR-move2");
        channel.write_all(b"KR-test").unwrap();
        let mut buf = [0; 9];
        let mut held = Held::new();
        // Only allow the exact fixture, even from the paired benchmark client.
        for (kind, code, value) in [
            (2u8, 8i16, 1i32),
            (2, 6, 1),
            (2, 8, -1),
            (2, 6, -1),
            (2, 8, -1),
            (2, 6, -1),
            (1, 275, 1),
            (1, 275, 0),
            (1, 276, 1),
            (1, 276, 0),
            (3, 1, -1),
            (3, -80, 48),
        ] {
            let mut expected = [kind, 1, 0, 0, 0, 0, 0, 0];
            expected[2..4].copy_from_slice(&code.to_le_bytes());
            expected[4..].copy_from_slice(&value.to_le_bytes());
            let n = channel.read(&mut buf).unwrap();
            assert_eq!(&buf[..n], &expected);
            emit_frame(&expected, kb, mouse, &mut held).unwrap();
            if kind == 3 {
                event(events, &format!("2 0 {code}"));
                event(events, &format!("2 1 {value}"));
            } else {
                event(events, &format!("{kind} {code} {value}"));
            }
            channel.write_all(b"input").unwrap();
        }
        println!("Kernel confirmed both scroll axes, inversion, side buttons and pointer scaling");
        let mut timings = Vec::new();
        for i in 0..200 {
            let n = channel.read(&mut buf).unwrap();
            let start = Instant::now();
            let delta = if i % 2 == 0 { 1i16 } else { -1i16 };
            let expected = [3, 1, delta as u8, (delta >> 8) as u8, 0, 0, 0, 0];
            assert_eq!(&buf[..n], &expected);
            emit_frame(&expected, kb, mouse, &mut held).unwrap();
            event(events, &format!("2 0 {delta}"));
            timings.push(start.elapsed().as_micros());
            channel.write_all(b"input").unwrap();
        }
        timings.sort_unstable();
        println!(
            "Receiver read through evdev observation, microseconds p50 {} p95 {} p99 {}",
            timings[99], timings[189], timings[197]
        );
    });
}

// Run only inside the disposable desktop test guest. The host desktop must
// never see these events, even if someone invokes all ignored tests locally.
#[test]
#[ignore = "requires an isolated KeyRaft desktop test VM"]
fn desktop_guest() {
    assert_eq!(
        std::fs::read_to_string("/sys/class/dmi/id/product_name")
            .unwrap()
            .trim(),
        "KeyRaft desktop test"
    );
    assert_ne!(unsafe { libc::geteuid() }, 0);
    let (mut tx, rx) = UnixStream::pair().unwrap();
    let server = std::thread::spawn(move || session(File::from(std::os::fd::OwnedFd::from(rx))));
    let hello = [0, 1, 0, 0, 0, 0, 0, 0];
    let mut ack = [0; 2];
    tx.write_all(&hello).unwrap();
    tx.read_exact(&mut ack).unwrap();
    assert_eq!(&ack, b"OK");
    // Keep the connection alive during device discovery by the compositor.
    for _ in 0..4 {
        std::thread::sleep(std::time::Duration::from_millis(500));
        tx.write_all(&hello).unwrap();
        tx.read_exact(&mut ack).unwrap();
        assert_eq!(&ack, b"OK");
    }
    for frame in [
        [3, 1, 22, 0, 11, 0, 0, 0],
        [3, 1, 19, 0, 7, 0, 0, 0],
        [3, 1, 12, 0, 5, 0, 0, 0],
        [3, 1, 10, 0, 4, 0, 0, 0],
        [1, 1, 16, 1, 1, 0, 0, 0],
        [1, 1, 16, 1, 0, 0, 0, 0],
        [2, 1, 8, 0, 1, 0, 0, 0],
        [1, 1, 37, 0, 1, 0, 0, 0],
        [1, 1, 37, 0, 0, 0, 0, 0],
    ] {
        tx.write_all(&frame).unwrap();
        std::thread::sleep(std::time::Duration::from_millis(150));
    }
    drop(tx);
    server.join().unwrap().unwrap();
}
