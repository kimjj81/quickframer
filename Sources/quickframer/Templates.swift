import CoreGraphics
import CoreText
import Foundation

/// Text and colour choices shared by every template.
struct Style {
    var title: String = ""
    var sub: String = ""
    var badge: String = ""
    var bubble: String = ""
    var beforeLabel: String = Localized.before
    var afterLabel: String = Localized.after
    var accent: CGColor = Palette.yellow
    var badgeColor: CGColor = Palette.red
}

enum Template: String, CaseIterable {
    case hero, bubble, bold, split, phone, grid

    /// How many inputs the template needs.
    var minInputs: Int {
        switch self {
        case .hero, .bubble, .bold: return 1
        case .split, .phone: return 2
        case .grid: return 3
        }
    }

    var summary: String {
        switch self {
        case .hero: return "subject on the right, big title on the left"
        case .bubble: return "full-bleed photo with a speech bubble (needs --bubble)"
        case .bold: return "full-bleed photo, title across the bottom"
        case .split: return "first input vs last input, side by side"
        case .phone: return "first input as a card, last input on a phone screen"
        case .grid: return "collage of up to 4 inputs"
        }
    }

    /// Whether this template can run with these inputs and texts.
    func applies(inputs: Int, style: Style) -> Bool {
        guard inputs >= minInputs else { return false }
        if self == .bubble && style.bubble.isEmpty { return false }
        return true
    }

    func render(_ shots: [Shot], style: Style, width: Int) -> Canvas {
        let c = Canvas(width: width)
        let first = shots[0], last = shots[shots.count - 1]
        switch self {
        case .hero: Layouts.hero(c, last, style)
        case .bubble: Layouts.bubble(c, last, style)
        case .bold: Layouts.bold(c, last, style)
        case .split: Layouts.split(c, first, last, style)
        case .phone: Layouts.phone(c, first, last, style)
        case .grid: Layouts.grid(c, Array(shots.prefix(4)), style)
        }
        return c
    }
}

enum Layouts {
    // MARK: hero — photo panel right, text column left

    static func hero(_ c: Canvas, _ s: Shot, _ st: Style) {
        c.fill(CGRect(x: 0, y: 0, width: c.W, height: c.H), Palette.dark)
        let panel = CGRect(x: 520, y: 0, width: 760, height: 720)
        c.image(s, in: panel, zoom: c.subjectZoom(s, panel: panel.size, fraction: 1.0), focusBias: CGPoint(x: 0.5, y: 0.42))
        c.shade(in: CGRect(x: 520, y: 0, width: 220, height: 720), from: CGPoint(x: 520, y: 0), to: CGPoint(x: 740, y: 0),
                alpha: 1, 0, color: Palette.dark)

        var block: [(CGFloat, (CGFloat) -> CGFloat)] = [] // (height, draw at y) pieces
        let x: CGFloat = 56
        if !st.sub.isEmpty {
            let (t, f) = Fonts.fit(st.sub, maxWidth: 560, maxHeight: 70, maxSize: 54, bold: true)
            let h = lineBlockHeight(t, f)
            block.append((h, { y in c.text(t, at: CGPoint(x: x + 6, y: y), font: f, color: Palette.light, stroke: 6) }))
        }
        if !st.title.isEmpty {
            let (t, f) = Fonts.fit(st.title, maxWidth: 600, maxHeight: 400, maxSize: 150)
            let h = lineBlockHeight(t, f)
            block.append((h, { y in c.text(t, at: CGPoint(x: x, y: y), font: f, color: st.accent, stroke: 10) }))
        }
        if !st.badge.isEmpty {
            block.append((70, { y in c.label(st.badge, at: CGPoint(x: x + 8, y: y + 8), size: 40, background: st.badgeColor).height }))
        }
        let gap: CGFloat = 26
        let total = block.map(\.0).reduce(0, +) + gap * CGFloat(max(0, block.count - 1))
        var y = (c.H - total) / 2
        for (h, draw) in block { _ = draw(y); y += h + gap }
    }

    // MARK: bubble — full-bleed photo, speech bubble, title opposite the subject

