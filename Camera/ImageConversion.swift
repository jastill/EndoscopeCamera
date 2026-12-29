import Accelerate
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum ImageConversion {
    private static let yuvToRGB: vImage_YpCbCrToARGB? = {
        // The camera uses the full 0...255 range.
        var range = vImage_YpCbCrPixelRange(Yp_bias: 0, CbCr_bias: 128, YpRangeMax: 255, CbCrRangeMax: 255,
                                            YpMax: 255, YpMin: 0, CbCrMax: 255, CbCrMin: 0)
        var info = vImage_YpCbCrToARGB()
        let error = vImageConvert_YpCbCrToARGB_GenerateConversion(
            kvImage_YpCbCrToARGBMatrix_ITU_R_601_4!, &range, &info,
            kvImage422YpCbYpCr8, kvImageARGB8888, vImage_Flags(kvImageNoFlags))
        return error == kvImageNoError ? info : nil
    }()

    static func image(from frame: CameraFrame) -> CGImage? {
        switch frame {
        case .jpeg(let data):
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        case .yuyv(let data, let width, let height):
            return image(yuyv: data, width: width, height: height)
        }
    }

    private static func image(yuyv: Data, width: Int, height: Int) -> CGImage? {
        guard var info = yuvToRGB, yuyv.count >= width * height * 2 else { return nil }
        let rowBytes = width * 4
        var rgb = Data(count: rowBytes * height)
        let error: vImage_Error = yuyv.withUnsafeBytes { src in
            rgb.withUnsafeMutableBytes { dst in
                var from = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: src.baseAddress!),
                                         height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 2)
                var to = vImage_Buffer(data: dst.baseAddress!,
                                       height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
                return vImageConvert_422YpCbYpCr8ToARGB8888(&from, &to, &info, nil, 255, vImage_Flags(kvImageNoFlags))
            }
        }
        guard error == kvImageNoError, let provider = CGDataProvider(data: rgb as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Applies the on-screen orientation: mirror first, then clockwise quarter turns.
    static func oriented(_ image: CGImage, quarterTurns: Int, mirrored: Bool) -> CGImage? {
        let turns = ((quarterTurns % 4) + 4) % 4
        if turns == 0 && !mirrored { return image }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let size = turns % 2 == 0 ? CGSize(width: w, height: h) : CGSize(width: h, height: w)
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: -CGFloat(turns) * .pi / 2)
        if mirrored { context.scaleBy(x: -1, y: 1) }
        context.draw(image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        return context.makeImage()
    }

    static func jpegData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
