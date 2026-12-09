import Foundation

/// Where a remote command sent to the Now Playing app came from.
public enum RemoteCommandSource: Equatable, Sendable {
    /// An AirPods press, sent by bluetoothd.
    case airPods
    /// Sent by macOS itself, such as pause when an AirPod is taken out of an ear and play when it is put back.
    case macOS
    /// Sent by another process, such as the media keys or Control Center (rcd).
    case other(String)

    /// Reads the source from a command's sender ID.
    ///
    /// Commands from a process carry a sender ID such as
    /// "SenderDevice = <Mac>, SenderBundleIdentifier = <com.apple.bluetoothd>, SenderPID = <417>";
    /// the ones macOS sends on its own carry none (nil). The format is not documented, so a sender ID
    /// without a recognizable bundle identifier is treated as an AirPods press.
    public init(senderID: String?) {
        guard let senderID else { self = .macOS; return }
        guard let range = senderID.range(of: #"SenderBundleIdentifier = <[^>]*>"#, options: .regularExpression) else {
            self = .airPods
            return
        }
        let bundleID = String(senderID[range].dropFirst("SenderBundleIdentifier = <".count).dropLast())
        self = bundleID == "com.apple.bluetoothd" ? .airPods : .other(bundleID)
    }
}
