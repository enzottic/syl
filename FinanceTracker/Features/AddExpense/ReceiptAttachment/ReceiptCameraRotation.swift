import AVFoundation

/// The preview follows the interface, but the captured photo follows gravity.
final class ReceiptCameraRotation {
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?

    var captureAngle: CGFloat? { coordinator?.videoRotationAngleForHorizonLevelCapture }

    /// Attach only after the layer has a window to supply its interface orientation.
    func attach(to layer: AVCaptureVideoPreviewLayer) {
        guard layer !== previewLayer,
              let device = layer.connection?.inputPorts.lazy
                  .compactMap({ ($0.input as? AVCaptureDeviceInput)?.device }).first
        else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        self.coordinator = coordinator
        previewLayer = layer
        applyPreviewAngle(coordinator.videoRotationAngleForHorizonLevelPreview)
        // KVO isn't guaranteed to arrive on the main thread.
        observation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview,
                                          options: .new) { @Sendable [weak self] _, change in
            guard let angle = change.newValue else { return }
            DispatchQueue.main.async { self?.applyPreviewAngle(angle) }
        }
    }

    private func applyPreviewAngle(_ angle: CGFloat) {
        guard let connection = previewLayer?.connection,
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }
}
