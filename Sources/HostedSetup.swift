import Foundation

#if !PROBE
    import AppKit
    import Sparkle
#endif

private let observerName =
    Bundle.main.object(forInfoDictionaryKey: "ObserverName") as? String
    ?? "Screen Reader Lab observer"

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

    private static let passwordHint =
        "If the virtual Mac asks for an administrator password, the default is “admin”."

    var instruction: String {
        switch self {
        case .automation:
            "\(observerName) needs Automation to send commands to VoiceOver and read its announcements during tests.\n\nOn the virtual Mac, open System Settings → Privacy & Security → Automation. Under \(observerName), turn on VoiceOver."
        case .accessibility:
            "\(observerName) uses Accessibility to check which Safari window has focus and interact with the test page.\n\nIn the virtual Mac, open System Settings → Privacy & Security → Accessibility. If you don’t see Accessibility, choose Device Control and Data Access. Turn on \(observerName).\n\n\(Self.passwordHint)"
        case .appleScript:
            "\(observerName) uses AppleScript to move the VoiceOver cursor and activate items on the page.\n\nOn the virtual Mac, open VoiceOver Utility → General. Turn on “Allow VoiceOver to be controlled with AppleScript.”\n\n\(Self.passwordHint)"
        case .screenRecording:
            "\(observerName) needs Screen Recording to show Safari and the VoiceOver cursor in live previews. Setup requires this access even if you don’t plan to watch tests.\n\nOn the virtual Mac, open System Settings → Privacy & Security → Screen & System Audio Recording. Turn on \(observerName).\n\n\(Self.passwordHint)"
        }
    }
}

private enum Operation: Equatable {
    enum SyncAction {
        case inspect, start, resume, renew
    }

    case sync(SyncAction, request: Permission? = nil)
    case setup, verify, connect
    case authorize(Permission)

    var isSync: Bool {
        if case .sync = self { return true }
        return false
    }

    func recheck(request: Permission? = nil) -> Self {
        if case .sync(let action, _) = self {
            return .sync(action == .resume ? .resume : .inspect, request: request)
        }
        if let request { return .authorize(request) }
        return .verify
    }

    func arguments(build: String) -> [String] {
        switch self {
        case .sync(let action, let permission):
            var args = ["sync", build]
            if action == .start { args.append("--start") }
            if action == .resume { args.append("--resume") }
            if action == .renew { args.append("--renew") }
            if let permission { args += ["--request", permission.rawValue] }
            return args
        case .setup: return ["setup"]
        case .verify: return ["verify"]
        case .connect: return ["connect", "--build", build]
        case .authorize(let permission): return ["authorize", permission.rawValue]
        }
    }
}

private struct Pairing {
    static let approvalURL = URL(string: "https://app.accesslint.com/settings/voiceover_workers")!
    static let chatSetupURL = approvalURL.appending(path: "chat")
    let userCode: String
    let expiresAt: Date

