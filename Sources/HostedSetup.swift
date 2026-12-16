import Foundation

#if !PROBE
    import AppKit
    import Sparkle
#endif

private enum Permission: String, Decodable {
    case automation, accessibility
    case appleScript = "voiceover-applescript"
    case screenRecording = "screen-recording"

    var title: String {
        switch self {
        case .automation: "Allow Automation on the virtual Mac"
        case .accessibility: "Allow Accessibility on the virtual Mac"
        case .appleScript: "Enable AppleScript on the virtual Mac"
        case .screenRecording: "Allow Screen Recording on the virtual Mac"
        }
    }

    var instruction: String {
        switch self {
        case .automation:
            "In Privacy & Security → Automation, let AccessLint VoiceOver Observer control VoiceOver."
        case .accessibility:
            "In Privacy & Security → Accessibility, turn on Device Control and Data Access for AccessLint VoiceOver Observer."
        case .appleScript:
            "In VoiceOver Utility → General, enable “Allow VoiceOver to be controlled with AppleScript.”"
        case .screenRecording:
            "To watch tests, enable AccessLint VoiceOver Observer in Privacy & Security → Screen & System Audio Recording."
        }
    }
}

private enum Operation {
    case setup, verify
    case authorize(Permission)

    var arguments: [String] {
        switch self {
        case .setup: ["setup"]
        case .verify: ["verify"]
        case .authorize(let permission): ["authorize", permission.rawValue]
        }
    }
}

private enum SetupFailure: String, Error, Decodable {
    case cancelled
    case incompatibleVersion = "incompatible_version"
    case invalidArguments = "invalid_arguments"
    case runtimeUnavailable = "runtime_unavailable"
    case lifecycleBusy = "lifecycle_busy"
    case identityMismatch = "identity_mismatch"
    case creationFailed = "creation_failed"
    case setupRequired = "setup_required"
    case guestUnavailable = "guest_unavailable"
    case workerUnavailable = "worker_unavailable"
    case desktopUnavailable = "desktop_unavailable"
    case serviceNotPaused = "service_not_paused"
    case safariUnavailable = "safari_unavailable"
    case preparationFailed = "preparation_failed"
    case permissionCheckFailed = "permission_check_failed"

    var guidance: String {
        switch self {
        case .cancelled:
            "You can run setup again. An unfinished download may restart."
        case .incompatibleVersion, .invalidArguments, .runtimeUnavailable:
            "Reinstall Screen Reader Lab and try again."
        case .lifecycleBusy:
            "Another task is using the virtual Mac. Try again when it finishes."
        case .identityMismatch:
            "Screen Reader Lab couldn’t verify its virtual Mac. Check that the original is still available."
        case .creationFailed:
            "Check your internet connection and available disk space, then try again."
        case .setupRequired:
            "Run setup again to create the virtual Mac."
        case .guestUnavailable, .workerUnavailable, .preparationFailed:
            "Sign in to the virtual Mac, then run setup again."
        case .desktopUnavailable:
            "Wait for the test session and cleanup to finish, then try again."
        case .serviceNotPaused:
            "After testing ends, pause the hosted service and try again."
        case .safariUnavailable:
            "Quit Safari on the virtual Mac, then try again."
        case .permissionCheckFailed:
            "On the virtual Mac, turn on VoiceOver and check its permissions."
        }
    }
}

private struct Runtime {
    let root: URL
    let imageSize: ImageSize?

    struct ImageSize: Decodable {
        let downloadBytes: Int64
        let compressedDiskBytes: Int64
        let uncompressedDiskBytes: Int64?

        var downloadDescription: String {
            let download = Double(downloadBytes) / 1_000_000_000
            guard let uncompressedDiskBytes else {
                return String(format: "The download is approximately %.0f GB.", download)
            }
            return String(
                format:
                    "The download is approximately %.0f GB and expands to a %.0f GB virtual disk.",
                download, Double(uncompressedDiskBytes) / 1_000_000_000)
        }

        func status(at percent: Int) -> String {
            let total = Double(compressedDiskBytes) / 1_000_000_000
            let completed = total * Double(percent) / 100
            return String(format: "About %.1f GB of %.1f GB", completed, total)
        }
    }

    private struct Release: Decodable {
        let interfaceVersion: Int
        let imageSize: ImageSize?
    }

    init(root: URL) throws {
        let manifest = try Data(contentsOf: root.appending(path: "release.json"))
        let release = try JSONDecoder().decode(Release.self, from: manifest)
        guard release.interfaceVersion == 1 else { throw SetupFailure.incompatibleVersion }
        self.root = root
        imageSize = release.imageSize
    }

    enum Step: String, Decodable {
        case creating, starting, installing, checking
    }

    private struct Event: Decodable {
        let version: Int
        let operationId: String
        let targetId: String
        let type: String
        let step: Step?
        let diskPercent: Int?
        let permission: Permission?
        let cursorVerified: Bool?
        let code: SetupFailure?
    }

