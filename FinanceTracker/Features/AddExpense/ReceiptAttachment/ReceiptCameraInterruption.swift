import AVFoundation

enum ReceiptCameraInterruption: Equatable {
    case multitasking
    case inUseByAnotherApp
    case systemPressure
    case other
    case failed

    nonisolated init(reason: AVCaptureSession.InterruptionReason?) {
        switch reason {
        case .videoDeviceNotAvailableWithMultipleForegroundApps: self = .multitasking
        case .videoDeviceInUseByAnotherClient: self = .inUseByAnotherApp
        case .videoDeviceNotAvailableDueToSystemPressure: self = .systemPressure
        default: self = .other
        }
    }

    var message: LocalizedStringResource {
        switch self {
        case .multitasking: "Camera unavailable while multitasking. Make Syl full screen to take a photo."
        case .inUseByAnotherApp: "Another app is using the camera."
        case .systemPressure: "The camera is paused while your device cools down."
        case .other: "The camera is unavailable right now."
        case .failed: "The camera stopped unexpectedly. Go back and try again."
        }
    }
}

@Observable
final class ReceiptCameraInterruptionState {
    var current: ReceiptCameraInterruption?

    nonisolated init() {}
}
