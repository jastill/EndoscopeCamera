# Endoscope

Live view and pictures from a "Geek szitman supercamera" USB endoscope (Kinpthy, USB ID 2ce3:3828, firmware 1.11) on Mac and iPhone.

    brew install xcodegen   # one-time
    xcodegen generate
    open EndoscopeCamera.xcodeproj

Make project changes in `project.yml`, not in Xcode.

- **Mac:** `Camera/USBConnection.swift` talks to the camera over USB. Working. The app isn't sandboxed because macOS won't open this camera from a sandboxed app. Pictures go to `~/Pictures/Endoscope`.
- **iPhone:** `Camera/AccessoryConnection.swift` uses Apple's External Accessory framework. Pictures go to Files and Photos.
- **Simulator:** launch with `-demo` for a moving test pattern.
- **Tests:** the `EndoscopeTests` scheme. Set `ENDOSCOPE_RECORDING` to a raw capture to replay it.

## Protocol over USB (Mac)

Interface 1, alternate setting 1, bulk in `0x82`. Control requests, all with wValue 5 and wIndex 0:

| Request | Type | bRequest | Data |
|---|---|---|---|
| Info | `0xa0` | 0 | read up to 512 bytes; width and height are u16 LE at `0x2e` and `0x30` |
| Start | `0x20` | 1 | 64 zero bytes |
| Stop | `0x20` | 2 | none |

Each frame is a 511-byte header (`dd cc 01`, then the payload length as u32 LE) followed by full-range YUYV pixels, 640x480. Header byte 7 is `0x02` when the button on the cable is pressed, which takes a picture.

The advertised "1920P" isn't a camera mode. The camera reports one size, 640x480, and no command to change it is known. The vendor app [enlarges photos when saving](https://github.com/technicallyvu/usb-scope/blob/HEAD/docs/image-quality.md). This app saves what the camera sends.

## Protocol over External Accessory (iPhone)

Worked out by testing with this camera. The accessory protocol is `com.ihighsky.dptl`. Messages start `cc bb <command>` and are padded with zeros to 64 bytes, because the camera waits for more data if a message is short.

| Command | Meaning | Reply |
|---|---|---|
| `01` | Info | `cc bb 01`, 3 more bytes, then the same info as over USB |
| `05` | Start | the same frames as over USB |

The camera sometimes misses the first start message, so the app sends it again if no video follows.

No stop command is known. Closing the session is enough, and starting again works. If data from the previous stream arrives first, the decoder skips it.

The USB protocol facts come from https://github.com/Revise-Robotics/supercamera-endoscope (docs/protocol.md) and from recordings of this camera.