    init(userCode: String?, expiresAt: Int64?, verificationURL: String?) throws {
        guard let userCode, userCode.wholeMatch(of: /[A-Z0-9]{8}/) != nil,
            let expiresAt, verificationURL == Self.approvalURL.absoluteString
        else { throw SetupFailure.runtimeUnavailable }
        self.userCode = userCode
        self.expiresAt = Date(timeIntervalSince1970: Double(expiresAt) / 1000)
        let remaining = self.expiresAt.timeIntervalSinceNow
        guard remaining > 0 else { throw SetupFailure.pairingExpired }
        guard remaining <= 605 else { throw SetupFailure.runtimeUnavailable }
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
    case workerUnknown = "worker_unknown"
    case updateFailed = "update_failed"
    case updateRolledBack = "update_rolled_back"
    case recoveryRequired = "recovery_required"
    case desktopUnavailable = "desktop_unavailable"
    case testActive = "test_active"
    case cleanupSafari = "cleanup_safari"
    case cleanupRequired = "cleanup_required"
    case serviceNotPaused = "service_not_paused"
    case safariUnavailable = "safari_unavailable"
    case preparationFailed = "preparation_failed"
    case permissionCheckFailed = "permission_check_failed"
    case pairingDenied = "pairing_denied"
    case pairingExpired = "pairing_expired"
    case pairingRevoked = "pairing_revoked"
    case pairingFailed = "pairing_failed"
    case serviceStartFailed = "service_start_failed"
    case connectionUnconfirmed = "connection_unconfirmed"
    case tunnelDNSUnavailable = "tunnel_dns_unavailable"

    var desktopTitle: String? {
        switch self {
        case .testActive: "A VoiceOver test is running"
        case .cleanupSafari: "Quit Safari inside the virtual Mac"
        case .cleanupRequired: "A previous session didn’t finish cleanup"
        case .desktopUnavailable: "The virtual Mac desktop is unavailable"
        case .lifecycleBusy: "Another setup task is running"
        default: nil
        }
    }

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
        case .guestUnavailable:
            "The virtual Mac isn’t responding. Wait for its desktop to appear, then try again."
        case .workerUnavailable:
            "Screen Reader Lab couldn’t find the matching VoiceOver tools on your virtual Mac. Try again to check for an update."
        case .workerUnknown:
            "The virtual Mac is using a newer or unrecognized service. Check for an update to Screen Reader Lab."
        case .updateFailed:
            "Screen Reader Lab couldn’t install the update on the virtual Mac. Check the available disk space and try again."
        case .updateRolledBack:
            "The update failed. The previous version is running on your virtual Mac."
        case .recoveryRequired:
            "Screen Reader Lab couldn’t verify the service after the update. Try again to recover the existing connection."
        case .preparationFailed:
            "Screen Reader Lab couldn’t prepare the VoiceOver tools. Check the virtual Mac and try again."
        case .desktopUnavailable:
            "Screen Reader Lab couldn’t confirm the desktop is free. If you started a test in ChatGPT or Claude, end that session. Then choose Check Again."
        case .testActive:
            "A test is using Safari and VoiceOver inside the virtual Mac. Finish the test in the app that started it, then choose Check Again."
        case .cleanupSafari:
            "The virtual Mac restarted during a session. Save any work and quit Safari inside the virtual Mac, then choose Check Again. You can leave Safari open on this Mac."
        case .cleanupRequired:
            "Screen Reader Lab couldn’t verify that the last session ended safely. Choose Check Again. If this keeps happening, contact AccessLint support."
        case .serviceNotPaused:
            "After testing ends, pause the hosted service and try again."
        case .safariUnavailable:
            "Quit Safari on the virtual Mac, then try again."
        case .permissionCheckFailed:
            "On the virtual Mac, turn on VoiceOver. Check \(observerName) in System Settings → Privacy & Security and AppleScript control in VoiceOver Utility → General. Then try again."
        case .pairingDenied:
            "AccessLint denied the request. Try again to get a new verification code."
        case .pairingExpired:
            "The verification code expired. Try again to get a new code."
        case .pairingRevoked:
            "AccessLint no longer recognizes this Mac’s pairing. Pair again to get a new code and approve websites for your existing virtual Mac."
        case .pairingFailed:
            "Check your internet connection and try again. If AccessLint shows a tunnel error, choose Retry provisioning there first."
        case .serviceStartFailed:
            "AccessLint approved this Mac, but the service couldn’t start. Check the virtual Mac and try again."
        case .connectionUnconfirmed:
            "AccessLint couldn’t reach this Mac. Check your internet connection and keep the virtual Mac signed in."
        case .tunnelDNSUnavailable:
            "This Mac is paired, but the virtual Mac can’t look up its new AccessLint address in DNS yet. Keep the virtual Mac signed in and check again in a few minutes."
        }
    }
}