    static func bubble(_ c: Canvas, _ s: Shot, _ st: Style) {
        let textLeft = s.focus.x >= 0.42
        let full = CGRect(x: 0, y: 0, width: c.W, height: c.H)
        c.imageOrContain(s, in: full, zoom: max(1.15, c.subjectZoom(s, panel: full.size, fraction: 0.85)),
                         focusBias: CGPoint(x: textLeft ? 0.7 : 0.3, y: 0.42))
        let sx: CGFloat = textLeft ? 0 : c.W
        let ex: CGFloat = textLeft ? 780 : c.W - 780
        c.shade(in: full, from: CGPoint(x: sx, y: 0), to: CGPoint(x: ex, y: 0), alpha: 0.72, 0)

        // Bubble
        let bf = Fonts.fit(st.bubble, maxWidth: 560, maxHeight: 160, maxSize: 64, bold: true)
        let lines = CGFloat(bf.0.components(separatedBy: "\n").count)
        let tw = bf.0.components(separatedBy: "\n").map { Canvas.width($0, font: bf.1) }.max() ?? 0
        let th = lineBlockHeight(bf.0, bf.1)
        let bw = tw + 84, bh = th + 64
        let bx = textLeft ? 40 : c.W - 40 - bw
        let box = CGRect(x: bx, y: 56, width: bw, height: bh)
        c.shadow(box, radius: 40)
        c.roundRect(box, radius: min(40, bh / 2), Palette.white)
        // Tail points toward the subject.
        let tailX = textLeft ? box.maxX - 90 : box.minX + 90
        let dir: CGFloat = textLeft ? 1 : -1
        c.polygon([CGPoint(x: tailX, y: box.maxY - 4), CGPoint(x: tailX + 56 * dir, y: box.maxY - 4),
                   CGPoint(x: tailX + 86 * dir, y: box.maxY + 52)], Palette.white)
        c.text(bf.0, at: CGPoint(x: box.minX + 42, y: box.minY + 32 + (lines > 1 ? 0 : 0)), font: bf.1, color: Palette.ink)

        // Title, bottom corner on the text side
        if !st.title.isEmpty {
            let (t, f) = Fonts.fit(st.title, maxWidth: 600, maxHeight: 720 - box.maxY - 110, maxSize: 170)
            let h = lineBlockHeight(t, f)
            let w = t.components(separatedBy: "\n").map { Canvas.width($0, font: f) }.max() ?? 0
            let x = textLeft ? 56 : c.W - 56 - w
            c.text(t, at: CGPoint(x: x, y: c.H - 44 - h), font: f, color: st.accent, stroke: 11)
        }
        if !st.badge.isEmpty {
            let f = Fonts.heavy(36)
            let w = Canvas.width(st.badge, font: f) + 32
            c.label(st.badge, at: CGPoint(x: textLeft ? c.W - 40 - w : 40, y: c.H - 96), size: 36, background: st.badgeColor)
        }
    }

    // MARK: bold — full-bleed photo, big title along the bottom

    static func bold(_ c: Canvas, _ s: Shot, _ st: Style) {
        let full = CGRect(x: 0, y: 0, width: c.W, height: c.H)
        c.imageOrContain(s, in: full, zoom: c.subjectZoom(s, panel: full.size, fraction: 0.9), focusBias: CGPoint(x: 0.5, y: 0.38))
        if !st.badge.isEmpty {
            c.label(st.badge, at: CGPoint(x: 36, y: 34), size: 38, background: st.badgeColor)
        }
        guard !st.title.isEmpty || !st.sub.isEmpty else { return }
        c.shade(in: CGRect(x: 0, y: c.H - 320, width: c.W, height: 320), from: CGPoint(x: 0, y: c.H - 320),
                to: CGPoint(x: 0, y: c.H), alpha: 0, 0.85)
        var bottom = c.H - 40
        if !st.title.isEmpty {
            let (t, f) = Fonts.fit(st.title, maxWidth: 1180, maxHeight: 230, maxSize: 160)
            let h = lineBlockHeight(t, f)
            c.text(t, at: CGPoint(x: c.W / 2, y: bottom - h), font: f, color: st.accent, stroke: 10, centered: true)
            bottom -= h + 18
        }
        if !st.sub.isEmpty {
            let (t, f) = Fonts.fit(st.sub, maxWidth: 1000, maxHeight: 64, maxSize: 52, bold: true)
            let h = lineBlockHeight(t, f)
            c.text(t, at: CGPoint(x: c.W / 2, y: bottom - h), font: f, color: Palette.white, stroke: 6, centered: true)
        }
    }

    // MARK: split — before | after

    static func split(_ c: Canvas, _ b: Shot, _ a: Shot, _ st: Style) {
        c.fill(CGRect(x: 0, y: 0, width: c.W, height: c.H), Palette.dark)
        let left = CGRect(x: 0, y: 0, width: 560, height: 720)
        let right = CGRect(x: 560, y: 0, width: 720, height: 720)
        c.image(b, in: left, zoom: c.subjectZoom(b, panel: left.size, fraction: 0.75), saturation: 0.75)
        c.image(a, in: right, zoom: c.subjectZoom(a, panel: right.size, fraction: 1.0), focusBias: CGPoint(x: 0.5, y: 0.4))
        c.fill(CGRect(x: 552, y: 0, width: 16, height: 720), Palette.white)
        c.label(st.beforeLabel, at: CGPoint(x: 30, y: 30), size: 38, background: Palette.chip)
        c.label(st.afterLabel, at: CGPoint(x: 594, y: 30), size: 38, background: st.badgeColor)
        guard !st.title.isEmpty else { return }
        c.shade(in: CGRect(x: 0, y: c.H - 300, width: c.W, height: 300), from: CGPoint(x: 0, y: c.H - 300),
                to: CGPoint(x: 0, y: c.H), alpha: 0, 0.86)
        let (t, f) = Fonts.fit(st.title, maxWidth: 1180, maxHeight: 220, maxSize: 150)
        let h = lineBlockHeight(t, f)
        c.text(t, at: CGPoint(x: c.W / 2, y: c.H - 40 - h), font: f, color: st.accent, stroke: 10, centered: true)
    }

