import AppKit

@MainActor
final class ApplicationMenu: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let websites: URL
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
        case #selector(check(_:)): checkForUpdates != nil
        case #selector(stop(_:)): stopVirtualMac != nil
        default: true
        }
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
