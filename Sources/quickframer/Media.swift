import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Vision

/// One input picture plus where its subject is.
struct Shot {
    let url: URL
    let image: CGImage
    /// Subject box in unit coordinates, origin top-left.
    let subject: CGRect
    /// Point to keep in frame when cropping (unit, top-left), e.g. an animal's face area.
    let focus: CGPoint

    var width: CGFloat { CGFloat(image.width) }
    var height: CGFloat { CGFloat(image.height) }
}

enum MediaError: LocalizedError {
    case unreadable(URL)
    case noFrame(URL)

    var errorDescription: String? {
        switch self {
        case .unreadable(let u): return "Cannot read image or video: \(u.path)"
        case .noFrame(let u): return "Cannot grab a frame from video: \(u.path)"
        }
    }
}

enum Media {
    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "avi", "mkv", "mts", "m2ts", "3gp", "webm"]

    static func load(_ url: URL) async throws -> Shot {
        let image: CGImage
        if videoExtensions.contains(url.pathExtension.lowercased()) {
            image = try await bestVideoFrame(url)
        } else {
            image = try loadImage(url)
        }
        let (subject, focus) = Subject.find(in: image)
        return Shot(url: url, image: image, subject: subject, focus: focus)
    }

    static func loadImage(_ url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw MediaError.unreadable(url) }
        // Apply EXIF orientation and cap the size; thumbnails never need more than ~4K.
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3840,
        ]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            throw MediaError.unreadable(url)
        }
        return img
    }

    /// Samples frames across the clip and keeps the sharpest one with a detectable subject.
    static func bestVideoFrame(_ url: URL) async throws -> CGImage {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw MediaError.noFrame(url) }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 3840, height: 3840)
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)

        var best: (score: Double, image: CGImage)?
        let samples = 16
        for i in 0..<samples {
            let t = duration * (0.05 + 0.9 * Double(i) / Double(samples - 1))
            guard let frame = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)).image else { continue }
            var score = sharpness(frame)
            if Subject.hasAnimalOrFace(frame) { score *= 1.6 }
            if best == nil || score > best!.score { best = (score, frame) }
        }
        guard let b = best else { throw MediaError.noFrame(url) }
        return b.image
    }

    /// Mean absolute neighbour difference on a small grayscale copy: higher means sharper.
    static func sharpness(_ image: CGImage) -> Double {
        let w = 256
        let h = max(1, Int(Double(w) * Double(image.height) / Double(image.width)))
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return 0 }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = 0
        var mean = 0
        for y in 0..<(h - 1) {
            for x in 0..<(w - 1) {
                let p = Int(px[y * w + x])
                sum += abs(p - Int(px[y * w + x + 1])) + abs(p - Int(px[(y + 1) * w + x]))
                mean += p
            }
        }
        let n = Double((w - 1) * (h - 1))
        let brightness = Double(mean) / n / 255
        // Penalise near-black or blown-out frames.
        let exposure = 1 - min(1, abs(brightness - 0.5) * 1.6)
        return Double(sum) / n * (0.4 + 0.6 * exposure)
    }
}

enum Subject {
    /// Returns the subject box and a focus point, both unit coordinates with a top-left origin.
    static func find(in image: CGImage) -> (CGRect, CGPoint) {
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let animals = VNRecognizeAnimalsRequest()
        let faces = VNDetectFaceRectanglesRequest()
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        try? handler.perform([animals, faces, saliency])

        // Vision boxes are bottom-left origin; flip to top-left.
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height) }

        if let a = (animals.results ?? []).max(by: { area($0.boundingBox) < area($1.boundingBox) }) {
            let r = flip(a.boundingBox).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            // An animal box covers the whole body; aim at the head instead.
            if let head = animalHead(handler) {
                // Subject = a head-sized box, so zoom logic frames the face, not the body.
                let side = min(r.width, r.height) * 0.85
                let box = CGRect(x: head.x - side / 2, y: head.y - side / 2, width: side, height: side)
                return (box, head)
            }
            if let obs = saliency.results?.first, let objs = obs.salientObjects, !objs.isEmpty {
                let s = objs.map { flip($0.boundingBox) }.reduce(CGRect.null) { $0.union($1) }
                if r.contains(CGPoint(x: s.midX, y: s.midY)) {
                    return (r, CGPoint(x: s.midX, y: s.minY + s.height * 0.4))
                }
            }
            let focusY = r.minY + r.height * (r.height > r.width ? 0.25 : 0.35)
            return (r, CGPoint(x: r.midX, y: focusY))
        }
        if let fs = faces.results, !fs.isEmpty {
            let r = fs.map { flip($0.boundingBox) }.reduce(CGRect.null) { $0.union($1) }
            // Show some shoulders under a face.
            let grown = r.insetBy(dx: -r.width * 0.6, dy: -r.height * 0.5).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            return (grown, CGPoint(x: r.midX, y: r.midY))
        }
        if let obs = saliency.results?.first, let objs = obs.salientObjects, !objs.isEmpty {
            let r = objs.map { flip($0.boundingBox) }.reduce(CGRect.null) { $0.union($1) }
            return (r, CGPoint(x: r.midX, y: r.midY))
        }
        let r = CGRect(x: 0.25, y: 0.2, width: 0.5, height: 0.6)
        return (r, CGPoint(x: 0.5, y: 0.45))
    }

    static func hasAnimalOrFace(_ image: CGImage) -> Bool {
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let animals = VNRecognizeAnimalsRequest()
        let faces = VNDetectFaceRectanglesRequest()
        try? handler.perform([animals, faces])
        return !(animals.results ?? []).isEmpty || !(faces.results ?? []).isEmpty
    }

    /// Centre of the eyes and nose of the most confident animal, unit top-left coordinates (macOS 14+).
    static func animalHead(_ handler: VNImageRequestHandler) -> CGPoint? {
        guard #available(macOS 14.0, *) else { return nil }
        let req = VNDetectAnimalBodyPoseRequest()
        guard (try? handler.perform([req])) != nil,
              let obs = req.results?.max(by: { $0.confidence < $1.confidence }),
              let pts = try? obs.recognizedPoints(.head) else { return nil }
        // Eyes mark the middle of a face better than the nose; fall back to the nose alone.
        var good = [VNAnimalBodyPoseObservation.JointName.leftEye, .rightEye].compactMap { pts[$0] }.filter { $0.confidence > 0.3 }
        if good.isEmpty { good = [pts[.nose]].compactMap { $0 }.filter { $0.confidence > 0.3 } }
        guard !good.isEmpty else { return nil }
        let x = good.map(\.location.x).reduce(0, +) / CGFloat(good.count)
        let y = good.map(\.location.y).reduce(0, +) / CGFloat(good.count)
        return CGPoint(x: x, y: 1 - y)
    }

    private static func area(_ r: CGRect) -> CGFloat { r.width * r.height }
}
