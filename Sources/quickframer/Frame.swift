import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// White frame around the photo at full resolution, with camera / lens / exposure text under it.
/// All sizes are fractions of the photo's short side.
enum Frame {
    static let border = 0.035, bottom = 0.12, titleSize = 0.023, detailSize = 0.020, lineGap = 0.012
    static let titleFont = "HelveticaNeue-Medium", detailFont = "HelveticaNeue"
    static let titleColor = CGColor(gray: 30 / 255, alpha: 1), detailColor = CGColor(gray: 115 / 255, alpha: 1)
    static let quality = 0.95

    struct Failure: LocalizedError {
        let url: URL, reason: String
        var errorDescription: String? { "\(url.lastPathComponent): \(reason)" }
    }

    /// Frames `source` and writes a JPEG to `target`. Returns the caption that was printed.
    @discardableResult
    static func make(_ source: URL, to target: URL, fields: [Field]) throws -> String {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let pw = props[kCGImagePropertyPixelWidth] as? Int, let ph = props[kCGImagePropertyPixelHeight] as? Int
        else { throw Failure(url: source, reason: "not a readable image") }

        // Full-size decode with the EXIF orientation applied.
        let decode: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(pw, ph),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let photo = CGImageSourceCreateThumbnailAtIndex(src, 0, decode as CFDictionary) else {
            throw Failure(url: source, reason: "could not decode")
        }

        let (title, details) = Exif.lookup(source).lines(fields)
        let w = photo.width, h = photo.height, short = Double(min(w, h))
        let b = Int((short * border).rounded()), bot = Int((short * bottom).rounded())
        let cw = w + 2 * b, ch = h + b + bot

        var space = photo.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if space.model != .rgb { space = CGColorSpace(name: CGColorSpace.sRGB)! }
        guard let ctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure(url: source, reason: "out of memory") }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: cw, height: ch))
        ctx.interpolationQuality = .none
        ctx.draw(photo, in: CGRect(x: b, y: bot, width: w, height: h))  // CG origin is bottom-left

        // Caption block: right-aligned to the photo's right edge, centred in the bottom band.
        var lines: [(String, CTFont, CGColor)] = []
        if !title.isEmpty { lines.append((title, CTFontCreateWithName(titleFont as CFString, (short * titleSize).rounded(), nil), titleColor)) }
        if !details.isEmpty { lines.append((details, CTFontCreateWithName(detailFont as CFString, (short * detailSize).rounded(), nil), detailColor)) }
        if !lines.isEmpty {
            let gap = (short * lineGap).rounded()
            let block = lines.map { CTFontGetSize($0.1) }.reduce(0, +) + gap * Double(lines.count - 1)
            var top = Double(h + b) + ((Double(bot) - block) / 2).rounded(.down)  // from the canvas top
            let right = Double(b + w)
            for (text, font, color) in lines {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ]))
                let width = CTLineGetTypographicBounds(line, nil, nil, nil)
                let baseline = top + CTFontGetAscent(font)  // `top` is where the ascender sits, like PIL's anchor "ra"
                ctx.textPosition = CGPoint(x: right - width, y: Double(ch) - baseline)
                CTLineDraw(line, ctx)
                top += CTFontGetSize(font) + gap
            }
        }
        guard let framed = ctx.makeImage() else { throw Failure(url: source, reason: "render failed") }

        // Keep EXIF / XMP / GPS, but the pixels are now upright and a different size.
        let meta = CGImageSourceCopyMetadataAtIndex(src, 0, nil).flatMap { CGImageMetadataCreateMutableCopy($0) }
            ?? CGImageMetadataCreateMutable()
        _ = CGImageMetadataSetValueMatchingImageProperty(meta, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, 1 as CFNumber)
        _ = CGImageMetadataSetValueMatchingImageProperty(meta, kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelXDimension, cw as CFNumber)
        _ = CGImageMetadataSetValueMatchingImageProperty(meta, kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelYDimension, ch as CFNumber)

        guard let dest = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure(url: target, reason: "cannot write here")
        }
        var options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let dx = props[kCGImagePropertyDPIWidth], let dy = props[kCGImagePropertyDPIHeight] {
            options[kCGImagePropertyDPIWidth] = dx
            options[kCGImagePropertyDPIHeight] = dy
        }
        CGImageDestinationAddImageAndMetadata(dest, framed, meta, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure(url: target, reason: "write failed") }
        return [title, details].filter { !$0.isEmpty }.joined(separator: " / ")
    }
}