    @concurrent
    func run(
        _ operation: Operation,
        progress: @MainActor @Sendable (Step, Int?, Process) -> Void = { _, _, _ in }
    )
        async throws -> Permission?
    {
        let decoder = JSONDecoder()
        let id = UUID().uuidString
        let process = Process()
        let output = Pipe()
        process.executableURL = root.appending(path: "scripts/voiceover-hosted")
        process.arguments = ["--jsonl", "1", id] + operation.arguments + ["--preview"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        var terminal: Event?
        var line = Data()
        for try await byte in output.fileHandleForReading.bytes {
            guard terminal == nil, line.count < 4096 else { throw SetupFailure.runtimeUnavailable }
            if byte != 0x0A {
                line.append(byte)
                continue
            }
            let event = try decoder.decode(Event.self, from: line)
            line.removeAll(keepingCapacity: true)
            guard event.version == 1, event.operationId == id,
                event.targetId == "accesslint-voiceover-hosted"
            else { throw SetupFailure.runtimeUnavailable }
            if event.type == "progress", let step = event.step {
                if let percent = event.diskPercent,
                    step != .creating || !(0...100).contains(percent)
                {
                    throw SetupFailure.runtimeUnavailable
                }
                await progress(step, event.diskPercent, process)
            } else {
                terminal = event
            }
        }
        process.waitUntilExit()
        guard line.isEmpty, let result = terminal, process.terminationReason == .exit else {
            throw SetupFailure.runtimeUnavailable
        }
        if result.type == "failed", let code = result.code { throw code }
        guard process.terminationStatus == 0, result.code == nil else {
            throw SetupFailure.runtimeUnavailable
        }
        switch result.type {
        case "permissionRequired":
            guard let permission = result.permission else { throw SetupFailure.runtimeUnavailable }
            return permission
        case "completed" where result.cursorVerified == true && result.permission == nil:
            return nil
        default:
            throw SetupFailure.runtimeUnavailable
        }
    }
}

#if !PROBE
    @MainActor
    private final class AppUpdates: NSObject, SPUUpdaterDelegate {
        private lazy var controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        private var pendingCheck: CheckedContinuation<Void, Never>?

        func check() async {
            guard controller.updater.canCheckForUpdates else { return }
            await withCheckedContinuation { continuation in
                pendingCheck = continuation
                controller.checkForUpdates(nil)
            }
        }

        func updater(
            _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
            error: (any Error)?
        ) {
            pendingCheck?.resume()
            pendingCheck = nil
        }
    }

    @MainActor
    private final class SetupPanel: NSPanel {
        private let indicator = NSProgressIndicator()
        private let amount = NSTextField(labelWithString: "")
        private let percentage = NSTextField(labelWithString: "")
        private let imageSize: Runtime.ImageSize?
        private let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
        private var launcher: Process?
        private(set) var cancelRequested = false

        init(imageSize: Runtime.ImageSize?) {
            self.imageSize = imageSize
            super.init(
                contentRect: NSRect(x: 0, y: 0, width: 446, height: 86),
                styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false)
            title = "Checking the virtual Mac…"
            indicator.frame = NSRect(x: 20, y: 33, width: 296, height: 20)
            indicator.isIndeterminate = true
            indicator.maxValue = 100
            indicator.setAccessibilityLabel("Setup progress")
            contentView?.addSubview(indicator)
            indicator.startAnimation(nil)
            amount.frame = NSRect(x: 20, y: 16, width: 225, height: 18)
            amount.textColor = .secondaryLabelColor
            percentage.frame = NSRect(x: 250, y: 16, width: 66, height: 18)
            percentage.alignment = .right
            percentage.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            contentView?.addSubview(amount)
            contentView?.addSubview(percentage)
            cancelButton.frame = NSRect(x: 334, y: 26, width: 98, height: 34)
            cancelButton.target = self
            cancelButton.action = #selector(cancelSetup)
            cancelButton.keyEquivalent = "\u{1b}"
            contentView?.addSubview(cancelButton)
            center()
        }

        func update(_ step: Runtime.Step, diskPercent: Int?, process: Process) {
            if launcher == nil {
                launcher = process
                if cancelRequested { interruptLauncher() }
            }
            guard !cancelRequested else { return }
            if let diskPercent {
                if indicator.isIndeterminate {
                    indicator.stopAnimation(nil)
                    indicator.isIndeterminate = false
                    indicator.frame.origin.y = 42
                    indicator.setAccessibilityLabel("macOS download")
                }
                title =
                    diskPercent == 100
                    ? "Finishing the download…" : "Downloading macOS…"
                indicator.doubleValue = Double(diskPercent)
                amount.stringValue = imageSize?.status(at: diskPercent) ?? "macOS disk image"
                percentage.stringValue = "\(diskPercent)%"
                return
            }
            if !indicator.isIndeterminate {
                indicator.isIndeterminate = true
                indicator.frame.origin.y = 33
                indicator.setAccessibilityLabel("Setup progress")
                indicator.startAnimation(nil)
                amount.stringValue = ""
                percentage.stringValue = ""
            }
            title =
                switch step {
                case .creating: "Preparing macOS…"
                case .starting: "Starting the virtual Mac…"
                case .installing: "Installing VoiceOver tools…"
                case .checking: "Checking permissions…"
                }
        }

