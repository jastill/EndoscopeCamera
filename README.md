# Endoscope

Live view and pictures from a "Geek szitman supercamera" USB endoscope (Kinpthy, USB ID 2ce3:3828, firmware 1.11) on Mac and iPhone.

    brew install xcodegen   # one-time
    xcodegen generate
    open EndoscopeCamera.xcodeproj

Make project changes in `project.yml`, not in Xcode.

- **Mac:** `Camera/USBConnection.swift` talks to the camera over USB. Working. The app isn't sandboxed because macOS won't open this camera from a sandboxed app. Pictures go to `~/Pictures/Endoscope`.
- **iPhone:** `Camera/AccessoryConnection.swift` uses Apple's External Accessory framework. **Not yet tried with the camera.** How the camera starts video over this route isn't documented, so the app tries the known commands and logs replies (Share Log). Pictures go to Files and Photos.
- **Simulator:** launch with `-demo` for a moving test pattern.
- **Tests:** the `EndoscopeTests` scheme. Set `ENDOSCOPE_RECORDING` to a raw capture to replay it.

## Protocol (Mac)

Interface 1, alternate setting 1, bulk in `0x82`. Control requests, all with wValue 5 and wIndex 0:

| Request | Type | bRequest | Data |
|---|---|---|---|
| Info | `0xa0` | 0 | read up to 512 bytes; width and height are u16 LE at `0x2e` and `0x30` |
| Start | `0x20` | 1 | 64 zero bytes |
| Stop | `0x20` | 2 | none |

Each frame is a 511-byte header (`dd cc 01`, then the payload length as u32 LE) followed by full-range YUYV pixels, 640x480.

Protocol facts come from https://github.com/Revise-Robotics/supercamera-endoscope (docs/protocol.md) and from recordings of this camera.
