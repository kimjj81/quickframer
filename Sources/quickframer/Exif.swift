import Foundation
import ImageIO

/// One piece of shooting information that can be printed in the frame.
enum Field: String, CaseIterable {
    case camera, lens, focal, aperture, shutter, iso, date

    /// Camera and lens go on the first line; the rest on the second.
    var isTitle: Bool { self == .camera || self == .lens }

    /// What frame.py printed.
    static let defaults: [Field] = [.camera, .lens, .focal, .aperture, .iso]

    var label: String {
        switch self {
        case .camera: return Localized.isKorean ? "카메라" : "Camera"
        case .lens: return Localized.isKorean ? "렌즈" : "Lens"
        case .focal: return Localized.isKorean ? "초점거리" : "Focal length"
        case .aperture: return Localized.isKorean ? "조리개" : "Aperture"
        case .shutter: return Localized.isKorean ? "셔터 속도" : "Shutter speed"
        case .iso: return "ISO"
        case .date: return Localized.isKorean ? "촬영 날짜" : "Date taken"
        }
    }

    static func parse(_ list: String) throws -> [Field] {
        try list.split(separator: ",").map {
            let name = $0.trimmingCharacters(in: .whitespaces).lowercased()
            guard let f = Field(rawValue: name) else {
                throw UsageError(message: "unknown field \(name); fields: \(Field.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            return f
        }
    }
}

enum Localized {
    static let isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
}

/// Shooting information read from a photo's EXIF.
struct Exif {
    var values: [Field: String] = [:]

    /// Marketing names for model codes that read badly in a frame.
    static let cameraNames: [String: String] = [
        "ILCE-7M5": "Sony α7 V", "ILCE-7M4": "Sony α7 IV", "ILCE-7M3": "Sony α7 III",
        "ILCE-7CR": "Sony α7CR", "ILCE-7CM2": "Sony α7C II", "ILCE-7C": "Sony α7C",
        "ILCE-7RM5": "Sony α7R V", "ILCE-7RM4": "Sony α7R IV", "ILCE-7SM3": "Sony α7S III",
        "ILCE-1": "Sony α1", "ILCE-1M2": "Sony α1 II", "ILCE-9M3": "Sony α9 III",
        "ILCE-6700": "Sony α6700", "ILCE-6400": "Sony α6400", "ZV-E1": "Sony ZV-E1",
    ]

    init(properties p: [CFString: Any]) {
        let tiff = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        func text(_ v: Any?) -> String {
            (v as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\0 "))
        }
        func number(_ v: Any?) -> Double? {
            guard let d = (v as? NSNumber)?.doubleValue, d > 0 else { return nil }
            return d
        }
        func g(_ d: Double) -> String { String(format: "%g", d) }

        let make = text(tiff[kCGImagePropertyTIFFMake]), model = text(tiff[kCGImagePropertyTIFFModel])
        if !model.isEmpty {
            values[.camera] = Exif.cameraNames[model]
                ?? (model.lowercased().hasPrefix(make.lowercased()) ? model : "\(make) \(model)".trimmingCharacters(in: .whitespaces))
        }
        let lens = text(exif[kCGImagePropertyExifLensModel])
        if !lens.isEmpty { values[.lens] = lens }
        if let f = number(exif[kCGImagePropertyExifFocalLength]) { values[.focal] = "\(g(f))mm" }
        if let n = number(exif[kCGImagePropertyExifFNumber]) { values[.aperture] = "f/\(g(n))" }
        if let t = number(exif[kCGImagePropertyExifExposureTime]) {
            values[.shutter] = t < 1 ? "1/\(Int((1 / t).rounded()))s" : "\(g(t))s"
        }
        if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first, iso.intValue > 0 {
            values[.iso] = "ISO \(iso.intValue)"
        }
        let date = text(exif[kCGImagePropertyExifDateTimeOriginal])  // "2026:10:16 10:21:33"
        if date.count >= 10 { values[.date] = String(date.prefix(10)).replacingOccurrences(of: ":", with: ".") }
    }

    var isEmpty: Bool { values[.camera] == nil }

    /// The two caption lines for the chosen fields; either may be empty.
    func lines(_ fields: [Field]) -> (title: String, details: String) {
        let pick = { (title: Bool) in Field.allCases.filter { $0.isTitle == title && fields.contains($0) }.compactMap { values[$0] } }
        return (pick(true).joined(separator: "  |  "), pick(false).joined(separator: "   "))
    }

    static func read(_ url: URL) -> Exif {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return Exif(properties: [:]) }
        return Exif(properties: p)
    }

    /// EXIF for `url`. Edited copies named "<name>_.jpeg" have lost theirs, so they borrow it from "<name>.jpg".
    static func lookup(_ url: URL) -> Exif {
        let own = read(url)
        let stem = url.deletingPathExtension().lastPathComponent
        guard own.isEmpty, stem.hasSuffix("_") else { return own }
        let base = String(stem.reversed().drop(while: { $0 == "_" }).reversed())
        for ext in ["jpg", "JPG", "jpeg", "JPEG", "heic", "HEIC", "HIF"] {
            let twin = url.deletingLastPathComponent().appendingPathComponent("\(base).\(ext)")
            if FileManager.default.fileExists(atPath: twin.path) { return read(twin) }
        }
        return own
    }
}
