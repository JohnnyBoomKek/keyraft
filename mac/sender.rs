// Apple virtual key codes to Linux evdev codes, physical ANSI, ISO and JIS positions.
static KEYS: [u16; 128] = [
    30, 31, 32, 33, 35, 34, 44, 45, 46, 47, 86, 48, 16, 17, 18, 19, 21, 20, 2, 3, 4, 5, 7, 6, 13,
    10, 8, 12, 9, 11, 27, 24, 22, 26, 23, 25, 28, 38, 36, 40, 37, 39, 43, 51, 53, 49, 50, 52, 15,
    57, 41, 14, 0, 1, 126, 125, 42, 58, 56, 29, 54, 100, 97, 0, 0, 83, 0, 55, 0, 78, 0, 69, 0, 0,
    0, 98, 96, 0, 74, 0, 0, 117, 82, 79, 80, 81, 75, 76, 77, 71, 0, 72, 73, 124, 89, 95, 63, 64,
    65, 61, 66, 67, 94, 87, 93, 99, 0, 70, 0, 68, 0, 88, 0, 0, 110, 102, 104, 111, 62, 107, 60,
    109, 59, 105, 106, 108, 103, 0,
];
#[no_mangle]
pub extern "C" fn linux_key(k: u16) -> u16 {
    KEYS.get(k as usize).copied().unwrap_or(0)
}
#[no_mangle]
pub extern "C" fn frame(kind: u8, code: u16, value: i32) -> u64 {
    u64::from(kind) | (1 << 8) | (u64::from(code) << 16) | ((value as u32 as u64) << 32)
}
#[test]
fn layout() {
    assert_eq!(linux_key(0), 30);
    assert_eq!(linux_key(123), 105);
    assert_eq!(
        frame(3, (-1i16) as u16, -2).to_le_bytes(),
        [3, 1, 255, 255, 254, 255, 255, 255]
    );
}

// HID keyboard usages indexed by Linux key code. Unmapped positions are ignored.
#[no_mangle]
pub extern "C" fn usage(code: u16) -> u8 {
    const MAP: &[u8] = &[
        0, 41, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 45, 46, 42, 43, 20, 26, 8, 21, 23, 28, 24,
        12, 18, 19, 47, 48, 40, 224, 4, 22, 7, 9, 10, 11, 13, 14, 15, 51, 52, 53, 225, 49, 29, 27,
        6, 25, 5, 17, 16, 54, 55, 56, 229, 85, 226, 44, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67,
        83, 71, 95, 96, 97, 86, 92, 93, 94, 87, 89, 90, 91, 98, 99, 0, 0, 100, 68, 69, 0, 0, 0, 0,
        0, 0, 0, 88, 228, 84, 70, 230, 0, 74, 82, 75, 80, 79, 77, 81, 78, 73, 76,
    ];
    match code {
        89 => 0x87, // Ro
        93 => 0x88, // Hiragana / Katakana
        94 => 0x8b, // Muhenkan
        95 => 0x8c, // Japanese keypad comma
        117 => 0x67,
        124 => 0x89, // Yen
        125 => 227,
        126 => 231,
        _ => MAP.get(code as usize).copied().unwrap_or(0),
    }
}
#[test]
fn hid_positions() {
    for (mac, hid) in [
        (0, 4),
        (55, 227),
        (56, 225),
        (36, 40),
        (53, 41),
        (123, 80),
        (126, 82),
    ] {
        assert_eq!(usage(linux_key(mac)), hid)
    }
}

#[test]
fn international_positions() {
    for (mac, evdev, hid) in [
        (10, 86, 100),
        (81, 117, 103),
        (89, 71, 95),
        (91, 72, 96),
        (92, 73, 97),
        (93, 124, 137),
        (94, 89, 135),
        (95, 95, 140),
        (102, 94, 139),
        (104, 93, 136),
    ] {
        assert_eq!(linux_key(mac), evdev);
        assert_eq!(usage(evdev), hid);
    }
}
