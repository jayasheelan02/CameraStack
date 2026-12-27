import AVFoundation
import CoreImage
import Photos
import UIKit

@MainActor
final class CameraManager: NSObject, ObservableObject {
    @Published var isAuthorized = false
    @Published var isCapturing = false
    @Published var statusText = "Camera ready"
    @Published var originalImage: UIImage?
    @Published var stackedImage: UIImage?
    @Published var enhancedImage: UIImage?

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.camerastack.session")
    private var captureCompletion: ((UIImage?) -> Void)?
    private let ciContext = CIContext()

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    self?.isAuthorized = granted
                    if granted {
                        self?.configureSession()
                    } else {
                        self?.statusText = "Camera permission denied"
                    }
                }
            }
        default:
            isAuthorized = false
            statusText = "Camera permission denied. Enable it in Settings."
        }
    }

    private func configureSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input),
                  self.session.canAddOutput(self.photoOutput) else {
                self.session.commitConfiguration()
                Task { @MainActor in self.statusText = "Back camera not available" }
                return
            }

            self.session.addInput(input)
            self.session.addOutput(self.photoOutput)
            self.photoOutput.maxPhotoQualityPrioritization = .quality
            self.session.commitConfiguration()

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func captureStack(frameCount: Int = 8) {
        guard !isCapturing else { return }
        isCapturing = true
        originalImage = nil
        stackedImage = nil
        enhancedImage = nil
        statusText = "Capturing \(frameCount) photos..."

        captureFrames(remaining: frameCount, collected: []) { [weak self] frames in
            guard let self else { return }
            self.isCapturing = false

            guard let first = frames.first else {
                self.statusText = "Capture failed. Try again."
                return
            }

            self.originalImage = first
            let stacked = self.merge(frames: frames) ?? first
            self.stackedImage = stacked
            self.enhancedImage = self.enhance(stacked)
            self.statusText = "Done: \(frames.count) photos merged"
        }
    }

    private func captureFrames(remaining: Int, collected: [UIImage], completion: @escaping ([UIImage]) -> Void) {
        guard remaining > 0 else {
            completion(collected)
            return
        }

        captureSingle { [weak self] image in
            guard let self else {
                completion(collected)
                return
            }
            var next = collected
            if let image {
                next.append(image)
            }
            self.statusText = "Captured \(next.count) photos..."
            self.captureFrames(remaining: remaining - 1, collected: next, completion: completion)
        }
    }

    private func captureSingle(completion: @escaping (UIImage?) -> Void) {
        captureCompletion = completion
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = .quality
        if photoOutput.supportedFlashModes.contains(.off) {
            settings.flashMode = .off
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    private func merge(frames: [UIImage]) -> UIImage? {
        guard let first = frames.first else { return nil }
        let size = first.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = first.scale

        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for (index, frame) in frames.enumerated() {
                let alpha = CGFloat(1.0 / Double(index + 1))
                frame.draw(in: CGRect(origin: .zero, size: size), blendMode: .normal, alpha: alpha)
            }
        }
    }

    func enhance(_ image: UIImage, strength: Double = 0.65) -> UIImage? {
        guard let cgImage = image.cgImage else { return image }
        var ciImage = CIImage(cgImage: cgImage)

        if let noise = CIFilter(name: "CINoiseReduction") {
            noise.setValue(ciImage, forKey: kCIInputImageKey)
            noise.setValue(0.02 + strength * 0.03, forKey: "inputNoiseLevel")
            noise.setValue(0.35 + strength * 0.25, forKey: "inputSharpness")
            ciImage = noise.outputImage ?? ciImage
        }

        if let color = CIFilter(name: "CIColorControls") {
            color.setValue(ciImage, forKey: kCIInputImageKey)
            color.setValue(1.0 + strength * 0.12, forKey: kCIInputContrastKey)
            color.setValue(1.0 + strength * 0.18, forKey: kCIInputSaturationKey)
            color.setValue(strength * 0.03, forKey: kCIInputBrightnessKey)
            ciImage = color.outputImage ?? ciImage
        }

        if let sharpen = CIFilter(name: "CISharpenLuminance") {
            sharpen.setValue(ciImage, forKey: kCIInputImageKey)
            sharpen.setValue(0.25 + strength * 0.45, forKey: kCIInputSharpnessKey)
            ciImage = sharpen.outputImage ?? ciImage
        }

        guard let output = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            return image
        }
        return UIImage(cgImage: output, scale: image.scale, orientation: image.imageOrientation)
    }

    func applyEnhanceStrength(_ strength: Double) {
        guard let stackedImage else { return }
        enhancedImage = enhance(stackedImage, strength: strength)
    }

    func save(_ image: UIImage?) {
        guard let image else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in self?.statusText = "Photos permission denied" }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                Task { @MainActor in
                    self?.statusText = success ? "Saved to Photos" : "Save failed"
                }
            }
        }
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput,
                                 didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        let image: UIImage?
        if let data = photo.fileDataRepresentation() {
            image = UIImage(data: data)
        } else {
            image = nil
        }

        Task { @MainActor in
            let completion = self.captureCompletion
            self.captureCompletion = nil
            completion?(image)
        }
    }
}
