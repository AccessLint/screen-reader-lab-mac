import AppKit

@MainActor
protocol UpdatePreferences: AnyObject {
    var automaticallyChecksForUpdates: Bool { get set }
    var canCheckForUpdates: Bool { get }
}

@MainActor
final class ApplicationMenu: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let websites: URL
    var updatePreferences: (any UpdatePreferences)?
    private lazy var settings = SettingsWindow(updates: updatePreferences)
    var checkForUpdates: (() -> Void)?
    var stopVirtualMac: (() -> Void)?
    var cancelSetup: (() -> Void)?
    var reopenSetup: (() -> Bool)?
    private(set) var quitRequested = false

    init(websites: URL) {
        self.websites = websites
    }

    func install(in application: NSApplication) {
        application.delegate = self
        let bar = NSMenu()
        let name =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Screen Reader Lab"
        let menu = NSMenu(title: name)
        bar.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = menu
        menu.addItem(
            withTitle: "About \(name)",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Settings…", action: #selector(showSettings(_:)), keyEquivalent: ","
        ).target = self
        menu.addItem(
            withTitle: "Check for Updates…", action: #selector(check(_:)), keyEquivalent: ""
        ).target = self
        menu.addItem(
            withTitle: "Manage Websites in AccessLint", action: #selector(manageWebsites(_:)),
            keyEquivalent: ""
        ).target = self
        menu.addItem(
            withTitle: "Stop Virtual Mac…", action: #selector(stop(_:)), keyEquivalent: ""
        ).target = self
        menu.addItem(.separator())
        let services = NSMenu(title: "Services")
        menu.addItem(withTitle: services.title, action: nil, keyEquivalent: "").submenu = services
        application.servicesMenu = services
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"
        )
        menu.addItem(
            withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        ).keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        let file = NSMenu(title: "File")
        bar.addItem(withTitle: file.title, action: nil, keyEquivalent: "").submenu = file
        file.addItem(
            withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let window = NSMenu(title: "Window")
        bar.addItem(withTitle: window.title, action: nil, keyEquivalent: "").submenu = window
        window.addItem(
            withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m")
        window.addItem(withTitle: "Show Setup", action: #selector(showSetup(_:)), keyEquivalent: "")
            .target = self
        application.mainMenu = bar
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(check(_:)):
            checkForUpdates != nil && updatePreferences?.canCheckForUpdates != false
        case #selector(stop(_:)): stopVirtualMac != nil
        default: true
        }
    }

    @objc private func showSettings(_ sender: Any?) {
        settings.show()
    }

    @objc private func check(_ sender: Any?) {
        checkForUpdates?()
    }

    @objc private func manageWebsites(_ sender: Any?) {
        guard !NSWorkspace.shared.open(websites) else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t open AccessLint"
        alert.informativeText = "Visit \(websites.absoluteString) in your browser."
        alert.runModal()
    }

    @objc private func showSetup(_ sender: Any?) {
        _ = reopenSetup?()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool)
        -> Bool
    {
        reopenSetup?() != true
    }

    @objc private func stop(_ sender: Any?) {
        _ = reopenSetup?()
        stopVirtualMac?()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let cancelSetup else { return .terminateNow }
        quitRequested = true
        cancelSetup()
        return .terminateLater
    }
}

@MainActor
final class SetupButton: NSButton {
    override var acceptsFirstResponder: Bool { isEnabled }
}

@MainActor
class AppWindow: NSWindow {
    init() {
        super.init(
            contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        isReleasedWhenClosed = false
    }

    func setKeyViewLoop(_ buttons: [NSButton]) {
        initialFirstResponder = buttons.first
        guard buttons.count > 1 else { return }
        for (button, next) in zip(buttons, buttons.dropFirst()) {
            button.nextKeyView = next
        }
        buttons.last?.nextKeyView = buttons.first
    }

    func installContent(_ stack: NSStackView, width: CGFloat) {
        let padding = stack.edgeInsets.left + stack.edgeInsets.right
        for case let field as NSTextField in stack.arrangedSubviews {
            field.setContentCompressionResistancePriority(.required, for: .vertical)
            field.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -padding).isActive =
                true
        }
        guard let contentView else { return }
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.widthAnchor.constraint(greaterThanOrEqualToConstant: width + padding),
        ])
        contentMinSize = NSSize(width: width + padding, height: stack.fittingSize.height)
        setContentSize(contentMinSize)
        center()
    }
}

@MainActor
final class SettingsWindow: AppWindow {
    private let updates: (any UpdatePreferences)?
    private let automatic = SetupButton(
        checkboxWithTitle: "Automatically check for updates", target: nil, action: nil)
    private let storage = URL.applicationSupportDirectory.appending(
        path: "AccessLint/VoiceOverVM/hosted", directoryHint: .isDirectory)
    private let reveal = SetupButton(title: "Show Storage in Finder", target: nil, action: nil)

    init(updates: (any UpdatePreferences)?) {
        self.updates = updates
        super.init()
        title = "Settings"
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        func section(_ title: String, _ detail: String) {
            if let previous = stack.arrangedSubviews.last {
                stack.setCustomSpacing(20, after: previous)
            }
            let heading = NSTextField(labelWithString: title)
            heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            heading.cell?.setAccessibilityRole(.headingRole)
            heading.cell?.setAccessibilityLabel(title)
            stack.addArrangedSubview(heading)
            let text = NSTextField(wrappingLabelWithString: detail)
            stack.addArrangedSubview(text)
        }
        section(
            "Background testing",
            "Quitting setup leaves the virtual Mac running. Keep this Mac awake and the virtual Mac signed in for tests. To pause testing and shut it down, choose Screen Reader Lab → Stop Virtual Mac…"
        )
        section(
            "Storage",
            "Setup saves the virtual disk and image cache on this Mac. Stopping the virtual Mac or disconnecting it from AccessLint keeps both. Deleting the virtual disk removes the virtual Mac and its data."
        )
        reveal.target = self
        reveal.action = #selector(showStorage)
        stack.addArrangedSubview(reveal)
        if updates != nil {
            section(
                "App updates",
                "Choose Screen Reader Lab → Check for Updates… to check manually. Automatic checks run only while the app is open. You choose when to install."
            )
            automatic.target = self
            automatic.action = #selector(changeAutomaticChecks)
            stack.addArrangedSubview(automatic)
        } else {
            section("App updates", "This build doesn’t include an update feed.")
        }
        installContent(stack, width: 410)
        setKeyViewLoop(updates == nil ? [reveal] : [reveal, automatic])
    }

    func show() {
        automatic.state = updates?.automaticallyChecksForUpdates == true ? .on : .off
        makeKeyAndOrderFront(nil)
    }

    @objc private func changeAutomaticChecks() {
        updates?.automaticallyChecksForUpdates = automatic.state == .on
    }

    @objc private func showStorage() {
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: storage.path, isDirectory: &directory),
            directory.boolValue
        {
            NSWorkspace.shared.activateFileViewerSelecting([storage])
        } else {
            let alert = NSAlert()
            alert.messageText = "Storage folder unavailable"
            alert.informativeText =
                "Setup creates this folder when preparing the virtual Mac.\n\n\(storage.path)"
            alert.beginSheetModal(for: self)
        }
    }
}