private struct Runtime {
    let root: URL
    let build: String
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
        let supportsWorkerSync: Bool?
        let supportsPairingRenewal: Bool?
        let imageSize: ImageSize?
    }

    init(root: URL, build: String) throws {
        guard build.wholeMatch(of: /[1-9][0-9]{0,14}/) != nil else {
            throw SetupFailure.invalidArguments
        }
        let manifest = try Data(contentsOf: root.appending(path: "release.json"))
        let release = try JSONDecoder().decode(Release.self, from: manifest)
        guard release.interfaceVersion == 1, release.supportsWorkerSync == true,
            release.supportsPairingRenewal == true
        else {
            throw SetupFailure.incompatibleVersion
        }
        self.root = root
        self.build = build
        imageSize = release.imageSize
    }

    enum Step: String, Decodable {
        case creating, starting, installing, updating, checking, pairing, provisioning, connecting
    }

    enum SyncState: String, Decodable {
        case absent, stopped, paused, unpaired, busy, connected
    }

    enum Update {
        case progress(Step, Int?)
        case pairing(Pairing)
    }

    enum Outcome {
        case sync(SyncState)
        case permissionRequired(Permission)
        case verified, connected
    }

    private func launch(_ process: Process) throws -> AsyncStream<Int32> {
        let (statuses, continuation) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            if finished.terminationReason == .exit {
                continuation.yield(finished.terminationStatus)
            }
            continuation.finish()
        }
        try process.run()
        return statuses
    }

    @concurrent
    func stopVirtualMac() async -> Bool {
        let process = Process()
        process.executableURL = root.appending(path: "scripts/screen-reader-lab")
        process.arguments = ["hosted", "stop"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            var exitStatus = try launch(process).makeAsyncIterator()
            return await exitStatus.next() == 0
        } catch {
            return false
        }
    }

    private struct Event: Decodable {
        let version: Int
        let operationId: String
        let targetId: String
        let type: String
        let state: SyncState?
        let step: Step?
        let diskPercent: Int?
        let permission: Permission?
        let cursorVerified: Bool?
        let userCode: String?
        let expiresAt: Int64?
        let verificationURL: String?
        let connected: Bool?
        let code: SetupFailure?
        let reason: String?
    }

    @MainActor
    func run(
        _ operation: Operation,
        retryWhenBusy: (SetupFailure) async -> Bool,
        update: @MainActor @Sendable (Update, Process) -> Void
    )
        async throws -> Outcome
    {
        var next = operation
        var retriesRemaining = 12
        while true {
            let busy: SetupFailure
            do {
                let outcome = try await invoke(next, update: update)
                guard case .sync(.busy) = outcome else { return outcome }
                busy = .desktopUnavailable
            } catch let failure as SetupFailure {
                guard next.isSync,
                    [.lifecycleBusy, .desktopUnavailable, .testActive].contains(failure)
                else {
                    throw failure
                }
                busy = failure
            }
            guard next != .sync(.renew), retriesRemaining > 0 else { throw busy }
            guard await retryWhenBusy(busy) else { return .sync(.busy) }
            retriesRemaining -= 1
            next = next.recheck()
        }
    }

    @concurrent
    private func invoke(
        _ operation: Operation,
        update: @MainActor @Sendable (Update, Process) -> Void
    )
        async throws -> Outcome
    {
        let decoder = JSONDecoder()
        let id = UUID().uuidString
        let process = Process()
        let output = Pipe()
        process.executableURL = root.appending(path: "scripts/screen-reader-lab")
        process.arguments =
            ["hosted", "--jsonl", "1", id] + operation.arguments(build: build) + ["--preview"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        var exitStatus = try launch(process).makeAsyncIterator()
        defer {
            if process.isRunning { kill(process.processIdentifier, SIGUSR1) }
        }
        var terminal: Event?
        var step: Step?
        var receivedCode = false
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
                event.targetId == "accesslint-voiceover-hosted",
                event.type == "sync" || event.state == nil
            else { throw SetupFailure.runtimeUnavailable }
            switch event.type {
            case "progress":
                guard let next = event.step else { throw SetupFailure.runtimeUnavailable }
                if let percent = event.diskPercent,
                    next != .creating || !(0...100).contains(percent)
                {
                    throw SetupFailure.runtimeUnavailable
                }
                switch next {
                case .pairing, .provisioning:
                    guard operation == .connect else { throw SetupFailure.runtimeUnavailable }
                case .connecting:
                    guard operation == .connect || operation.isSync else {
                        throw SetupFailure.runtimeUnavailable
                    }
                case .updating:
                    guard operation.isSync else { throw SetupFailure.runtimeUnavailable }
                case .creating:
                    guard operation == .setup else { throw SetupFailure.runtimeUnavailable }
                default: break
                }
                step = next
                await update(.progress(next, event.diskPercent), process)
            case "pairing":
                guard operation == .connect, step == .pairing, !receivedCode else {
                    throw SetupFailure.runtimeUnavailable
                }
                let pairing = try Pairing(
                    userCode: event.userCode, expiresAt: event.expiresAt,
                    verificationURL: event.verificationURL)
                receivedCode = true
                await update(.pairing(pairing), process)
            case "sync", "permissionRequired", "completed", "failed":
                terminal = event
            default:
                throw SetupFailure.runtimeUnavailable
            }
        }
        guard let status = await exitStatus.next(), line.isEmpty, let result = terminal else {
            throw SetupFailure.runtimeUnavailable
        }
        if result.type == "failed", let code = result.code {
            if code == .connectionUnconfirmed, result.reason == "dns" {
                throw SetupFailure.tunnelDNSUnavailable
            }
            throw code
        }
        guard status == 0, result.code == nil else {
            throw SetupFailure.runtimeUnavailable
        }
        switch result.type {
        case "sync":
            guard operation.isSync, let state = result.state, result.permission == nil,
                (state == .connected) == (step == .connecting)
            else { throw SetupFailure.runtimeUnavailable }
            return .sync(state)
        case "permissionRequired":
            guard let permission = result.permission else { throw SetupFailure.runtimeUnavailable }
            return .permissionRequired(permission)
        case "completed" where result.permission == nil && !operation.isSync:
            if operation == .connect, step == .connecting, result.connected == true {
                return .connected
            }
            if operation != .connect, result.cursorVerified == true {
                return .verified
            }
            throw SetupFailure.runtimeUnavailable
        default:
            throw SetupFailure.runtimeUnavailable
        }
    }
}

