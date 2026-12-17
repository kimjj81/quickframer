import Foundation

/// Installs a Finder Quick Action (Automator service) that runs this binary on the selected files.
enum QuickAction {
    static var menuTitle: String {
        Localized.isKorean ? "EXIF 프레임 넣기 (QuickFramer)" : "Add EXIF Frame (QuickFramer)"
    }

    static var servicesDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Services", isDirectory: true)
    }

    static var bundleURL: URL { servicesDir.appendingPathComponent("QuickFramer.workflow", isDirectory: true) }

    /// A path that survives `brew upgrade`: Cellar paths are mapped to `<prefix>/bin/quickframer`.
    static func stableBinaryPath() -> String {
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().path
        let real = (Bundle.main.executableURL?.resolvingSymlinksInPath().path) ?? exe
        if let r = real.range(of: "/Cellar/") {
            let prefix = String(real[..<r.lowerBound])
            let linked = prefix + "/bin/quickframer"
            if FileManager.default.isExecutableFile(atPath: linked) { return linked }
        }
        return real
    }

    static func install(binary: String?) throws {
        let bin = binary ?? stableBinaryPath()
        guard FileManager.default.isExecutableFile(atPath: bin) else {
            throw NSError(domain: "quickframer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Not an executable: \(bin)"])
        }
        let fm = FileManager.default
        let contents = bundleURL.appendingPathComponent("Contents", isDirectory: true)
        if fm.fileExists(atPath: bundleURL.path) { try fm.removeItem(at: bundleURL) }
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)

        let info: [String: Any] = [
            "CFBundleDevelopmentRegion": "English",
            "CFBundleIdentifier": "dev.studiojin.quickframer.finder-service",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": "QuickFramer",
            "CFBundlePackageType": "BNDL",
            "CFBundleShortVersionString": Version.string,
            "CFBundleVersion": "1",
            "NSServices": [[
                "NSBackgroundColorName": "background",
                "NSIconName": "NSActionTemplate",
                "NSMenuItem": ["default": menuTitle],
                "NSMessage": "runWorkflowAsService",
                "NSRequiredContext": ["NSApplicationIdentifier": "com.apple.finder"],
                "NSSendFileTypes": ["public.image", "public.folder"],
            ]],
        ]
        try plist(info).write(to: contents.appendingPathComponent("Info.plist"))
        try plist(document(command: command(for: bin))).write(to: contents.appendingPathComponent("document.wflow"))
        refreshServices()
    }

    static func uninstall() throws {
        if FileManager.default.fileExists(atPath: bundleURL.path) {
            try FileManager.default.removeItem(at: bundleURL)
        }
        refreshServices()
    }

    static func command(for bin: String) -> String {
        let quoted = "'" + bin.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return "\(quoted) --ask --reveal \"$@\"\n"
    }

    static func plist(_ obj: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: obj, format: .xml, options: 0)
    }

    static func refreshServices() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/System/Library/CoreServices/pbs")
        p.arguments = ["-update"]
        try? p.run()
        p.waitUntilExit()
    }

    /// Automator document with one "Run Shell Script" action, input passed as arguments.
    static func document(command: String) -> [String: Any] {
        let action: [String: Any] = [
            "AMAccepts": ["Container": "List", "Optional": true, "Types": ["com.apple.cocoa.path"]],
            "AMActionVersion": "2.0.3",
            "AMApplication": ["Automator"],
            "AMParameterProperties": ["COMMAND_STRING": [String: Any](), "CheckedForUserDefaultShell": [String: Any](),
                                      "inputMethod": [String: Any](), "shell": [String: Any](), "source": [String: Any]()],
            "AMProvides": ["Container": "List", "Types": ["com.apple.cocoa.string"]],
            "ActionBundlePath": "/System/Library/Automator/Run Shell Script.action",
            "ActionName": "Run Shell Script",
            "ActionParameters": [
                "COMMAND_STRING": command,
                "CheckedForUserDefaultShell": true,
                "inputMethod": 1,
                "shell": "/bin/zsh",
                "source": "",
            ],
            "BundleIdentifier": "com.apple.RunShellScript",
            "CFBundleVersion": "2.0.3",
            "CanShowSelectedItemsWhenRun": false,
            "CanShowWhenRun": true,
            "Category": ["AMCategoryUtilities"],
            "Class Name": "RunShellScriptAction",
            "InputUUID": UUID().uuidString,
            "Keywords": ["Shell", "Script"],
            "OutputUUID": UUID().uuidString,
            "UUID": UUID().uuidString,
            "UnlocalizedApplications": ["Automator"],
        ]
        return [
            "AMApplicationBuild": "521",
            "AMApplicationVersion": "2.10",
            "AMDocumentVersion": "2",
            "actions": [["action": action, "isViewVisible": true]],
            "connectors": [String: Any](),
            // presentationMode 15 is what puts it in Finder's Quick Actions menu
            // (and the preview pane / Touch Bar); without it, it is Services-only.
            "workflowMetaData": [
                "applicationBundleID": "com.apple.finder",
                "applicationBundleIDsByPath": ["/System/Library/CoreServices/Finder.app": "com.apple.finder"],
                "applicationPath": "/System/Library/CoreServices/Finder.app",
                "applicationPaths": ["/System/Library/CoreServices/Finder.app"],
                "inputTypeIdentifier": "com.apple.Automator.fileSystemObject",
                "outputTypeIdentifier": "com.apple.Automator.nothing",
                "presentationMode": 15,
                "processesInput": false,
                "systemImageName": "NSActionTemplate",
                "useAutomaticInputType": false,
                "serviceApplicationBundleID": "com.apple.finder",
                "serviceApplicationPath": "/System/Library/CoreServices/Finder.app",
                "serviceInputTypeIdentifier": "com.apple.Automator.fileSystemObject",
                "serviceOutputTypeIdentifier": "com.apple.Automator.nothing",
                "serviceProcessesInput": false,
                "workflowTypeIdentifier": "com.apple.Automator.servicesMenu",
            ],
        ]
    }
}
