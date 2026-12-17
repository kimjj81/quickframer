import AppKit
import Foundation

enum Version {
    static let string = "0.2.0"
}

let usage = """
quickframer \(Version.string) — put a white frame with camera / lens / exposure info around photos.

USAGE
  quickframer [options] <photo-or-folder>...
  quickframer install-quick-action [--binary PATH]
  quickframer uninstall-quick-action
  quickframer fields

The photo keeps its full resolution, EXIF, colour profile and XMP. Each result is saved as a
JPEG in a "framed" folder next to its photo; existing files are never overwritten.
A folder means every photo directly inside it.

OPTIONS
  -f, --fields LIST   what to print, comma-separated, in any order:
                      \(Field.allCases.map(\.rawValue).joined(separator: ", "))
                      (default: the last choice made in the dialog, at first \(Field.defaults.map(\.rawValue).joined(separator: ",")))
  -o, --output DIR    write all results to DIR instead
      --ask           choose the fields in a dialog (used by the Finder Quick Action)
      --reveal        select the results in Finder
  -h, --help
      --version
"""

struct Options {
    var inputs: [URL] = []
    var fields: [Field]? = nil
    var output: URL? = nil
    var ask = false
    var reveal = false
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
    while i < args.count {
        let a = args[i]
        switch a {
        case "-f", "--fields": o.fields = try Field.parse(try next(a))
        case "-o", "--output": o.output = URL(fileURLWithPath: (try next(a) as NSString).expandingTildeInPath)
        case "--ask": o.ask = true
        case "--reveal": o.reveal = true
        case "-h", "--help": print(usage); exit(0)
        case "--version": print(Version.string); exit(0)
        default:
            if a.hasPrefix("-") && a.count > 1 { throw UsageError(message: "unknown option \(a)") }
            o.inputs.append(URL(fileURLWithPath: (a as NSString).expandingTildeInPath).standardizedFileURL)
        }
        i += 1
    }
    return o
}

let photoExtensions: Set<String> = ["jpg", "jpeg", "heic", "heif", "hif", "png", "tif", "tiff", "webp"]

/// Files as given; folders expanded to the photos directly inside them.
func photos(in inputs: [URL]) throws -> [URL] {
    let fm = FileManager.default
    var out: [URL] = []
    for url in inputs {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { throw UsageError(message: "not found: \(url.path)") }
        if isDir.boolValue {
            let items = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            out += items.filter { photoExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        } else {
            out.append(url)
        }
    }
    return out
}

/// `dir/name.jpg`, or `dir/name-2.jpg` etc. if taken. Never overwrites.
func freshURL(in dir: URL, name: String, taken: inout Set<String>) -> URL {
    var url = dir.appendingPathComponent("\(name).jpg")
    var n = 2
    while taken.contains(url.path) || FileManager.default.fileExists(atPath: url.path) {
        url = dir.appendingPathComponent("\(name)-\(n).jpg")
        n += 1
    }
    taken.insert(url.path)
    return url
}

func run(_ files: [URL], fields: [Field], output: URL?) throws -> [URL] {
    var taken = Set<String>()
    let jobs: [(URL, URL)] = try files.map { src in
        let dir = output ?? src.deletingLastPathComponent().appendingPathComponent("framed", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (src, freshURL(in: dir, name: src.deletingPathExtension().lastPathComponent, taken: &taken))
    }

    // A few at a time: a 33 MP photo needs a few hundred MB while it is being framed.
    final class Box: @unchecked Sendable { var results: [Result<String, Error>?] ; init(_ n: Int) { results = Array(repeating: nil, count: n) } }
    let box = Box(jobs.count), lock = NSLock()
    let limit = DispatchSemaphore(value: max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2)))
    DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
        limit.wait()
        defer { limit.signal() }
        let r = autoreleasepool { Result { try Frame.make(jobs[i].0, to: jobs[i].1, fields: fields) } }
        lock.lock(); box.results[i] = r; lock.unlock()
    }

    var written: [URL] = [], failures: [String] = []
    for (i, job) in jobs.enumerated() {
        switch box.results[i]! {
        case .success(let caption):
            written.append(job.1)
            print("\(job.1.path)\t\(caption)")
        case .failure(let e):
            failures.append(e.localizedDescription)
            FileHandle.standardError.write("quickframer: \(e.localizedDescription)\n".data(using: .utf8)!)
        }
    }
    if written.isEmpty, let first = failures.first { throw UsageError(message: first) }
    return written
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("quickframer: \(message)\n".data(using: .utf8)!)
    exit(1)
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
        print("Finder: right-click photos or a folder → Quick Actions → \(QuickAction.menuTitle)")
        print("If it is missing: System Settings → General → Login Items & Extensions → Finder (or Extensions → Finder), and turn it on.")
    } catch { fail(error.localizedDescription) }
case "uninstall-quick-action":
    do {
        try QuickAction.uninstall()
        print("Removed \(QuickAction.bundleURL.path)")
    } catch { fail(error.localizedDescription) }
case "fields":
    let saved = Settings.fields
    for f in Field.allCases { print("\(saved.contains(f) ? "*" : " ") \(f.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)) \(f.label)") }
    print("(* = printed by default)")
default:
    var gui = false
    do {
        let o = try parse(argv)
        gui = o.ask
        let files = try photos(in: o.inputs)
        guard !files.isEmpty else { throw UsageError(message: o.inputs.isEmpty ? "no photos (see --help)" : "no photos in the selection") }
        var fields = o.fields ?? Settings.fields
        if o.ask {
            let sample = files.lazy.map(Exif.lookup).first { !$0.isEmpty }
            guard let picked = Dialog.ask(photoCount: files.count, sample: sample) else { exit(0) }
            fields = picked
        }
        let written = try run(files, fields: fields, output: o.output)
        if o.reveal, !written.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(written) }
    } catch {
        if gui { Dialog.error(error.localizedDescription) }
        fail(error.localizedDescription)
    }
}
