# Contributing

Start with a reproducible desk setup or a focused change. Run `./test.sh` from the checkout on the platform you changed. Mac builds require a recent Xcode with Swift and Rust. Linux tests use stable Rust with rustfmt and Clippy. Build outputs live under build and linux/target.

For a UI change, check both appearances, empty profiles, a failed link and the release path. Regenerate the example renders with `./make-icon.sh` after building. Its example profile uses synthetic data. Keep private device addresses, logs, certificates and serials out of commits.

For transport changes, use an empty document, verify key-up and button-up, and disconnect during a drag. Confirm local control returns. For monitor changes, test both directions and unplug the second cable. Record physical results separately from simulated checks. Changes to the wire format must account for existing receivers.

Submit a small pull request with the issue, expected behavior, test results and untested hardware. Contributions are under the MIT license.
