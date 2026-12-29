#if os(macOS)
import Foundation
import IOKit
import IOUSBHost

/// Talks to the camera directly over USB (2ce3:3828, firmware 1.11, `com.ihighsky.dptl`).
/// It isn't a standard webcam, so AVFoundation can't see it.
final class USBConnection: CameraConnection {
    var onState: ((ConnectionState) -> Void)?
    var onData: ((Data) -> Void)?
    var onLog: ((String) -> Void)?

    private enum Request { static let info: UInt8 = 0, start: UInt8 = 1, stop: UInt8 = 2 }
    private static let vendorID = 0x2CE3, productID = 0x3828
    /// Several reads stay queued so the camera never has to wait. With only one it drops data.
    private static let queuedReads = 8, readSize = 65536

    private let queue = DispatchQueue(label: "endoscope.usb")
    private let ioQueue = DispatchQueue(label: "endoscope.usb.io", qos: .userInteractive)
    private var interface: IOUSBHostInterface?
    private var pipe: IOUSBHostPipe?
    private var timer: DispatchSourceTimer?
    /// Only touched on ioQueue. Completions from an older connection are ignored.
    private var generation = 0
    private var lastData = DispatchTime.now()

    func start() {
        queue.async { [self] in
            guard timer == nil else { return }
            onState?(.searching)
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: 1)
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
            disconnect(tellCamera: true)
        }
    }

    private func tick() {
        if interface == nil {
            let service = Self.findVideoInterface()
            guard service != 0 else { onState?(.searching); return }
            connect(service)
        } else if ioQueue.sync(execute: { DispatchTime.now().uptimeNanoseconds - lastData.uptimeNanoseconds }) > 3_000_000_000 {
            onLog?("No data for 3 seconds, reconnecting")
            disconnect(tellCamera: true)
            onState?(.searching)
        }
    }

    private static func findVideoInterface() -> io_service_t {
        let match = IOServiceMatching("IOUSBHostInterface") as NSMutableDictionary
        match["idVendor"] = vendorID
        match["idProduct"] = productID
        match["bInterfaceNumber"] = 1
        match["bConfigurationValue"] = 1
        return IOServiceGetMatchingService(kIOMainPortDefault, match)
    }

    private func connect(_ service: io_service_t) {
        defer { IOObjectRelease(service) }
        onState?(.starting)
        do {
            let interface = try IOUSBHostInterface(__ioService: service, options: [], queue: ioQueue, interestHandler: nil)
            self.interface = interface
            try interface.selectAlternateSetting(1)
            let pipe = try interface.copyPipe(withAddress: 0x82)
            self.pipe = pipe

            let info = NSMutableData(length: 512)!
            let count = try control(interface, type: 0xA0, Request.info, info)
            onLog?("Camera info (\(count) bytes): " + (info as Data).hexPrefix(64))

            let current: Int = ioQueue.sync { generation += 1; lastData = .now(); return generation }
            for _ in 0..<Self.queuedReads { try enqueueRead(pipe, NSMutableData(length: Self.readSize)!, current) }
            _ = try control(interface, type: 0x20, Request.start, NSMutableData(length: 64)!)
            onState?(.streaming)
        } catch {
            onLog?("Connect failed: \(error)")
            disconnect(tellCamera: false)
            onState?(.failed("The camera is connected but can't be opened. Close other apps or browser tabs using it, or unplug it and plug it back in."))
        }
    }

    private func control(_ interface: IOUSBHostInterface, type: UInt8, _ request: UInt8, _ data: NSMutableData?) throws -> Int {
        var transferred = 0
        let setup = IOUSBDeviceRequest(bmRequestType: type, bRequest: request, wValue: 5, wIndex: 0, wLength: UInt16(data?.length ?? 0))
        try interface.__send(setup, data: data, bytesTransferred: &transferred, completionTimeout: 2)
        return transferred
    }

    private func enqueueRead(_ pipe: IOUSBHostPipe, _ buffer: NSMutableData, _ current: Int) throws {
        try pipe.enqueueIORequest(with: buffer, completionTimeout: 0) { [weak self] status, count in
            guard let self, current == self.generation else { return }
            guard status == kIOReturnSuccess else {
                self.generation += 1
                self.queue.async {
                    self.onLog?("Read ended: 0x" + String(UInt32(bitPattern: status), radix: 16))
                    self.disconnect(tellCamera: false)
                    if self.timer != nil { self.onState?(.searching) }
                }
                return
            }
            self.lastData = .now()
            let data = Data(bytes: buffer.bytes, count: count)
            try? self.enqueueRead(pipe, buffer, current)
            self.onData?(data)
        }
    }

    private func disconnect(tellCamera: Bool) {
        ioQueue.sync { generation += 1 }
        if tellCamera, let interface { _ = try? control(interface, type: 0x20, Request.stop, nil) }
        try? pipe?.__abort(with: .synchronous)
        pipe = nil
        interface?.destroy()
        interface = nil
    }
}
#endif
