import Foundation

enum ConnectionState: Equatable {
    case searching, starting, streaming
    case failed(String)
}

/// A way of reaching the camera. Callbacks arrive on a background queue.
protocol CameraConnection: AnyObject {
    var onState: ((ConnectionState) -> Void)? { get set }
    var onData: ((Data) -> Void)? { get set }
    var onLog: ((String) -> Void)? { get set }
    func start()
    /// Blocks until the camera has been told to stop.
    func stop()
}

extension Data {
    func hexPrefix(_ count: Int = 24) -> String { prefix(count).map { String(format: "%02x", $0) }.joined(separator: " ") }
}
