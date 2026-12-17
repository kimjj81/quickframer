import AppKit
import Foundation

enum Version {
    static let string = "0.1.0"
}

let usage = """
quickframer \(Version.string) — YouTube-style 1280x720 thumbnails from photos or video clips.

USAGE
  quickframer [options] <image-or-video>...
  quickframer install-quick-action [--binary PATH]
  quickframer uninstall-quick-action
  quickframer templates

INPUTS
  One or more images (jpg, png, heic, ...) or videos (mov, mp4, ...).
  For a video the sharpest frame with a visible subject is used.
  With several inputs, the first is treated as "before" and the last as "after".

TEXT
  -t, --title TEXT        big headline (use \\n for a line break)
  -s, --sub TEXT          small line above the headline
  -b, --badge TEXT        red pill label
      --bubble TEXT       speech bubble text (enables the "bubble" template)
      --before-label TEXT label for the first input  (default: \(Localized.before))
      --after-label TEXT  label for the last input   (default: \(Localized.after))

LOOK
      --accent #RRGGBB    headline colour (default #FFD640)
      --badge-color #RRGGBB
      --font NAME         PostScript name of the headline font (default AppleSDGothicNeo-Heavy)
      --templates LIST    comma-separated subset, e.g. hero,split (default: every one that fits)
      --width PX          output width, height is 9/16 of it (default 1280)

OUTPUT
  -o, --output DIR        where to write (default: "<first input>_thumbnails" next to it)
      --reveal            select the results in Finder
      --ask               ask for the texts in a dialog (used by the Finder Quick Action)
  -h, --help
      --version
"""

struct Options {
    var files: [URL] = []
    var style = Style()
    var templates: [Template]? = nil
    var output: URL? = nil
    var width = 1280
    var reveal = false
    var ask = false
}

struct UsageError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

