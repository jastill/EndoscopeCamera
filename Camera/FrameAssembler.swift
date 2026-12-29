import Foundation

/// One complete picture as the camera sent it.
enum CameraFrame: Equatable {
    /// Packed YUYV (4:2:2, full range), width x height x 2 bytes.
    case yuyv(Data, width: Int, height: Int)
    case jpeg(Data)
}

/// Turns the camera's byte stream into frames. Works on any chunk size.
///
/// Raw protocol: a 511-byte header starting `dd cc 01 <payload length, u32 LE>`, then the pixels.
/// JPEG protocol: packets `aa bb <id> <length, u16 LE> <frame id> <6 bytes> <jpeg bytes>`.
///
/// If bytes go missing, a frame's successor starts early. Such frames are dropped, not shown torn.
struct FrameAssembler {
    static let rawHeaderLength = 511
    private static let maxPayload = 3840 * 2160 * 2

    /// Raw frame size. The header only carries the byte count, so other sizes are looked up from it.
    var rawSize = (width: 640, height: 480)
    private(set) var droppedFrames = 0
    /// Presses of the button on the camera's cable. The camera marks them in header byte 7.
    private(set) var buttonPresses = 0
    private static let buttonFlag: UInt8 = 0x02
    private var buttonDown = false

    private var buffer = Data()
    private var jpeg = Data()
    private var jpegFrameID: UInt8?

    mutating func reset() { self = FrameAssembler(rawSize: rawSize) }

    init(rawSize: (width: Int, height: Int) = (640, 480)) { self.rawSize = rawSize }

    mutating func append(_ data: Data) -> [CameraFrame] {
        buffer.append(data)
        var frames: [CameraFrame] = []
        while let step = next() { if let frame = step.frame { frames.append(frame) } }
        return frames
    }

    /// Consumes one unit from the buffer. Nil means more data is needed.
    private mutating func next() -> (frame: CameraFrame?, Void)? {
        guard buffer.count >= 12 else { return nil }
        let bytes = [UInt8](buffer.prefix(12))
        if let length = Self.rawPayloadLength(bytes) { return nextRaw(length) }
        if bytes[0] == 0xAA, bytes[1] == 0xBB, bytes[2] == 7 || bytes[2] == 11 { return nextJPEGPacket(bytes) }
        return resync()
    }

    private static func rawPayloadLength(_ b: [UInt8]) -> Int? {
        guard b[0] == 0xDD, b[1] == 0xCC, b[2] == 1 else { return nil }
        let n = Int(b[3]) | Int(b[4]) << 8 | Int(b[5]) << 16 | Int(b[6]) << 24
        return n > 0 && n <= maxPayload ? n : nil
    }

    private mutating func nextRaw(_ length: Int) -> (CameraFrame?, Void)? {
        let total = Self.rawHeaderLength + length
        guard buffer.count >= total else { return nil }
        let start = buffer.startIndex
        noteButton(buffer[start + 7])
        let payload = buffer[(start + Self.rawHeaderLength)..<(start + total)]
        // The header start inside the pixels means bytes were lost and the next frame began early.
        // Only 7 bytes are compared because byte 7 changes with the camera's button.
        if let early = payload.range(of: buffer.prefix(7)) {
            droppedFrames += 1
            drop(early.lowerBound - start)
            return (nil, ())
        }
        let pixels = Data(payload)
        drop(total)
        guard let size = size(forPayload: length) else { return (nil, ()) }
        return (.yuyv(pixels, width: size.width, height: size.height), ())
    }

    /// Counts a press once, however many frames in a row carry the flag.
    private mutating func noteButton(_ flags: UInt8) {
        let down = flags & Self.buttonFlag != 0
        if down && !buttonDown { buttonPresses += 1 }
        buttonDown = down
    }

    private func size(forPayload length: Int) -> (width: Int, height: Int)? {
        if rawSize.width * rawSize.height * 2 == length { return rawSize }
        return [(320, 240), (640, 480), (1280, 720), (1280, 960), (1920, 1080)]
            .first { $0.0 * $0.1 * 2 == length }.map { (width: $0.0, height: $0.1) }
    }

    private mutating func nextJPEGPacket(_ b: [UInt8]) -> (CameraFrame?, Void)? {
        let total = 5 + (Int(b[3]) | Int(b[4]) << 8)
        guard total >= 12 else { return resync() }
        guard buffer.count >= total else { return nil }
        let start = buffer.startIndex
        noteButton(b[7])
        var finished: CameraFrame?
        if jpegFrameID != b[5] {
            if jpeg.starts(with: [0xFF, 0xD8]), jpeg.range(of: Data([0xFF, 0xD9])) != nil {
                finished = .jpeg(jpeg)
            } else if !jpeg.isEmpty {
                droppedFrames += 1
            }
            jpeg = Data()
            jpegFrameID = b[5]
        }
        jpeg.append(buffer[(start + 12)..<(start + total)])
        drop(total)
        return (finished, ())
    }

    /// Skips to the next thing that looks like a header, keeping a short tail in case one is split.
    private mutating func resync() -> (CameraFrame?, Void)? {
        let rest = buffer.dropFirst()
        let found = [Data([0xDD, 0xCC, 0x01]), Data([0xAA, 0xBB, 0x07])]
            .compactMap { rest.range(of: $0)?.lowerBound }.min()
        if let found { drop(found - buffer.startIndex); return (nil, ()) }
        drop(buffer.count - 3)
        return nil
    }

    private mutating func drop(_ count: Int) { buffer = Data(buffer.dropFirst(count)) }
}
