import CoreML
import UIKit

/// On-device Real-ESRGAN General x4v3 enhancement.
/// Model license: BSD-3-Clause. The model is downloaded during the
/// GitHub Actions build and bundled into the app; no cloud upload is used.
final class AIEnhancer {
    private var model: MLModel?

    private func loadModel() -> MLModel? {
        if let model {
            return model
        }
        guard let url = Bundle.main.url(
            forResource: "RealESRGANGeneralX4v3",
            withExtension: "mlmodelc"
        ) else {
            return nil
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        model = try? MLModel(contentsOf: url, configuration: configuration)
        return model
    }

    func enhance(_ image: UIImage) -> UIImage? {
        guard let model = loadModel() else { return nil }

        // Keep the first AI version responsive on iPad/iPhone. The model
        // upscales 4x, then the result is reduced to a practical photo size.
        let input = resize(image, maxDimension: 768)
        let tileSize = 256
        let overlap = 32
        let step = tileSize - overlap
        let width = Int(input.size.width.rounded())
        let height = Int(input.size.height.rounded())
        guard width > 0, height > 0 else { return nil }

        let outputScale = 4
        let outputSize = CGSize(width: width * outputScale,
                                height: height * outputScale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let stitched = UIGraphicsImageRenderer(size: outputSize, format: format).image { _ in
            var y = 0
            while y < height {
                var x = 0
                while x < width {
                    let tileRect = CGRect(
                        x: x,
                        y: y,
                        width: min(tileSize, width - x),
                        height: min(tileSize, height - y)
                    )
                    if let tile = crop(input, rect: tileRect),
                       let enhancedTile = runModel(model, tile: tile, tileSize: tileSize) {
                        let destination = CGRect(
                            x: CGFloat(x * outputScale),
                            y: CGFloat(y * outputScale),
                            width: tileRect.width * CGFloat(outputScale),
                            height: tileRect.height * CGFloat(outputScale)
                        )
                        enhancedTile.draw(in: destination)
                    }
                    if x + tileSize >= width { break }
                    x += step
                }
                if y + tileSize >= height { break }
                y += step
            }
        }

        return resize(stitched, maxDimension: 2048)
    }

    private func runModel(_ model: MLModel, tile: UIImage, tileSize: Int) -> UIImage? {
        let square = resizeToSquare(tile, size: tileSize)
        guard let inputArray = multiArray(from: square, size: tileSize),
              let provider = try? MLDictionaryFeatureProvider(dictionary: [
                "image": MLFeatureValue(multiArray: inputArray)
              ]),
              let prediction = try? model.prediction(from: provider),
              let outputArray = prediction.featureValue(for: "output")?.multiArrayValue else {
            return nil
        }
        return image(from: outputArray, size: tileSize * 4)
    }

    private func multiArray(from image: UIImage, size: Int) -> MLMultiArray? {
        guard let cgImage = image.cgImage,
              let array = try? MLMultiArray(
                shape: [1, 3, NSNumber(value: size), NSNumber(value: size)],
                dataType: .float32
              ) else {
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let context = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        let plane = size * size
        for index in 0..<plane {
            let pixel = index * 4
            array[index] = NSNumber(value: Float(pixels[pixel]) / 255)
            array[plane + index] = NSNumber(value: Float(pixels[pixel + 1]) / 255)
            array[(plane * 2) + index] = NSNumber(value: Float(pixels[pixel + 2]) / 255)
        }
        return array
    }

    private func image(from array: MLMultiArray, size: Int) -> UIImage? {
        let plane = size * size
        var pixels = [UInt8](repeating: 255, count: plane * 4)
        for index in 0..<plane {
            let pixel = index * 4
            pixels[pixel] = byte(array[index].floatValue)
            pixels[pixel + 1] = byte(array[plane + index].floatValue)
            pixels[pixel + 2] = byte(array[(plane * 2) + index].floatValue)
            pixels[pixel + 3] = 255
        }

        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cgImage = CGImage(
                width: size,
                height: size,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: size * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private func byte(_ value: Float) -> UInt8 {
        UInt8(max(0, min(255, (value * 255).rounded())))
    }

    private func crop(_ image: UIImage, rect: CGRect) -> UIImage? {
        guard let cgImage = image.cgImage?.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func resizeToSquare(_ image: UIImage, size: Int) -> UIImage {
        let target = CGSize(width: size, height: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    private func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: image.size.width * scale,
                            height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
