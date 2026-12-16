import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// A local, looping animation. Every CGImage shares one crop so movement is preserved.
struct UserSprite {
    let frames: [CGImage]
    let durations: [Double]
    private let ends: [Double]
    private let period: Double

    private enum ImportError: LocalizedError {
        case invalid, large, transparent
        var errorDescription: String? {
            switch self {
            case .invalid: return "无法读取这张图片。请选择本地 PNG、GIF、JPEG 或 WebP 文件。"
            case .large: return "图片过大或动画过长。请缩小图片或缩短动画后重试（最多 32 MB、240 帧）。"
            case .transparent: return "图片完全透明，请换一张有可见内容的图片。"
            }
        }
    }

    init(url: URL) throws {
        guard url.isFileURL else { throw ImportError.invalid }
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard info.isRegularFile == true, let bytes = info.fileSize, bytes > 0 else {
            throw ImportError.invalid
        }
        guard bytes <= 32 * 1_024 * 1_024 else { throw ImportError.large }
        let uncached = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithURL(url as CFURL, uncached),
              let uti = CGImageSourceGetType(src),
              let type = UTType(uti as String),
              [UTType.png, .gif, .jpeg, .webP].contains(type) else {
            throw ImportError.invalid
        }
        let count = CGImageSourceGetCount(src)
        guard count > 0 else { throw ImportError.invalid }
        guard count <= 240 else { throw ImportError.large }
        // Limit retained RGBA buffers to ~40 MiB even for long animations.
        let edge = min(256, Int(sqrt(Double(10 * 1_024 * 1_024) / Double(count))))
        let options: CFDictionary = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: edge,
            kCGImageSourceShouldCache: false
        ] as CFDictionary
        var images: [CGImage] = [], delays: [Double] = [], times: [Double] = []
        var total = 0.0, visible = CGRect.null, pixels = 0
        for index in 0..<count {
            try autoreleasepool {
                guard let meta = CGImageSourceCopyPropertiesAtIndex(src, index, uncached) as? [CFString: Any],
                      let width = (meta[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
                      let height = (meta[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
                      width > 0, height > 0 else { throw ImportError.invalid }
                guard width <= 16_384, height <= 16_384, width * height <= 50_000_000 else {
                    throw ImportError.large
                }
                pixels += width * height
                guard pixels <= 160_000_000 else { throw ImportError.large }
                guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, index, options),
                      thumb.width <= edge, thumb.height <= edge else { throw ImportError.invalid }
                if let first = images.first, first.width != thumb.width || first.height != thumb.height {
                    throw ImportError.invalid
                }
                let (image, bounds) = try Self.render(thumb)
                visible = visible.union(bounds)
                images.append(image)
                let delay = Self.delay(meta)
                delays.append(delay)
                total += delay
                times.append(total)
            }
        }
        guard !visible.isNull else { throw ImportError.transparent }
        frames = try images.map {
            guard let cropped = $0.cropping(to: visible) else { throw ImportError.invalid }
            return cropped
        }
        durations = delays
        ends = times
        period = total
    }

    func image(at seconds: Double) -> CGImage {
        guard frames.count > 1, seconds.isFinite else { return frames[0] }
        var t = seconds.truncatingRemainder(dividingBy: period)
        if t < 0 { t += period }
        var lo = 0, hi = ends.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if ends[mid] <= t { lo = mid + 1 } else { hi = mid }
        }
        return frames[lo]
    }

    private static func delay(_ meta: [CFString: Any]) -> Double {
        for (dict, unclamped, normal) in [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime)
        ] {
            if let values = meta[dict] as? [CFString: Any],
               let value = (values[unclamped] ?? values[normal]) as? NSNumber,
               value.doubleValue.isFinite, value.doubleValue > 0 {
                return value.doubleValue
            }
        }
        return 0.1
    }

    private static func render(_ input: CGImage) throws -> (CGImage, CGRect) {
        let w = input.width, h = input.height
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space, bitmapInfo: format),
              let data = context.data else { throw ImportError.invalid }
        context.setBlendMode(.copy)
        context.draw(input, in: CGRect(x: 0, y: 0, width: w, height: h))
        let rgba = data.assumingMemoryBound(to: UInt8.self)
        var left = w, right = -1, top = h, bottom = -1
        for y in 0..<h {
            for x in 0..<w where rgba[(y * w + x) * 4 + 3] > 0 {
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = y
            }
        }
        guard let output = context.makeImage() else { throw ImportError.invalid }
        let area = right < 0 ? CGRect.null : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        return (output, area)
    }
}
