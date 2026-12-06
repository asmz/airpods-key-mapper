import AppKit
import ApplicationServices
import AVFoundation
import CoreGraphics
import KeyMapperApp

/// Accessibility (required to send key events) and microphone (optional) permissions.
@MainActor
public final class SystemPermissions: PermissionService {
    public init() {}

    public var accessibilityGranted: Bool { CGPreflightPostEventAccess() || AXIsProcessTrusted() }

    public func requestAccessibility() {
        _ = CGRequestPostEventAccess()
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    public var microphonePermission: MicrophonePermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        default: return .undetermined
        }
    }

    public func requestMicrophone(completion: @escaping @MainActor () -> Void) {
        let done = UncheckedSendable(completion)
        AVAudioApplication.requestRecordPermission { _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { done.value() } }
        }
    }

    public func openMicrophoneSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }
}

/// Carries a main-actor closure through a callback that macOS may invoke on another thread.
/// The closure is only ever called on the main actor.
private struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
