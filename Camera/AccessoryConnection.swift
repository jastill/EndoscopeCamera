#if os(iOS)
import ExternalAccessory
import Foundation

/// Reaches the camera through Apple's accessory system, the only route iOS gives apps to a USB
/// device like this. Once a start message is sent, the camera streams the same frames as over USB.
final class AccessoryConnection: NSObject, CameraConnection, StreamDelegate {
    var onState: ((ConnectionState) -> Void)?
    var onData: ((Data) -> Void)?
    var onLog: ((String) -> Void)?

    private static let protocols = ["com.ihighsky.dptl", "com.useeplus.protocol"]
    /// `cc bb 05`, padded: the camera waits for more bytes if the message is short.
    private static let rawStart: [UInt8] = [0xCC, 0xBB, 0x05] + [UInt8](repeating: 0, count: 61)
    /// The start command of the older JPEG cameras (`com.useeplus.protocol`). Untested here.
    private static let jpegStart: [UInt8] = [0xBB, 0xAA, 0x05, 0, 0]
    private static let startCommands = [rawStart, rawStart, jpegStart]

    // Everything below is used on the main run loop only.
    private var session: EASession?
    private var pendingOutput = Data()
    private var received = 0, loggedChunks = 0
    private var observers: [NSObjectProtocol] = []
    private var lastSeen = Set<Int>()
    private var attempt = 0

    func start() {
        DispatchQueue.main.async { [self] in
            guard observers.isEmpty else { return }
            let center = NotificationCenter.default
            observers = [
                center.addObserver(forName: .EAAccessoryDidConnect, object: nil, queue: .main) { [weak self] _ in self?.connect() },
                center.addObserver(forName: .EAAccessoryDidDisconnect, object: nil, queue: .main) { [weak self] note in
                    guard let self else { return }
                    let gone = note.userInfo?[EAAccessoryKey] as? EAAccessory
                    self.onLog?("Accessory disconnected: \(gone?.name ?? "unknown")")
                    if gone == nil || gone?.connectionID == self.session?.accessory?.connectionID {
                        self.close()
                        self.onState?(.searching)
                    }
                }
            ]
            EAAccessoryManager.shared().registerForLocalNotifications()
            onState?(.searching)
            connect()
        }
    }

    func stop() {
        let work = { [self] in
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            EAAccessoryManager.shared().unregisterForLocalNotifications()
            close()
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.sync(execute: work) }
    }

    private func connect() {
        guard session == nil else { return }
        let accessories = EAAccessoryManager.shared().connectedAccessories
        if accessories.isEmpty { onLog?("No accessories visible to the app") }
        for accessory in accessories {
            onLog?("Accessory: \(accessory.name), \(accessory.manufacturer), model \(accessory.modelNumber), "
                   + "firmware \(accessory.firmwareRevision), protocols \(accessory.protocolStrings)")
            guard let name = Self.protocols.first(where: accessory.protocolStrings.contains) else { continue }
            open(accessory, name)
            return
        }
    }

    private func open(_ accessory: EAAccessory, _ name: String) {
        onState?(.starting)
        guard let session = EASession(accessory: accessory, forProtocol: name) else {
            onLog?("Session refused for \(name)")
            onState?(.failed("The camera is connected but didn't accept the app. Unplug it, close other camera apps and try again."))
            return
        }
        onLog?("Session opened for \(name)")
        self.session = session
        received = 0; loggedChunks = 0
        attempt += 1
        for stream in [session.inputStream, session.outputStream] as [Stream?] {
            stream?.delegate = self
            stream?.schedule(in: .main, forMode: .common)
            stream?.open()
        }
        tryCommand(0, attempt)
    }

    /// Sends a start command, and the next one if no video follows.
    private func tryCommand(_ index: Int, _ current: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (index == 0 ? 0.3 : 1.5)) { [weak self] in
            guard let self, self.session != nil, self.attempt == current, self.received < 4096 else { return }
            guard index < Self.startCommands.count else {
                self.onLog?("No video after all start commands (\(self.received) bytes received)")
                self.onState?(.failed("The camera is connected but isn't sending video. Use Share Log so this can be fixed."))
                return
            }
            self.onLog?("Sending " + Data(Self.startCommands[index]).hexPrefix(8))
            self.pendingOutput.append(contentsOf: Self.startCommands[index])
            self.flush()
            self.tryCommand(index + 1, current)
        }
    }

    func stream(_ stream: Stream, handle event: Stream.Event) {
        switch event {
        case .hasBytesAvailable: read()
        case .hasSpaceAvailable: flush()
        case .errorOccurred: onLog?("Stream error: \(String(describing: stream.streamError))")
        case .endEncountered: onLog?("Stream ended")
        default: break
        }
    }

    private func read() {
        guard let input = session?.inputStream else { return }
        var buffer = [UInt8](repeating: 0, count: 65536)
        while input.hasBytesAvailable {
            let count = input.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return }
            let data = Data(buffer[0..<count])
            if loggedChunks < 5 { onLog?("Received \(count): " + data.hexPrefix(48)); loggedChunks += 1 }
            let before = received
            received += count
            if before < 4096, received >= 4096 { onState?(.streaming) }
            onData?(data)
        }
    }

    private func flush() {
        guard let output = session?.outputStream, !pendingOutput.isEmpty, output.hasSpaceAvailable else { return }
        let written = pendingOutput.withUnsafeBytes { output.write($0.bindMemory(to: UInt8.self).baseAddress!, maxLength: $0.count) }
        if written > 0 { pendingOutput.removeFirst(written) }
    }

    private func close() {
        for stream in [session?.inputStream, session?.outputStream] as [Stream?] {
            stream?.close()
            stream?.remove(from: .main, forMode: .common)
            stream?.delegate = nil
        }
        session = nil
        pendingOutput = Data()
    }
}
#endif
