import AppKit

/// Native prompt used by the Finder Quick Action, which can only pass file paths.
enum Dialog {
    private static let defaults = UserDefaults(suiteName: "dev.studiojin.quickframer") ?? .standard
    private static var ko: Bool { Localized.isKorean }

    static func prepareApp() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.activate(ignoringOtherApps: true)
    }

    /// Asks for the texts. Returns nil when the user cancels. Remembers the last answers.
    static func ask(style: Style, fileCount: Int) -> Style? {
        prepareApp()
        let fields: [(key: String, label: String, placeholder: String, value: String)] = [
            ("title", ko ? "큰 글씨" : "Title", ko ? "예: 말로만 편집" : "e.g. Edited by talking", style.title),
            ("sub", ko ? "작은 글씨 (선택)" : "Small line (optional)", ko ? "예: AI한테 딱 한마디" : "e.g. One sentence to AI", style.sub),
            ("badge", ko ? "빨간 라벨 (선택)" : "Red label (optional)", ko ? "예: 편집 프로그램 0번" : "e.g. Zero editing apps", style.badge),
            ("bubble", ko ? "말풍선 (선택)" : "Speech bubble (optional)", ko ? "예: 광고처럼 만들어줘" : "e.g. Make it an ad", style.bubble),
        ]
        // Fixed frames instead of Auto Layout: NSAlert clips accessory views whose size it can't read up front.
        let width: CGFloat = 340, labelH: CGFloat = 17, fieldH: CGFloat = 24, gap: CGFloat = 4, groupGap: CGFloat = 12
        let height = CGFloat(fields.count) * (labelH + gap + fieldH) + CGFloat(fields.count - 1) * groupGap
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        var inputs: [String: NSTextField] = [:]
        var y = height
        for f in fields {
            y -= labelH
            let label = NSTextField(labelWithString: f.label)
            label.font = .boldSystemFont(ofSize: 12)
            label.frame = NSRect(x: 0, y: y, width: width, height: labelH)
            y -= gap + fieldH
            let input = NSTextField(frame: NSRect(x: 0, y: y, width: width, height: fieldH))
            input.stringValue = f.value.isEmpty ? (defaults.string(forKey: f.key) ?? "") : f.value
            input.placeholderString = f.placeholder
            container.addSubview(label)
            container.addSubview(input)
            inputs[f.key] = input
            y -= groupGap
        }
        // Tab moves through the fields in order.
        let order = fields.compactMap { inputs[$0.key] }
        for (a, b) in zip(order, order.dropFirst()) { a.nextKeyView = b }

        let alert = NSAlert()
        alert.messageText = "QuickFramer"
        alert.informativeText = ko
            ? "\(fileCount)개 파일로 1280×720 썸네일을 만들어요. 줄바꿈은 \\n 으로 넣을 수 있어요."
            : "Making 1280×720 thumbnails from \(fileCount) file(s). Use \\n for a line break."
        alert.accessoryView = container
        alert.addButton(withTitle: ko ? "만들기" : "Make")
        alert.addButton(withTitle: ko ? "취소" : "Cancel")
        alert.window.initialFirstResponder = inputs["title"]
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }

        var out = style
        func value(_ k: String) -> String {
            let v = inputs[k]?.stringValue.trimmingCharacters(in: .whitespaces) ?? ""
            defaults.set(v, forKey: k)
            return v.replacingOccurrences(of: "\\n", with: "\n")
        }
        out.title = value("title")
        out.sub = value("sub")
        out.badge = value("badge")
        out.bubble = value("bubble")
        return out
    }

    static func error(_ message: String) {
        prepareApp()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "QuickFramer"
        alert.informativeText = message
        alert.runModal()
    }
}
