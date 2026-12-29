use std::{io, process::Command};

fn controller(status: &str) -> io::Result<()> {
    if status.contains("No default controller") {
        return Err(io::Error::other(
            "No Bluetooth adapter found. Connect one and try again.",
        ));
    }
    let field = |key: &str| {
        status
            .lines()
            .find_map(|line| line.trim().strip_prefix(key).map(str::trim))
    };
    match field("Powered:") {
        Some("yes") => {}
        Some("no") => {
            return Err(io::Error::other(
                "Turn on Bluetooth in Settings, then run the check again.",
            ))
        }
        _ => {
            return Err(io::Error::other(
                "Cannot reach Bluetooth. Check that the BlueZ service is running.",
            ))
        }
    }
    Ok(())
}

pub fn bluetooth() -> io::Result<()> {
    let output = Command::new("timeout")
        .args(["5s", "bluetoothctl", "show"])
        .env("LC_ALL", "C")
        .output()
        .map_err(|_| io::Error::other("Install coreutils and BlueZ to run the Bluetooth check."))?;
    match output.status.code() {
        Some(126 | 127) => Err(io::Error::other(
            "Install the BlueZ tools that provide bluetoothctl.",
        )),
        Some(124) => Err(io::Error::other(
            "Bluetooth did not respond. Check the BlueZ service.",
        )),
        _ => controller(&String::from_utf8_lossy(&output.stdout)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn controller_states() {
        assert!(controller("Controller Example\n Powered: yes\n").is_ok());
        for sample in [
            "Powered: no",
            "No default controller available",
            "",
            "Alias: Powered: yes",
        ] {
            assert!(controller(sample).is_err());
        }
    }
}
