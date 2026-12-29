import XCTest

final class FrameAssemblerTests: XCTestCase {
    private let w = 320, h = 240

    private func raw(_ value: UInt8) -> Data {
        let n = w * h * 2
        var d = Data([0xDD, 0xCC, 1, UInt8(n & 255), UInt8(n >> 8 & 255), UInt8(n >> 16), 0, 0])
        d.append(Data(repeating: 0x7F, count: 503))
        d.append(Data(repeating: value, count: n))
        return d
    }

    private func feed(_ input: Data, chunk: Int) -> (frames: [CameraFrame], dropped: Int) {
        let data = Data([UInt8](input)) // A slice keeps its old indices, so rebase to zero.
        var a = FrameAssembler(), out: [CameraFrame] = [], i = 0
        while i < data.count { out += a.append(data[i..<min(i + chunk, data.count)]); i += chunk }
        return (out, a.droppedFrames)
    }

    private func expected(_ v: UInt8) -> CameraFrame { .yuyv(Data(repeating: v, count: w * h * 2), width: w, height: h) }

    func testFramesSurviveAnyChunkSize() {
        for chunk in [997, 16384, 65536, 1_000_000] {
            let r = feed(raw(1) + raw(2) + raw(3), chunk: chunk)
            XCTAssertEqual(r.frames, [expected(1), expected(2), expected(3)], "chunk \(chunk)")
        }
    }

    func testRealHeaderFromCamera() {
        // First bytes the 640x480 camera really sends.
        let header = Data([0xDD, 0xCC, 0x01, 0x00, 0x60, 0x09, 0x00, 0x00, 0x00, 0x7F, 0xC2, 0x91]) + Data(repeating: 1, count: 499)
        let pixels = Data(repeating: 9, count: 614_400)
        XCTAssertEqual(feed(header + pixels, chunk: 16384).frames, [.yuyv(pixels, width: 640, height: 480)])
    }

    /// Replays a recording from the camera when ENDOSCOPE_RECORDING points at one.
    func testRecording() throws {
        guard let path = ProcessInfo.processInfo.environment["ENDOSCOPE_RECORDING"] else { throw XCTSkip("No recording") }
        let r = feed(try Data(contentsOf: URL(fileURLWithPath: path)), chunk: 16384)
        print("recording: \(r.frames.count) frames, \(r.dropped) dropped")
        XCTAssertGreaterThan(r.frames.count, 10)
        XCTAssertNotNil(ImageConversion.image(from: r.frames[r.frames.count / 2]))
    }

    func testStartingMidFrameSkipsToNextHeader() {
        XCTAssertEqual(feed(raw(1).suffix(5000) + raw(2), chunk: 4096).frames, [expected(2)])
    }

    func testShortFrameIsDroppedAndNextIsKept() {
        let r = feed(raw(1) + raw(2).dropLast(5120) + raw(3) + raw(4), chunk: 16384)
        XCTAssertEqual(r.frames, [expected(1), expected(3), expected(4)])
        XCTAssertEqual(r.dropped, 1)
    }

    func testShortFrameIsDroppedWhenButtonByteChanges() {
        var pressed = raw(3)
        pressed[7] = 2
        XCTAssertEqual(feed(raw(1) + raw(2).dropLast(5120) + pressed, chunk: 16384).frames.first, expected(1))
        XCTAssertEqual(feed(raw(2).dropLast(5120) + pressed, chunk: 16384).frames, [expected(3)])
    }

    func testButtonPressIsCountedOnce() {
        var pressed = raw(2)
        pressed[7] = 2
        var assembler = FrameAssembler()
        XCTAssertEqual(assembler.append(raw(1) + pressed + pressed + raw(3)).count, 4)
        XCTAssertEqual(assembler.buttonPresses, 1)
        _ = assembler.append(pressed)
        XCTAssertEqual(assembler.buttonPresses, 2)
    }

    func testJPEGPacketsAreJoinedByFrameID() {
        func packet(_ id: UInt8, _ body: [UInt8]) -> Data {
            Data([0xAA, 0xBB, 7, UInt8(body.count + 7), 0, id, 0, 0, 0, 0, 0, 0] + body)
        }
        let r = feed(packet(1, [0xFF, 0xD8, 1]) + packet(1, [2, 0xFF, 0xD9]) + packet(2, [0xFF, 0xD8, 3]), chunk: 7)
        XCTAssertEqual(r.frames, [.jpeg(Data([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]))])
    }

    func testColourConversion() throws {
        func pixel(_ yuyv: [UInt8]) throws -> [Int] {
            let data = Data((0..<8).flatMap { _ in yuyv })
            let image = try XCTUnwrap(ImageConversion.image(from: .yuyv(data, width: 4, height: 4)))
            return [UInt8](try XCTUnwrap(image.dataProvider?.data) as Data)[1...3].map(Int.init)
        }
        for v in try pixel([255, 128, 255, 128]) { XCTAssertGreaterThan(v, 252) }
        for v in try pixel([0, 128, 0, 128]) { XCTAssertLessThan(v, 3) }
        let red = try pixel([76, 85, 76, 255])
        XCTAssertGreaterThan(red[0], 245); XCTAssertLessThan(red[1], 10); XCTAssertLessThan(red[2], 10)
    }

    func testRotationSwapsSidesAndTurnsClockwise() throws {
        // Left half black, right half white: a clockwise turn puts white at the bottom.
        let row: [UInt8] = [0, 128, 0, 128, 255, 128, 255, 128]
        let image = try XCTUnwrap(ImageConversion.image(from: .yuyv(Data(row + row), width: 4, height: 2)))
        let turned = try XCTUnwrap(ImageConversion.oriented(image, quarterTurns: 1, mirrored: false))
        XCTAssertEqual([turned.width, turned.height], [2, 4])
        let bytes = [UInt8](try XCTUnwrap(turned.dataProvider?.data) as Data)
        XCTAssertLessThan(bytes[0], 50)
        XCTAssertGreaterThan(bytes[turned.bytesPerRow * 3], 200)
    }
}
