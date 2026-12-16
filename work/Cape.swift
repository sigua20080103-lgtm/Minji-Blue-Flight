import Foundation
import CoreGraphics
import ImageIO

/// Exports the two pointer roles without opening Mousecape or modifying system settings.
func writeCape(to url: URL, arrow: [CGImage], hand: [CGImage]) throws {
    guard url.isFileURL else { throw CocoaError(.fileWriteUnsupportedScheme) }
    let pointer = try CapeEncoder.cursor(arrow, hotX: 2)
    let pointing = try CapeEncoder.cursor(hand, hotX: 8)
    let cape: [String: Any] = [
        "Version": 2.0, "MinimumVersion": 2.0,
        "CapeName": "Minji · Blue Flight", "CapeVersion": 1.0,
        "Author": "Blue Flight", "Identifier": "local.blueflight.minji.cursor",
        "Cloud": false, "HiDPI": true,
        "Cursors": [
            "com.apple.coregraphics.Arrow": pointer,
            "com.apple.coregraphics.ArrowS": pointer,
            "com.apple.cursor.13": pointing
        ]
    ]
    let data = try PropertyListSerialization.data(fromPropertyList: cape, format: .xml, options: 0)
    try data.write(to: url, options: .atomic)
}

private enum CapeEncoder {
    private static let points = 48
    private static let count = 24

    static func cursor(_ frames: [CGImage], hotX: Double) throws -> [String: Any] {
        guard frames.count == count,
              frames.allSatisfy({ $0.width == points * 4 && $0.height == points * 4 }) else {
            throw CocoaError(.coderInvalidValue)
        }
        let strips = try [1, 2, 4].map { try strip(frames, edge: points * $0) }
        return [
            "FrameCount": count, "FrameDuration": 0.1,
            "HotSpotX": hotX, "HotSpotY": 2.0,
            "PointsWide": Double(points), "PointsHigh": Double(points),
            "Representations": strips
        ]
    }

    private static func strip(_ frames: [CGImage], edge: Int) throws -> Data {
        let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: edge, height: edge * count,
                                      bitsPerComponent: 8, bytesPerRow: edge * 4,
                                      space: space, bitmapInfo: info) else {
            throw CocoaError(.coderInvalidValue)
        }
        context.interpolationQuality = .high
        context.setBlendMode(.copy)
        for (i, frame) in frames.enumerated() {
            // Quartz has its origin at bottom left. Mousecape reads the top row first.
            let y = (count - 1 - i) * edge
            context.draw(frame, in: CGRect(x: 0, y: y, width: edge, height: edge))
        }
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw CocoaError(.coderInvalidValue)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}
