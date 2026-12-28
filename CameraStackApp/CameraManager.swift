import AVFoundation
import CoreImage
import Photos
import UIKit
import Vision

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
    nonisolated private let ciContext = CIContext()
    private var captureDevice: AVCaptureDevice?
    nonisolated private let aiEnhancer = AIEnhancer()
    private var aiEnhancedImage: UIImage?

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

            self.captureDevice = device
            self.session.addInput(input)
            self.session.addOutput(self.photoOutput)
            self.photoOutput.maxPhotoQualityPrioritization = .quality
            self.session.commitConfiguration()

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func setZoom(_ factor: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let device = self?.captureDevice else { return }
            do {
                try device.lockForConfiguration()
                let maximum = min(device.activeFormat.videoMaxZoomFactor, 5)
                device.videoZoomFactor = min(max(factor, 1), maximum)
                device.unlockForConfiguration()
            } catch {
                return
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

            guard let first = frames.first else {
                self.isCapturing = false
                self.statusText = "Capture failed. Try again."
                return
            }

            self.originalImage = self.normalizeOrientation(first)
            self.statusText = "Aligning \(frames.count) frames..."

            Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else { return }
                let stacked = self.merge(frames: frames) ?? self.normalizeOrientation(first)

                await MainActor.run {
                    self.stackedImage = stacked
                    self.enhancedImage = self.enhance(stacked)
                    self.statusText = "AI enhancing on device..."
                }

                let aiImage = self.aiEnhancer.enhance(stacked)

                await MainActor.run {
                    self.aiEnhancedImage = aiImage
                    if let aiImage {
                        self.enhancedImage = self.blend(aiImage, over: stacked, alpha: 0.72)
                        self.statusText = "Done: \(frames.count) photos aligned + AI enhanced"
                    } else {
                        self.statusText = "Done: \(frames.count) photos aligned"
                    }
                    self.isCapturing = false
                }
            }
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

    nonisolated private func merge(frames: [UIImage]) -> UIImage? {
        let normalized = frames.map(normalizeOrientation)
        guard let first = normalized.first else { return nil }
        let size = first.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        // Align every frame to the first frame before blending. Without this,
        // even a small hand shake creates a visible double image.
        let alignedFrames: [(image: UIImage, offset: CGPoint)] = normalized.enumerated().compactMap { index, frame in
            if index == 0 {
                return (frame, .zero)
            }
            guard let offset = alignmentOffset(reference: first, target: frame) else {
                return nil
            }
            // Reject frames that moved too far to align cleanly.
            guard abs(offset.x) < size.width * 0.04,
                  abs(offset.y) < size.height * 0.04 else {
                return nil
            }
            return (frame, offset)
        }

        let usable = alignedFrames.isEmpty ? [(first, CGPoint.zero)] : alignedFrames
        let merged = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for (index, item) in usable.enumerated() {
                let alpha = CGFloat(1.0 / Double(index + 1))
                let rect = CGRect(origin: item.offset, size: size)
                item.image.draw(in: rect, blendMode: .normal, alpha: alpha)
            }
        }

        // Crop the borders where aligned frames may not overlap.
        let cropX = size.width * 0.035
        let cropY = size.height * 0.035
        let cropRect = CGRect(
            x: cropX,
            y: cropY,
            width: size.width - (cropX * 2),
            height: size.height - (cropY * 2)
        )
        if let cgImage = merged.cgImage?.cropping(to: cropRect) {
            return UIImage(cgImage: cgImage)
        }
        return merged
    }

    nonisolated private func normalizeOrientation(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    nonisolated private func alignmentOffset(reference: UIImage, target: UIImage) -> CGPoint? {
        guard let referenceCG = reference.cgImage,
              let targetCG = target.cgImage else {
            return nil
        }

        // Registration is much faster on a downscaled copy. Scale the
        // resulting translation back to full-resolution points.
        let maxDimension: CGFloat = 1024
        let scale = min(1, maxDimension / max(reference.size.width, reference.size.height))
        guard let smallReference = downscale(reference, scale: scale)?.cgImage,
              let smallTarget = downscale(target, scale: scale)?.cgImage else {
            return nil
        }
        _ = referenceCG
        _ = targetCG

        let request = VNTranslationalImageRegistrationRequest(targetedCGImage: smallTarget, options: [:])
        let handler = VNImageRequestHandler(cgImage: smallReference, options: [:])

        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        guard let observation = request.results?.first as? VNImageTranslationAlignmentObservation else {
            return nil
        }

        let transform = observation.alignmentTransform
        // Vision uses a bottom-left origin; UIKit drawing uses top-left,
        // so the vertical translation must be inverted.
        return CGPoint(x: transform.tx / scale, y: -transform.ty / scale)
    }

    nonisolated private func downscale(_ image: UIImage, scale: CGFloat) -> UIImage? {
        guard scale < 1 else { return image }
        let size = CGSize(width: image.size.width * scale,
                          height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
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
        if let aiEnhancedImage {
            enhancedImage = blend(aiEnhancedImage, over: stackedImage, alpha: CGFloat(strength))
        } else {
            enhancedImage = enhance(stackedImage, strength: strength)
        }
    }

    nonisolated private func blend(_ top: UIImage, over base: UIImage, alpha: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: top.size, format: format).image { _ in
            base.draw(in: CGRect(origin: .zero, size: top.size))
            top.draw(
                in: CGRect(origin: .zero, size: top.size),
                blendMode: .normal,
                alpha: min(max(alpha, 0), 1)
            )
        }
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