#if !PROBE
    extension SPUUpdater: UpdatePreferences {}

    @MainActor
    private class SetupWindow: NSWindow {
        private static weak var current: SetupWindow?
        private(set) static var hiddenByUser = false

        init(size: NSSize = .zero) {
            super.init(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false)
            isReleasedWhenClosed = false
            contentMinSize = size
        }

        func install(_ stack: NSStackView, instructions: NSTextField, width: CGFloat) {
            guard let contentView else { return }
            let padding = stack.edgeInsets.left + stack.edgeInsets.right
            instructions.preferredMaxLayoutWidth = width
            stack.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                instructions.widthAnchor.constraint(greaterThanOrEqualToConstant: width),
                instructions.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -padding),
            ])
            contentMinSize = NSSize(width: width + padding, height: stack.fittingSize.height)
            setContentSize(contentMinSize)
            center()
        }

        override func makeKeyAndOrderFront(_ sender: Any?) {
            Self.current = self
            if !Self.hiddenByUser { super.makeKeyAndOrderFront(sender) }
        }

        func withdraw() {
            if Self.current === self {
                if isMiniaturized { Self.hiddenByUser = true }
                Self.current = nil
            }
            orderOut(nil)
        }

        override func close() {
            if Self.current === self { Self.hiddenByUser = true }
            super.close()
        }

        static func reopen() -> Bool {
            guard let current else { return false }
            hiddenByUser = false
            if NSApp.isHidden { NSApp.unhide(nil) }
            if current.isMiniaturized { current.deminiaturize(nil) }
            current.makeKeyAndOrderFront(nil)
            return true
        }
    }

    @MainActor
    private final class AppUpdates: NSObject, SPUUpdaterDelegate {
        private(set) lazy var controller = SPUStandardUpdaterController(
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
    private final class SetupPrompt: SetupWindow {
        enum Response {
            case choice(NSApplication.ModalResponse)
            case checkForUpdates, stopVirtualMac
        }

        private var response: CheckedContinuation<Response, Never>?

        init(title: String, detail: String, buttons: [String]) {
            super.init()
            self.title = title
            let actions = NSStackView(views: [NSView()])
            for (index, label) in buttons.enumerated().reversed() {
                let button = SetupButton(title: label, target: self, action: #selector(choose))
                button.tag = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + index
                if index == 0 {
                    button.keyEquivalent = "\r"
                    button.keyEquivalentModifierMask = []
                    initialFirstResponder = button
                }
                actions.addArrangedSubview(button)
            }
            let instructions = NSTextField(wrappingLabelWithString: detail)
            let width = max(406, actions.fittingSize.width)
            let stack = NSStackView(views: [instructions, actions])
            actions.widthAnchor.constraint(equalTo: instructions.widthAnchor).isActive = true
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 20
            stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
            install(stack, instructions: instructions, width: width)
            recalculateKeyViewLoop()
        }

        func present() async -> Response {
            defer { withdraw() }
            return await withCheckedContinuation { continuation in
                response = continuation
                if !Self.hiddenByUser { NSApp.activate() }
                makeKeyAndOrderFront(nil)
            }
        }

        @objc private func choose(_ sender: NSButton) {
            finish(.choice(NSApplication.ModalResponse(rawValue: sender.tag)))
        }

        override func cancelOperation(_ sender: Any?) {
            finish(.choice(.cancel))
        }

        func finish(_ result: Response) {
            response?.resume(returning: result)
            response = nil
        }
    }

    @MainActor
    private final class PairingPanel: SetupWindow {
        private let pairing: Pairing
        private let cancelButton: SetupButton
        private let code = VerificationCodeField(labelWithString: "")
        private let expiry = NSTextField(labelWithString: "")
        private let copyButton = SetupButton(title: "Copy", target: nil, action: nil)
        private let openButton = SetupButton(title: "Open AccessLint", target: nil, action: nil)
        private var copiedChange: Int?
        private var expiration: Task<Void, Never>?

        private final class VerificationCodeField: NSTextField {
            override func accessibilityValue() -> String? {
                stringValue.map(String.init).joined(separator: " ")
            }
        }

        init(_ pairing: Pairing, cancel: NSButton) {
            cancelButton = SetupButton(
                title: "Cancel", target: cancel.target, action: cancel.action)
            self.pairing = pairing
            super.init()
            title = "Connect to AccessLint"
            let instructions = NSTextField(
                wrappingLabelWithString:
                    "Enter this code in AccessLint. Choose a workspace, name this Mac, and approve the websites you want to test."
            )
            let width: CGFloat = 390
            code.stringValue = pairing.userCode
            code.font = .monospacedSystemFont(ofSize: 26, weight: .medium)
            code.setAccessibilityLabel("Verification code")
            copyButton.target = self
            copyButton.action = #selector(copyCode)
            copyButton.keyEquivalent = "c"
            copyButton.keyEquivalentModifierMask = .command
            copyButton.setAccessibilityLabel("Copy verification code")
            expiry.stringValue =
                "Expires at \(pairing.expiresAt.formatted(date: .omitted, time: .standard))"
            expiry.textColor = .secondaryLabelColor
            openButton.target = self
            openButton.action = #selector(openAccessLint)
            openButton.keyEquivalent = "\r"
            openButton.keyEquivalentModifierMask = []
            cancelButton.keyEquivalent = "\u{1b}"
            cancelButton.keyEquivalentModifierMask = []
            let row = NSStackView(views: [code, copyButton])
            let actions = NSStackView(views: [NSView(), cancelButton, openButton])
            let stack = NSStackView(views: [instructions, row, expiry, actions])
            actions.widthAnchor.constraint(equalTo: instructions.widthAnchor).isActive = true
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 12
            stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
            install(stack, instructions: instructions, width: width)
            expiration = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, pairing.expiresAt.timeIntervalSinceNow)))
                guard !Task.isCancelled else { return }
                self?.expire()
            }
            initialFirstResponder = copyButton
            copyButton.nextKeyView = openButton
            openButton.nextKeyView = cancelButton
            cancelButton.nextKeyView = copyButton
        }

        @objc private func copyCode() {
            guard pairing.expiresAt > Date.now else { return expire() }
            let clipboard = NSPasteboard.general
            clipboard.prepareForNewContents(with: .currentHostOnly)
            if clipboard.setString(pairing.userCode, forType: .string) {
                copiedChange = clipboard.changeCount
                copyButton.title = "Copied"
                announce("Verification code copied")
            }
        }

        @objc private func openAccessLint() {
            guard pairing.expiresAt > Date.now else { return expire() }
            if !NSWorkspace.shared.open(Pairing.approvalURL) {
                expiry.stringValue = "Visit app.accesslint.com → Settings → Connect a Mac."
                announce(expiry.stringValue)
            }
        }

        private func announce(_ message: String) {
            NSAccessibility.post(
                element: self, notification: .announcementRequested,
                userInfo: [
                    .announcement: message,
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                ])
        }

        private func clearClipboard() {
            if let copiedChange, NSPasteboard.general.changeCount == copiedChange {
                NSPasteboard.general.clearContents()
            }
            copiedChange = nil
        }

        private func expire() {
            guard copyButton.isEnabled else { return }
            clearClipboard()
            code.stringValue = ""
            copyButton.isEnabled = false
            openButton.isEnabled = false
            expiry.stringValue = "This code has expired."
            initialFirstResponder = cancelButton
            makeFirstResponder(cancelButton)
            announce(expiry.stringValue)
        }

        func dismiss() {
            expiration?.cancel()
            clearClipboard()
            withdraw()
        }
    }

    @MainActor
    private final class SetupPanel: SetupWindow {
        private let indicator = NSProgressIndicator()
        private let amount = NSTextField(labelWithString: "")
        private let percentage = NSTextField(labelWithString: "")
        private let imageSize: Runtime.ImageSize?
        private let cancelButton = SetupButton(title: "Cancel", target: nil, action: nil)
        private var launcher: Process?
        private var retry: Task<Void, Never>?
        private var approval: PairingPanel?
        private(set) var cancelRequested = false

        init(imageSize: Runtime.ImageSize?) {
            self.imageSize = imageSize
            let size = NSSize(width: 446, height: 86)
            super.init(size: size)
            let controls = NSView(frame: NSRect(origin: .zero, size: size))
            controls.autoresizingMask = [.width, .minYMargin, .maxYMargin]
            contentView?.addSubview(controls)
            indicator.autoresizingMask = .width
            amount.autoresizingMask = .width
            percentage.autoresizingMask = .minXMargin
            cancelButton.autoresizingMask = .minXMargin
            title = "Checking the virtual Mac…"
            indicator.frame = NSRect(x: 20, y: 33, width: 296, height: 20)
            indicator.isIndeterminate = true
            indicator.maxValue = 100
            indicator.setAccessibilityLabel("Setup progress")
            controls.addSubview(indicator)
            indicator.startAnimation(nil)
            amount.frame = NSRect(x: 20, y: 16, width: 225, height: 18)
            amount.textColor = .secondaryLabelColor
            percentage.frame = NSRect(x: 250, y: 16, width: 66, height: 18)
            percentage.alignment = .right
            percentage.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            controls.addSubview(amount)
            controls.addSubview(percentage)
            cancelButton.frame = NSRect(x: 334, y: 26, width: 98, height: 34)
            cancelButton.target = self
            cancelButton.action = #selector(cancelSetup)
            cancelButton.keyEquivalentModifierMask = []
            cancelButton.keyEquivalent = "\u{1b}"
            controls.addSubview(cancelButton)
            center()
            initialFirstResponder = cancelButton
        }

        func dismiss() {
            approval?.dismiss()
            withdraw()
        }

        func waitForIdle(_ reason: SetupFailure, menu: ApplicationMenu, updates: AppUpdates?) async
            -> Bool
        {
            guard !cancelRequested else { return false }
            launcher = nil
            title = reason.desktopTitle ?? "Waiting for the virtual Mac…"
            indicator.setAccessibilityLabel(title)
            amount.stringValue = "Checking again in a few seconds."
            cancelButton.isEnabled = true
            cancelButton.title = "Later"
            let delay = Task<Void, Never> {
                try? await Task.sleep(for: .seconds(5))
            }
            retry = delay
            if updates != nil {
                menu.checkForUpdates = { delay.cancel() }
            }
            await delay.value
            menu.checkForUpdates = nil
            retry = nil
            amount.stringValue = ""
            if delay.isCancelled && !cancelRequested {
                withdraw()
                menu.cancelSetup = nil
                await updates?.check()
                menu.cancelSetup = quit
                makeKeyAndOrderFront(nil)
            }
            return !cancelRequested
        }

        func update(_ update: Runtime.Update, process: Process) {
            if launcher == nil {
                launcher = process
                if cancelRequested { interruptLauncher() }
            }
            guard !cancelRequested else {
                if case .progress(.connecting, _) = update { interruptLauncher() }
                return
            }
            switch update {
            case .pairing(let pairing):
                withdraw()
                approval = PairingPanel(pairing, cancel: cancelButton)
                approval?.makeKeyAndOrderFront(nil)
            case .progress(let step, let diskPercent):
                if let approval {
                    approval.dismiss()
                    self.approval = nil
                    makeKeyAndOrderFront(nil)
                }
                showProgress(step, diskPercent: diskPercent)
            }
        }

        private func showProgress(_ step: Runtime.Step, diskPercent: Int?) {
            cancelButton.isEnabled = step != .updating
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
                indicator.startAnimation(nil)
                amount.stringValue = ""
                percentage.stringValue = ""
            }
            title =
                switch step {
                case .creating: "Preparing macOS…"
                case .starting: "Starting the virtual Mac…"
                case .installing: "Installing VoiceOver tools…"
                case .updating: "Updating Screen Reader Lab on your virtual Mac…"
                case .checking: "Checking the virtual Mac…"
                case .pairing: "Requesting a verification code…"
                case .provisioning: "Mac approved. Setting up the connection…"
                case .connecting: "Checking the connection to AccessLint…"
                }
            indicator.setAccessibilityLabel(title)
            cancelButton.title =
                step == .provisioning || step == .connecting ? "Stop Waiting" : "Cancel"
        }

        private var stopWaiting: (() -> Void)?

        func showStopping(stopWaiting: @escaping () -> Void) {
            self.stopWaiting = stopWaiting
            title = "Stopping the virtual Mac…"
            cancelButton.title = "Stop Waiting"
            cancelButton.action = #selector(endWait)
            makeKeyAndOrderFront(nil)
        }

        @objc private func endWait() {
            stopWaiting?()
        }

        func quit() {
            cancelSetup()
            cancelRequested = true
        }

        @objc private func cancelSetup() {
            guard cancelButton.isEnabled else { return }
            cancelRequested = true
            retry?.cancel()
            if let approval {
                approval.dismiss()
                self.approval = nil
                makeKeyAndOrderFront(nil)
            }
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

    @MainActor
    private final class SetupButton: NSButton {
        override var acceptsFirstResponder: Bool { isEnabled }
    }
#endif

@main
@MainActor
private enum HostedSetup {
    #if PROBE
        static func main() async {
            alarm(10)
            do {
                let (runtime, operation) = try await probe()
                let outcome = try await runtime.run(
                    operation,
                    retryWhenBusy: { _ in true },
                    update: { update, _ in
                        if case .pairing = update { print("pairing") }
                    }
                )
                switch outcome {
                case .sync(let state): print(state.rawValue)
                case .permissionRequired(let permission): print(permission.rawValue)
                case .verified: print("verified")
                case .connected: print("connected", Pairing.chatSetupURL.absoluteString)
                }
            } catch {
                let failure = error as? SetupFailure ?? .runtimeUnavailable
                FileHandle.standardError.write(Data((failure.rawValue + "\n").utf8))
                exit(failure == .invalidArguments ? 2 : 1)
            }
        }

        private static func probe() async throws -> (Runtime, Operation) {
            var arguments = CommandLine.arguments.dropFirst()
            guard let path = arguments.popFirst(), path.hasPrefix("/") else {
                throw SetupFailure.invalidArguments
            }
            guard let build = arguments.popFirst() else { throw SetupFailure.invalidArguments }
            let runtime = try Runtime(root: URL(filePath: path), build: build)
            let operation: Operation
            switch arguments.popFirst() {
            case "stop" where arguments.isEmpty:
                exit(await runtime.stopVirtualMac() ? 0 : 1)
            case "sync":
                var sync = Operation.sync(.inspect)
                if arguments.first == "--start" {
                    arguments.removeFirst()
                    sync = .sync(.start)
                } else if arguments.first == "--renew" {
                    arguments.removeFirst()
                    sync = .sync(.renew)
                } else {
                    if arguments.first == "--resume" {
                        arguments.removeFirst()
                        sync = .sync(.resume)
                    }
                    if arguments.first == "--request" {
                        arguments.removeFirst()
                        guard let name = arguments.popFirst(),
                            let permission = Permission(rawValue: name)
                        else { throw SetupFailure.invalidArguments }
                        sync = sync.recheck(request: permission)
                    }
                }
                operation = sync
            case "setup": operation = .setup
            case "verify": operation = .verify
            case "connect": operation = .connect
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
        private static let menu = ApplicationMenu(websites: Pairing.approvalURL)
        private static var runningMac: Runtime?

        static func main() {
            guard CommandLine.arguments.count == 1 else { exit(2) }
            let application = NSApplication.shared
            application.setActivationPolicy(.regular)
            menu.reopenSetup = SetupWindow.reopen
            menu.install(in: application)
            Task {
                menu.updatePreferences = updates?.controller.updater
                await prepare()
                if menu.quitRequested {
                    application.reply(toApplicationShouldTerminate: true)
                } else {
                    application.terminate(nil)
                }
            }
            application.run()
        }

        @discardableResult
        private static func ask(
            _ title: String, _ detail: String, _ buttons: String...
        )
            async -> NSApplication.ModalResponse
        {
            while !menu.quitRequested {
                let prompt = SetupPrompt(title: title, detail: detail, buttons: buttons)
                if updates != nil {
                    menu.checkForUpdates = { prompt.finish(.checkForUpdates) }
                }
                if runningMac != nil {
                    menu.stopVirtualMac = { prompt.finish(.stopVirtualMac) }
                }
                let response = await prompt.present()
                menu.checkForUpdates = nil
                menu.stopVirtualMac = nil
                switch response {
                case .choice(let choice): return choice
                case .checkForUpdates: await updates?.check()
                case .stopVirtualMac:
                    if let runningMac, await confirmStop(runningMac) { return .cancel }
                }
            }
            return .cancel
        }

        private enum ShutdownEvent {
            case finished(Bool)
            case timedOut, stopWaiting
        }

        private static func confirmStop(_ runtime: Runtime) async -> Bool {
            let prompt = SetupPrompt(
                title: "Stop the virtual Mac?",
                detail:
                    "Save any work in the virtual Mac first. Screen Reader Lab will pause the service and shut down the virtual Mac. Your disk and pairing will be kept.\n\nIf you quit or stop waiting, shutdown can continue in the background.",
                buttons: ["Cancel", "Stop Virtual Mac"])
            guard case .choice(.alertSecondButtonReturn) = await prompt.present() else {
                return false
            }
            runningMac = nil
            let (events, continuation) = AsyncStream.makeStream(of: ShutdownEvent.self)
            defer { continuation.finish() }
            Task {
                let stopped = await runtime.stopVirtualMac()
                continuation.yield(.finished(stopped))
            }
            var iterator = events.makeAsyncIterator()
            while !menu.quitRequested {
                let panel = SetupPanel(imageSize: nil)
                let stopWaiting: () -> Void = { continuation.yield(.stopWaiting) }
                panel.showStopping(stopWaiting: stopWaiting)
                menu.cancelSetup = stopWaiting
                let timeout = Task {
                    try await Task.sleep(for: .seconds(60))
                    continuation.yield(.timedOut)
                }
                let event = await iterator.next()
                timeout.cancel()
                menu.cancelSetup = nil
                panel.dismiss()
                switch event {
                case .finished(false):
                    await ask(
                        "Couldn’t confirm shutdown",
                        "Check the virtual Mac and wait for any test and cleanup to finish. Reopen Screen Reader Lab to try again.",
                        "Close")
                    return true
                case .timedOut:
                    guard
                        await ask(
                            "Still waiting for shutdown",
                            "Screen Reader Lab hasn’t confirmed that the virtual Mac stopped. Shutdown can continue in the background. Reopen Screen Reader Lab later to check its status.",
                            "Keep Waiting", "Stop Waiting") == .alertFirstButtonReturn
                    else { return true }
                case .finished(true), .stopWaiting, nil:
                    return true
                }
            }
            return true
        }

        private static let updates =
            Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") == nil
            ? nil : AppUpdates()

        private static func prepare() async {
            do {
                guard let root = Bundle.main.resourceURL?.appending(path: "Runtime"),
                    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion")
                        as? String
                else { throw SetupFailure.runtimeUnavailable }
                let runtime = try Runtime(root: root, build: build)
                try await finishSetup(runtime)
            } catch SetupFailure.cancelled {
                await ask("Setup canceled", SetupFailure.cancelled.guidance, "Close")
            } catch {
                let failure = error as? SetupFailure ?? .runtimeUnavailable
                await ask("Couldn’t finish setup", failure.guidance, "Close")
            }
        }

        private static func confirmDownload(_ image: Runtime.ImageSize?) async -> Bool {
            let size = image?.downloadDescription ?? "The download is tens of gigabytes."
            while !menu.quitRequested {
                let capacity = DownloadCapacity(
                    downloadBytes: image?.downloadBytes, diskBytes: image?.uncompressedDiskBytes,
                    availableBytes: await DownloadCapacity.availableBytes())
                let warning: String
                switch capacity {
                case .sufficient:
                    return await ask(
                        "Download macOS virtual machine?",
                        "Screen Reader Lab will install a macOS virtual machine on this device so that VoiceOver can run in an isolated environment.\n\n\(size)",
                        "Download", "Cancel") == .alertFirstButtonReturn
                case .low(let available):
                    let free = available.formatted(.byteCount(style: .decimal))
                    warning =
                        "The volume for your virtual Mac has \(free) available. Free up space and check again. A cached or partial download may need less space."
                case .unknown:
                    warning =
                        "Screen Reader Lab couldn’t confirm there’s enough space. Check storage on this Mac before downloading."
                }
                switch await ask(
                    "Check storage before downloading macOS", "\(size)\n\n\(warning)",
                    "Check Again", "Download Anyway", "Cancel")
                {
                case .alertFirstButtonReturn: continue
                case .alertSecondButtonReturn: return true
                default: return false
                }
            }
            return false
        }

        private static func finishSetup(_ runtime: Runtime) async throws {
            var operation = Operation.sync(.inspect)
            var pairingAgain = false
            while true {
                let outcome: Runtime.Outcome
                do {
                    outcome = try await run(runtime, operation)
                } catch SetupFailure.creationFailed where operation == .setup {
                    guard
                        await ask(
                            "Couldn’t create the virtual Mac", SetupFailure.creationFailed.guidance,
                            "Check Again", "Cancel") == .alertFirstButtonReturn
                    else { return }
                    operation = .sync(.inspect)
                    continue
                } catch SetupFailure.serviceNotPaused where operation == .setup {
                    operation = .sync(.inspect)
                    continue
                } catch let failure as SetupFailure where failure.desktopTitle != nil {
                    guard let title = failure.desktopTitle,
                        await ask(title, failure.guidance, "Check Again", "Later")
                            == .alertFirstButtonReturn
                    else { return }
                    continue
                } catch let failure as SetupFailure where operation == .connect || operation.isSync
                {
                    guard await retryConnection(failure) else { return }
                    if failure == .pairingRevoked {
                        operation = .sync(.renew)
                    } else if operation.isSync || failure == .workerUnavailable {
                        operation = .sync(.inspect)
                    }
                    continue
                }
                switch outcome {
                case .sync(.absent):
                    guard await confirmDownload(runtime.imageSize) else { return }
                    operation = .setup
                case .sync(.stopped):
                    guard
                        await ask(
                            "Start the virtual Mac?",
                            "Screen Reader Lab will start your existing virtual Mac and check its VoiceOver tools.",
                            "Start Virtual Mac", "Later") == .alertFirstButtonReturn
                    else { return }
                    operation = .sync(.start)
                case .sync(.paused):
                    guard
                        await ask(
                            "Resume the connection?",
                            "This Mac is paired with AccessLint. Resume to update the VoiceOver tools if needed and start the service.",
                            "Resume", "Later") == .alertFirstButtonReturn
                    else { return }
                    operation = .sync(.resume)
                case .sync(.unpaired):
                    pairingAgain = operation == .sync(.renew)
                    operation = .setup
                case .sync(.busy):
                    return
                case .permissionRequired(let permission):
                    let request =
                        permission == .appleScript ? "Open VoiceOver Utility" : "Request Access"
                    switch await ask(
                        permission.title, permission.instruction, request, "Check Again", "Cancel")
                    {
                    case .alertFirstButtonReturn: operation = operation.recheck(request: permission)
                    case .alertSecondButtonReturn: operation = operation.recheck()
                    default: return
                    }
                case .verified:
                    if !pairingAgain {
                        guard
                            await ask(
                                "Connect this Mac to AccessLint?",
                                "VoiceOver is ready. Connect to let AccessLint run tests and show live previews on websites you approve.\n\nThe service runs inside the virtual Mac and can keep testing after you quit setup. Choose Screen Reader Lab → Stop Virtual Mac… to pause it and shut down the virtual Mac.",
                                "Connect to AccessLint", "Not Now") == .alertFirstButtonReturn
                        else { return }
                    }
                    operation = .connect
                case .connected, .sync(.connected):
                    let destination: URL
                    switch await ask(
                        "Connected to AccessLint",
                        "Set up ChatGPT or Claude to run VoiceOver tests from this Mac or another computer.\n\nKeep this Mac awake and the virtual Mac signed in. The service keeps running when you close setup.",
                        "Done", "Set Up ChatGPT or Claude", "Manage Websites in AccessLint")
                    {
                    case .alertSecondButtonReturn: destination = Pairing.chatSetupURL
                    case .alertThirdButtonReturn: destination = Pairing.approvalURL
                    default: return
                    }
                    if !NSWorkspace.shared.open(destination) {
                        await ask(
                            "Couldn’t open AccessLint",
                            "Visit \(destination.absoluteString) in your browser.", "Close")
                    }
                    return
                }
            }
        }

        private static func retryConnection(_ failure: SetupFailure) async -> Bool {
            switch failure {
            case .cancelled:
                return false
            case .pairingRevoked:
                return await ask(
                    "Mac disconnected from AccessLint", failure.guidance, "Pair Again", "Later")
                    == .alertFirstButtonReturn
            case .pairingDenied, .pairingExpired:
                return await ask("Mac approval required", failure.guidance, "Try Again", "Cancel")
                    == .alertFirstButtonReturn
            case .tunnelDNSUnavailable:
                return await ask("Waiting for DNS", failure.guidance, "Check Again", "Close")
                    == .alertFirstButtonReturn
            case .connectionUnconfirmed:
                return await ask("Connection unconfirmed", failure.guidance, "Check Again", "Close")
                    == .alertFirstButtonReturn
            case .workerUnknown, .identityMismatch:
                await ask("Couldn’t verify the virtual Mac", failure.guidance, "Close")
                return false
            case .updateFailed, .updateRolledBack, .recoveryRequired:
                return await ask(
                    "Couldn’t finish the update", failure.guidance, "Try Again", "Later")
                    == .alertFirstButtonReturn
            case .guestUnavailable, .workerUnavailable, .permissionCheckFailed:
                return await ask("Check the virtual Mac", failure.guidance, "Try Again", "Close")
                    == .alertFirstButtonReturn
            default:
                return await ask(
                    "Couldn’t connect to AccessLint", failure.guidance, "Try Again", "Cancel")
                    == .alertFirstButtonReturn
            }
        }

        private static func run(_ runtime: Runtime, _ operation: Operation) async throws
            -> Runtime.Outcome
        {
            guard !menu.quitRequested else { throw SetupFailure.cancelled }
            let panel = SetupPanel(imageSize: runtime.imageSize)
            panel.makeKeyAndOrderFront(nil)
            runningMac = nil
            menu.cancelSetup = panel.quit
            defer {
                menu.cancelSetup = nil
                panel.dismiss()
            }
            let outcome = try await runtime.run(
                operation,
                retryWhenBusy: { await panel.waitForIdle($0, menu: menu, updates: updates) },
                update: { update, process in
                    if case .progress(.checking, _) = update { runningMac = runtime }
                    panel.update(update, process: process)
                })
            if panel.cancelRequested { throw SetupFailure.cancelled }
            return outcome
        }
    #endif
}
