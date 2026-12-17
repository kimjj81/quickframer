import AppKit

/// The fields chosen last time, shared by the dialog and the command line.
enum Settings {
    private static let store = UserDefaults(suiteName: "dev.studiojin.quickframer") ?? .standard

    static var fields: [Field] {
        get {
            guard let names = store.stringArray(forKey: "fields") else { return Field.defaults }
            return names.compactMap(Field.init(rawValue:))
        }
        set { store.set(newValue.map(\.rawValue), forKey: "fields") }
    }
}

/// Native prompt used by the Finder Quick Action, which can only pass file paths.
enum Dialog {
    private static var ko: Bool { Localized.isKorean }

    static func prepareApp() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.activate(ignoringOtherApps: true)
    }

    /// Asks which fields to print. Returns nil on cancel; saves the choice otherwise.
    static func ask(photoCount: Int, sample: Exif?) -> [Field]? {
        prepareApp()
        let chosen = Settings.fields
        // Fixed frames: NSAlert clips accessory views it can't measure up front.
        let width: CGFloat = 320, rowH: CGFloat = 22, previewH: CGFloat = 40
        let height = CGFloat(Field.allCases.count) * rowH + (sample == nil ? 0 : previewH + 8)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let preview = NSTextField(wrappingLabelWithString: "")
        preview.font = .systemFont(ofSize: 11)
        preview.textColor = .secondaryLabelColor
        preview.frame = NSRect(x: 0, y: 0, width: width, height: previewH)

        var boxes: [(Field, NSButton)] = []
        let handler = PreviewUpdater()
        handler.update = { [preview] in
            guard let sample else { return }
            let picked = boxes.filter { $0.1.state == .on }.map(\.0)
            let (t, d) = sample.lines(picked)
            let text = [t, d].filter { !$0.isEmpty }.joined(separator: "\n")
            preview.stringValue = text.isEmpty ? (ko ? "(글씨 없이 프레임만)" : "(frame only, no text)") : text
        }
        var y = height
        for f in Field.allCases {
            y -= rowH
            let box = NSButton(checkboxWithTitle: f.label, target: handler, action: #selector(PreviewUpdater.changed))
            box.state = chosen.contains(f) ? .on : .off
            if let v = sample?.values[f] { box.title = "\(f.label)  —  \(v)" }
            box.frame = NSRect(x: 0, y: y, width: width, height: rowH)
            container.addSubview(box)
            boxes.append((f, box))
        }
        if sample != nil { container.addSubview(preview) }
        handler.changed()

        let alert = NSAlert()
        alert.messageText = ko ? "EXIF 프레임" : "EXIF frame"
        if let icon = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 40, weight: .regular)) { alert.icon = icon }
        alert.informativeText = ko
            ? "사진 \(photoCount)장에 넣을 정보를 고르세요. 결과는 원본 옆 framed 폴더에 저장돼요."
            : "Choose what to print on \(photoCount) photo(s). Results go to a \"framed\" folder next to them."
        alert.accessoryView = container
        alert.addButton(withTitle: ko ? "만들기" : "Make")
        alert.addButton(withTitle: ko ? "취소" : "Cancel")
        let answer = withExtendedLifetime(handler) { alert.runModal() }
        guard answer == .alertFirstButtonReturn else { return nil }

        let picked = boxes.filter { $0.1.state == .on }.map(\.0)
        Settings.fields = picked
        return picked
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

/// Target for the checkboxes; NSButton holds its target weakly.
final class PreviewUpdater: NSObject {
    var update: () -> Void = {}
    @objc func changed() { update() }
}
