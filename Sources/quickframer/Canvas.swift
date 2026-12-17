import CoreGraphics
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A 16:9 drawing surface laid out in 1280x720 design units with a top-left origin.
final class Canvas {
    static let designW: CGFloat = 1280
    static let designH: CGFloat = 720

    let ctx: CGContext
    let pixelWidth: Int
    let pixelHeight: Int
    let scale: CGFloat
    var W: CGFloat { Canvas.designW }
    var H: CGFloat { Canvas.designH }

    init(width: Int) {
        pixelWidth = width
        pixelHeight = Int((CGFloat(width) * 9 / 16).rounded())
        scale = CGFloat(width) / Canvas.designW
        ctx = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.setShouldAntialias(true)
        // Top-left origin in design units.
        ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
        ctx.scaleBy(x: scale, y: -scale)
    }

    // MARK: fills

    func fill(_ rect: CGRect, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fill(rect)
    }

    func roundRect(_ rect: CGRect, radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
    }

    func polygon(_ pts: [CGPoint], _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addLines(between: pts)
        ctx.closePath()
        ctx.fillPath()
    }

    /// Linear black gradient: alpha a0 at p0 to a1 at p1.
    func shade(in rect: CGRect, from p0: CGPoint, to p1: CGPoint, alpha a0: CGFloat, _ a1: CGFloat, color: CGColor = Palette.black) {
        let c0 = color.copy(alpha: a0)!, c1 = color.copy(alpha: a1)!
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [c0, c1] as CFArray, locations: [0, 1])!
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(g, start: p0, end: p1, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Soft drop shadow under a rounded rect.
    func shadow(_ rect: CGRect, radius: CGFloat, blur: CGFloat = 28, alpha: CGFloat = 0.55) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 10 * scale), blur: blur * scale, color: Palette.black.copy(alpha: alpha))
        roundRect(rect, radius: radius, Palette.black)
        ctx.restoreGState()
    }

    // MARK: images

    /// Draws `shot` filling `rect` (aspect fill), keeping its focus point in view.
    /// `zoom` > 1 crops tighter; it is limited so the source is not upscaled past `maxUpscale`.
    func image(_ shot: Shot, in rect: CGRect, zoom: CGFloat = 1, focusBias: CGPoint = CGPoint(x: 0.5, y: 0.45),
               radius: CGFloat = 0, saturation: CGFloat = 1, maxUpscale: CGFloat = 1.6) {
        let iw = shot.width, ih = shot.height
        let pxW = rect.width * scale, pxH = rect.height * scale
        let fillScale = max(pxW / iw, pxH / ih)
        let z = max(1, min(zoom, maxUpscale / fillScale))
        let s = fillScale * z
        let cw = pxW / s, ch = pxH / s // crop size in source pixels
        // Put the focus point at focusBias inside the crop.
        var x0 = shot.focus.x * iw - cw * focusBias.x
        var y0 = shot.focus.y * ih - ch * focusBias.y
        x0 = min(max(x0, 0), iw - cw)
        y0 = min(max(y0, 0), ih - ch)
        // CGImage.cropping uses a top-left origin.
        guard var crop = shot.image.cropping(to: CGRect(x: x0, y: y0, width: cw, height: ch).integral) else { return }
        if saturation != 1, let s = Self.desaturate(crop, saturation) { crop = s }

        ctx.saveGState()
        if radius > 0 {
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.clip()
        } else {
            ctx.clip(to: rect)
        }
        // Undo the flip locally so the image is upright.
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    /// Like `image`, but when a cover crop would keep less than `minKeep` of the source height
    /// (a tall photo in a wide slot), shows the whole photo over a blurred copy of itself instead.
    func imageOrContain(_ shot: Shot, in rect: CGRect, zoom: CGFloat = 1, focusBias: CGPoint = CGPoint(x: 0.5, y: 0.45),
                        minKeep: CGFloat = 0.5) {
        let fillScale = max(rect.width / shot.width, rect.height / shot.height)
        let kept = rect.height / (shot.height * fillScale)
        guard kept < minKeep, let blurred = Self.blurred(shot.image) else {
            image(shot, in: rect, zoom: zoom, focusBias: focusBias)
            return
        }
        let backdrop = Shot(url: shot.url, image: blurred, subject: shot.subject, focus: shot.focus)
        image(backdrop, in: rect, maxUpscale: 100)
        fill(rect, Palette.black.copy(alpha: 0.35)!)
        let h = rect.height
        let w = h * shot.width / shot.height
        // Put the photo so its subject sits at focusBias.x of the slot.
        var x = rect.minX + rect.width * focusBias.x - w * shot.focus.x
        x = min(max(x, rect.minX), rect.maxX - w)
        let slot = CGRect(x: x, y: rect.minY, width: w, height: h)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 40 * scale, color: Palette.black.copy(alpha: 0.6))
        fill(slot, Palette.black)
        ctx.restoreGState()
        image(shot, in: slot)
    }

    static func blurred(_ img: CGImage) -> CGImage? {
        let small = 320.0
        let s = small / Double(max(img.width, img.height))
        let ci = CIImage(cgImage: img).transformed(by: CGAffineTransform(scaleX: s, y: s))
        guard let f = CIFilter(name: "CIGaussianBlur") else { return nil }
        f.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
        f.setValue(10.0, forKey: kCIInputRadiusKey)
        guard let out = f.outputImage?.cropped(to: ci.extent) else { return nil }
        return CIContext().createCGImage(out, from: ci.extent)
    }

    /// Crop zoom that makes the subject fill about `fraction` of a panel of height `panelH`.
    func subjectZoom(_ shot: Shot, panel: CGSize, fraction: CGFloat) -> CGFloat {
        let fillScale = max(panel.width / shot.width, panel.height / shot.height)
        let subjectH = shot.subject.height * shot.height * fillScale
        guard subjectH > 1 else { return 1 }
        return max(1, panel.height * fraction / subjectH)
    }

    static func desaturate(_ img: CGImage, _ amount: CGFloat) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let r = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        ctx.draw(img, in: r)
        ctx.setBlendMode(.saturation)
        ctx.setFillColor(gray: 0.5, alpha: 1 - amount)
        ctx.fill(r)
        return ctx.makeImage()
    }

    // MARK: text

    /// Draws text with an outside stroke. `origin` is the top-left of the block (or top-centre if centred).
    /// Returns the block's height.
    @discardableResult
    func text(_ string: String, at origin: CGPoint, font: CTFont, color: CGColor, stroke: CGFloat = 0,
              strokeColor: CGColor = Palette.black, centered: Bool = false, lineSpacing: CGFloat = 0.02) -> CGFloat {
        let lines = string.components(separatedBy: "\n")
        let size = CTFontGetSize(font)
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
        let lineH = ascent + descent + size * lineSpacing
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.setLineJoin(.round)
        for (i, line) in lines.enumerated() {
            let w = Self.width(line, font: font)
            let x = centered ? origin.x - w / 2 : origin.x
            let baseline = origin.y + ascent + CGFloat(i) * lineH
            if stroke > 0 {
                let attr = NSAttributedString(string: line, attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: font,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: strokeColor,
                    kCTStrokeColorAttributeName as NSAttributedString.Key: strokeColor,
                    // Positive width = stroke only, in percent of font size; doubled because it is centred on the outline.
                    kCTStrokeWidthAttributeName as NSAttributedString.Key: stroke * 2 / size * 100,
                ])
                ctx.textPosition = CGPoint(x: x, y: baseline)
                CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
            }
            let attr = NSAttributedString(string: line, attributes: [
                kCTFontAttributeName as NSAttributedString.Key: font,
                kCTForegroundColorAttributeName as NSAttributedString.Key: color,
            ])
            ctx.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
        }
        ctx.restoreGState()
        return CGFloat(lines.count) * lineH - size * lineSpacing
    }

    static func width(_ s: String, font: CTFont) -> CGFloat {
        let attr = NSAttributedString(string: s, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attr), nil, nil, nil))
    }

    /// Pill label; returns its rect.
    @discardableResult
    func label(_ s: String, at p: CGPoint, size: CGFloat, background: CGColor, color: CGColor = Palette.white) -> CGRect {
        let font = Fonts.heavy(size)
        let w = Self.width(s, font: font)
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
        let r = CGRect(x: p.x, y: p.y, width: w + size * 0.9, height: ascent + descent + size * 0.5)
        roundRect(r, radius: size * 0.32, background)
        text(s, at: CGPoint(x: p.x + size * 0.45, y: p.y + size * 0.25), font: font, color: color)
        return r
    }

    func arrow(from x0: CGFloat, to x1: CGFloat, y: CGFloat, color: CGColor = Palette.yellow, thickness: CGFloat = 26) {
        let head: CGFloat = thickness * 2
        fill(CGRect(x: x0, y: y - thickness / 2, width: x1 - x0 - head * 0.75, height: thickness), color)
        polygon([CGPoint(x: x1 - head, y: y - head * 0.9), CGPoint(x: x1, y: y), CGPoint(x: x1 - head, y: y + head * 0.9)], color)
    }

    // MARK: output

    func writeJPEG(to url: URL, quality: Double = 0.92) throws {
        guard let img = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
}

