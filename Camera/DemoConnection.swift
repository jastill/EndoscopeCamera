#if DEBUG
import Foundation

/// A moving test pattern in the camera's own format, for the simulator. Launch with `-demo`.
final class DemoConnection: CameraConnection {
    var onState: ((ConnectionState) -> Void)?
    var onData: ((Data) -> Void)?
    var onLog: ((String) -> Void)?
    private var timer: DispatchSourceTimer?
    private var tick = 0

    func start() {
        onState?(.streaming)
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "endoscope.demo"))
        timer.schedule(deadline: .now(), repeating: 1.0 / 15)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.tick += 4
            self.onData?(Self.frame(offset: self.tick))
        }
        timer.resume()
        self.timer = timer
    }

    func stop() { timer?.cancel(); timer = nil }

    static func frame(offset: Int, width: Int = 640, height: Int = 480) -> Data {
        let length = width * height * 2
        var data = Data([0xDD, 0xCC, 1, UInt8(length & 255), UInt8(length >> 8 & 255), UInt8(length >> 16), 0, 0])
        data.append(Data(count: FrameAssembler.rawHeaderLength - 8))
        var pixels = [UInt8](repeating: 128, count: length)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 2
                pixels[i] = UInt8((x + y + offset) / 2 & 0x7F) + 60
                pixels[i + 1] = x % 2 == 0 ? UInt8(90 + y / 8) : UInt8(100 + x / 8)
            }
        }
        data.append(contentsOf: pixels)
        return data
    }
}
#endif