    // MARK: phone — before card -> phone screen

    static func phone(_ c: Canvas, _ b: Shot, _ a: Shot, _ st: Style) {
        let full = CGRect(x: 0, y: 0, width: c.W, height: c.H)
        c.image(b, in: full)
        c.fill(full, Palette.dark.copy(alpha: 0.72)!)

        // Text block, top left
        var y: CGFloat = 64
        if !st.sub.isEmpty {
            let (t, f) = Fonts.fit(st.sub, maxWidth: 700, maxHeight: 76, maxSize: 64, bold: true)
            y += c.text(t, at: CGPoint(x: 46, y: y), font: f, color: Palette.light, stroke: 6) + 14
        }
        if !st.title.isEmpty {
            let (t, f) = Fonts.fit(st.title, maxWidth: 720, maxHeight: 250, maxSize: 120)
            y += c.text(t, at: CGPoint(x: 40, y: y), font: f, color: st.accent, stroke: 9) + 30
        }
        // Before card under the text, kept on screen
        let cardH: CGFloat = 293
        let cardY = min(max(y, 250), c.H - cardH - 40)
        let card = CGRect(x: 44, y: cardY, width: 520, height: cardH)
        c.shadow(card, radius: 18)
        c.roundRect(card.insetBy(dx: -4, dy: -4), radius: 22, CGColor(srgbRed: 0.35, green: 0.35, blue: 0.38, alpha: 1))
        c.image(b, in: card, zoom: c.subjectZoom(b, panel: card.size, fraction: 0.8), radius: 18, saturation: 0.85)
        c.label(st.beforeLabel, at: CGPoint(x: card.minX + 16, y: card.minY + 16), size: 30, background: Palette.chip)
        c.arrow(from: 600, to: 770, y: card.midY, color: st.accent)

        // Phone
        let screen = CGRect(x: 820, y: 40, width: 360, height: 640)
        let body = screen.insetBy(dx: -14, dy: -14)
        c.shadow(body, radius: 56, alpha: 0.7)
        c.roundRect(body, radius: 56, CGColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1))
        c.image(a, in: screen, zoom: c.subjectZoom(a, panel: screen.size, fraction: 0.75), focusBias: CGPoint(x: 0.5, y: 0.42), radius: 44)
        c.roundRect(CGRect(x: screen.midX - 50, y: screen.minY + 14, width: 100, height: 28), radius: 14,
                    CGColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1))
        let tag = st.badge.isEmpty ? st.afterLabel : st.badge
        c.label(tag, at: CGPoint(x: screen.minX + 22, y: screen.maxY - 72), size: 30, background: st.badgeColor)
    }

    // MARK: grid — 3 or 4 inputs

    static func grid(_ c: Canvas, _ shots: [Shot], _ st: Style) {
        c.fill(CGRect(x: 0, y: 0, width: c.W, height: c.H), Palette.white)
        let g: CGFloat = 6
        var cells: [CGRect]
        if shots.count == 3 {
            cells = [CGRect(x: 0, y: 0, width: 640 - g / 2, height: 720),
                     CGRect(x: 640 + g / 2, y: 0, width: 640 - g / 2, height: 360 - g / 2),
                     CGRect(x: 640 + g / 2, y: 360 + g / 2, width: 640 - g / 2, height: 360 - g / 2)]
        } else {
            let w = (c.W - g) / 2, h = (c.H - g) / 2
            cells = [CGRect(x: 0, y: 0, width: w, height: h), CGRect(x: w + g, y: 0, width: w, height: h),
                     CGRect(x: 0, y: h + g, width: w, height: h), CGRect(x: w + g, y: h + g, width: w, height: h)]
        }
        for (s, r) in zip(shots, cells) {
            c.imageOrContain(s, in: r, zoom: c.subjectZoom(s, panel: r.size, fraction: 0.85), focusBias: CGPoint(x: 0.5, y: 0.42))
        }
        guard !st.title.isEmpty else { return }
        c.shade(in: CGRect(x: 0, y: c.H - 300, width: c.W, height: 300), from: CGPoint(x: 0, y: c.H - 300),
                to: CGPoint(x: 0, y: c.H), alpha: 0, 0.86)
        let (t, f) = Fonts.fit(st.title, maxWidth: 1180, maxHeight: 220, maxSize: 150)
        let h = lineBlockHeight(t, f)
        c.text(t, at: CGPoint(x: c.W / 2, y: c.H - 40 - h), font: f, color: st.accent, stroke: 10, centered: true)
    }

    static func lineBlockHeight(_ t: String, _ f: CTFont) -> CGFloat {
        let n = CGFloat(t.components(separatedBy: "\n").count)
        let lineH = CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetSize(f) * 0.02
        return n * lineH - CTFontGetSize(f) * 0.02
    }
}

enum Localized {
    static let isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
    static var before: String { isKorean ? "원본" : "BEFORE" }
    static var after: String { isKorean ? "완성" : "AFTER" }
}