enum Palette {
    static let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    static let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    static let yellow = CGColor(srgbRed: 1, green: 0.84, blue: 0.25, alpha: 1)
    static let red = CGColor(srgbRed: 0.94, green: 0.27, blue: 0.235, alpha: 1)
    static let ink = CGColor(srgbRed: 0.08, green: 0.08, blue: 0.08, alpha: 1)
    static let dark = CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1)
    static let chip = CGColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 1)
    static let light = CGColor(srgbRed: 0.93, green: 0.93, blue: 0.93, alpha: 1)

    /// Parses "#RRGGBB".
    static func hex(_ s: String) -> CGColor? {
        var h = s.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

enum Fonts {
    /// PostScript names; Apple SD Gothic Neo ships with macOS and covers Korean and Latin.
    static var heavyName = "AppleSDGothicNeo-Heavy"
    static var boldName = "AppleSDGothicNeo-ExtraBold"

    static func heavy(_ size: CGFloat) -> CTFont { CTFontCreateWithName(heavyName as CFString, size, nil) }
    static func bold(_ size: CGFloat) -> CTFont { CTFontCreateWithName(boldName as CFString, size, nil) }

    /// Largest heavy font (<= maxSize) at which every line fits `maxWidth` and the block fits `maxHeight`.
    /// A single long line with spaces is split in two when it would otherwise shrink too far.
    static func fit(_ text: String, maxWidth: CGFloat, maxHeight: CGFloat, maxSize: CGFloat,
                    minSize: CGFloat = 28, bold: Bool = false) -> (String, CTFont) {
        func make(_ s: CGFloat) -> CTFont { bold ? Fonts.bold(s) : Fonts.heavy(s) }
        func size(for t: String) -> CGFloat {
            let lines = t.components(separatedBy: "\n")
            var s = maxSize
            while s > minSize {
                let f = make(s)
                let lineH = CTFontGetAscent(f) + CTFontGetDescent(f)
                let widest = lines.map { Canvas.width($0, font: f) }.max() ?? 0
                if widest <= maxWidth && lineH * CGFloat(lines.count) <= maxHeight { break }
                s -= 2
            }
            return s
        }
        var t = text
        var s = size(for: t)
        if !t.contains("\n"), s < maxSize * 0.7, let split = splitInTwo(t) {
            let s2 = size(for: split)
            if s2 > s { t = split; s = s2 }
        }
        return (t, make(s))
    }

    static func splitInTwo(_ s: String) -> String? {
        let chars = Array(s)
        let spaces = chars.indices.filter { chars[$0] == " " }
        guard let mid = spaces.min(by: { abs($0 - chars.count / 2) < abs($1 - chars.count / 2) }) else { return nil }
        return String(chars[..<mid]) + "\n" + String(chars[(mid + 1)...])
    }
}