func parse(_ args: [String]) throws -> Options {
    var o = Options()
    var i = 0
    func next(_ flag: String) throws -> String {
        i += 1
        guard i < args.count else { throw UsageError(message: "\(flag) needs a value") }
        return args[i]
    }
    func color(_ flag: String) throws -> CGColor {
        let v = try next(flag)
        guard let c = Palette.hex(v) else { throw UsageError(message: "\(flag): expected #RRGGBB, got \(v)") }
        return c
    }
    func text(_ flag: String) throws -> String { try next(flag).replacingOccurrences(of: "\\n", with: "\n") }

    while i < args.count {
        let a = args[i]
        switch a {
        case "-t", "--title": o.style.title = try text(a)
        case "-s", "--sub": o.style.sub = try text(a)
        case "-b", "--badge": o.style.badge = try text(a)
        case "--bubble": o.style.bubble = try text(a)
        case "--before-label": o.style.beforeLabel = try text(a)
        case "--after-label": o.style.afterLabel = try text(a)
        case "--accent": o.style.accent = try color(a)
        case "--badge-color": o.style.badgeColor = try color(a)
        case "--font": Fonts.heavyName = try next(a)
        case "--templates":
            let names = try next(a).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            o.templates = try names.map {
                guard let t = Template(rawValue: $0) else {
                    throw UsageError(message: "unknown template \($0); try: \(Template.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                return t
            }
        case "--width":
            guard let w = Int(try next(a)), (320...3840).contains(w) else { throw UsageError(message: "--width must be 320–3840") }
            o.width = w
        case "-o", "--output": o.output = URL(fileURLWithPath: (try next(a) as NSString).expandingTildeInPath)
        case "--reveal": o.reveal = true
        case "--ask": o.ask = true
        case "-h", "--help": print(usage); exit(0)
        case "--version": print(Version.string); exit(0)
        default:
            if a.hasPrefix("-") && a.count > 1 { throw UsageError(message: "unknown option \(a)") }
            o.files.append(URL(fileURLWithPath: (a as NSString).expandingTildeInPath).standardizedFileURL)
        }
        i += 1
    }
    return o
}

/// `dir/name.jpg`, or `dir/name-2.jpg` etc. if taken. Never overwrites.
func freshURL(in dir: URL, name: String) -> URL {
    var url = dir.appendingPathComponent("\(name).jpg")
    var n = 2
    while FileManager.default.fileExists(atPath: url.path) {
        url = dir.appendingPathComponent("\(name)-\(n).jpg")
        n += 1
    }
    return url
}

func run(_ o: Options) async throws -> [URL] {
    guard !o.files.isEmpty else { throw UsageError(message: "no input files (see --help)") }
    let style = o.style

    var shots: [Shot] = []
    for f in o.files {
        guard FileManager.default.fileExists(atPath: f.path) else { throw UsageError(message: "not found: \(f.path)") }
        if (try? f.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { continue }
        shots.append(try await Media.load(f))
    }
    guard !shots.isEmpty else { throw UsageError(message: "no readable images or videos") }

    let wanted = o.templates ?? Template.allCases
    let chosen = wanted.filter { $0.applies(inputs: shots.count, style: style) }
    let skipped = wanted.filter { !chosen.contains($0) }
    if o.templates != nil, !skipped.isEmpty {
        FileHandle.standardError.write("skipped (needs more inputs or --bubble): \(skipped.map(\.rawValue).joined(separator: ", "))\n".data(using: .utf8)!)
    }

    let first = shots[0].url
    let outDir = o.output ?? first.deletingLastPathComponent()
        .appendingPathComponent(first.deletingPathExtension().lastPathComponent + "_thumbnails", isDirectory: true)
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    var written: [URL] = []
    for (n, t) in chosen.enumerated() {
        let canvas = t.render(shots, style: style, width: o.width)
        let url = freshURL(in: outDir, name: String(format: "%02d_%@", n + 1, t.rawValue))
        try canvas.writeJPEG(to: url)
        written.append(url)
        print(url.path)
    }
    return written
}

// MARK: entry point

let argv = Array(CommandLine.arguments.dropFirst())

switch argv.first {
case "install-quick-action":
    do {
        var binary: String?
        if let i = argv.firstIndex(of: "--binary"), i + 1 < argv.count { binary = argv[i + 1] }
        try QuickAction.install(binary: binary)
        print("Installed: \(QuickAction.bundleURL.path)")
        print("Finder: right-click images or videos → Quick Actions → \(QuickAction.menuTitle)")
        print("If it is missing: System Settings → General → Login Items & Extensions → Finder (or Extensions → Finder), and turn it on.")
    } catch {
        FileHandle.standardError.write("quickframer: \(error.localizedDescription)\n".data(using: .utf8)!)
        exit(1)
    }
case "uninstall-quick-action":
    do {
        try QuickAction.uninstall()
        print("Removed \(QuickAction.bundleURL.path)")
    } catch {
        FileHandle.standardError.write("quickframer: \(error.localizedDescription)\n".data(using: .utf8)!)
        exit(1)
    }
case "templates":
    for t in Template.allCases {
        print("\(t.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0)) \(t.minInputs)+ input(s)  \(t.summary)")
    }
default:
    var gui = false
    do {
        var o = try parse(argv)
        gui = o.ask
        if o.ask {
            // AppKit must run on the main thread, so ask before any async work starts.
            guard !o.files.isEmpty else { throw UsageError(message: "no input files (see --help)") }
            guard let s = Dialog.ask(style: o.style, fileCount: o.files.count) else { exit(0) }
            o.style = s
        }
        let written = try await run(o)
        if o.reveal, !written.isEmpty {
            await MainActor.run { NSWorkspace.shared.activateFileViewerSelecting(written) }
        }
    } catch {
        let msg = error.localizedDescription
        FileHandle.standardError.write("quickframer: \(msg)\n".data(using: .utf8)!)
        if gui { await MainActor.run { Dialog.error(msg) } }
        exit(1)
    }
}