        @objc private func cancelSetup() {
            cancelRequested = true
            cancelButton.isEnabled = false
            title = "Canceling setup…"
            interruptLauncher()
        }

        private func interruptLauncher() {
            if let launcher, launcher.isRunning {
                kill(launcher.processIdentifier, SIGUSR1)
            }
        }
    }
#endif

@main
@MainActor
private enum HostedSetup {
    #if PROBE
        static func main() async {
            do {
                let (runtime, operation) = try probe()
                print(try await runtime.run(operation)?.rawValue ?? "verified")
            } catch {
                let failure = error as? SetupFailure ?? .runtimeUnavailable
                FileHandle.standardError.write(Data((failure.rawValue + "\n").utf8))
                exit(failure == .invalidArguments ? 2 : 1)
            }
        }

        private static func probe() throws -> (Runtime, Operation) {
            var arguments = CommandLine.arguments.dropFirst()
            guard let path = arguments.popFirst(), path.hasPrefix("/") else {
                throw SetupFailure.invalidArguments
            }
            let runtime = try Runtime(root: URL(filePath: path))
            let operation: Operation
            switch arguments.popFirst() {
            case "setup": operation = .setup
            case "verify": operation = .verify
            case "authorize":
                guard let name = arguments.popFirst(), let permission = Permission(rawValue: name)
                else { throw SetupFailure.invalidArguments }
                operation = .authorize(permission)
            default: throw SetupFailure.invalidArguments
            }
            guard arguments.isEmpty else { throw SetupFailure.invalidArguments }
            return (runtime, operation)
        }
    #else
        static func main() {
            guard CommandLine.arguments.count == 1 else { exit(2) }
            let application = NSApplication.shared
            application.setActivationPolicy(.regular)
            Task {
                await prepare()
                application.terminate(nil)
            }
            application.run()
        }

        @discardableResult
        private static func ask(
            _ title: String, _ detail: String, _ buttons: String?...
        )
            -> NSApplication.ModalResponse
        {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = detail
            for case let button? in buttons { alert.addButton(withTitle: button) }
            NSApp.activate()
            return alert.runModal()
        }

        private static func confirmDownload(_ size: String) async -> Bool {
            let updates =
                Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") == nil
                ? nil : AppUpdates()
            while true {
                switch ask(
                    "Download macOS virtual machine?",
                    "Screen Reader Lab will install a macOS virtual machine on this device so that VoiceOver can run in an isolated environment.\n\n\(size)",
                    "Download", "Cancel", updates == nil ? nil : "Check for Updates…")
                {
                case .alertFirstButtonReturn: return true
                case .alertThirdButtonReturn: await updates?.check()
                default: return false
                }
            }
        }

        private static func prepare() async {
            do {
                guard let root = Bundle.main.resourceURL?.appending(path: "Runtime") else {
                    throw SetupFailure.runtimeUnavailable
                }
                let runtime = try Runtime(root: root)
                let size =
                    runtime.imageSize?.downloadDescription ?? "The download is tens of gigabytes."
                guard await confirmDownload(size) else { return }
                var operation = Operation.setup
                while let permission = try await run(runtime, operation) {
                    let request =
                        permission == .appleScript ? "Open VoiceOver Utility" : "Request Access"
                    switch ask(
                        permission.title, permission.instruction, request, "Check Again", "Cancel")
                    {
                    case .alertFirstButtonReturn: operation = .authorize(permission)
                    case .alertSecondButtonReturn: operation = .verify
                    default: return
                    }
                }
                ask("VoiceOver is ready", "Pair with AccessLint to start testing.", "Done")
            } catch SetupFailure.cancelled {
                ask("Setup canceled", SetupFailure.cancelled.guidance, "Close")
            } catch {
                let failure = error as? SetupFailure ?? .runtimeUnavailable
                ask("Couldn’t finish setup", failure.guidance, "Close")
            }
        }

        private static func run(_ runtime: Runtime, _ operation: Operation) async throws
            -> Permission?
        {
            let panel = SetupPanel(imageSize: runtime.imageSize)
            panel.makeKeyAndOrderFront(nil)
            defer { panel.orderOut(nil) }
            let permission = try await runtime.run(operation, progress: panel.update)
            if panel.cancelRequested { throw SetupFailure.cancelled }
            return permission
        }
    #endif
}
