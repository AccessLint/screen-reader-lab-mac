import AppKit

@main
@MainActor
private enum ApplicationMenuTests {
    private final class Updates: UpdatePreferences {
        var automaticallyChecksForUpdates = false
        let canCheckForUpdates = true
    }

    private static func checkSettings(updates: Updates?) {
        func element(_ view: NSView) -> (any NSAccessibilityProtocol)? {
            NSAccessibility.unignoredDescendant(of: view) as? any NSAccessibilityProtocol
        }
        let window = SettingsWindow(updates: updates)
        guard let content = window.contentView, let stack = content.subviews.first as? NSStackView
        else { fatalError("Missing Settings content") }
        content.layoutSubtreeIfNeeded()
        let labels = stack.arrangedSubviews.compactMap { $0 as? NSTextField }
        let headings = labels.compactMap(element).filter { $0.accessibilityRole() == .headingRole }
        precondition(
            headings.map { $0.accessibilityLabel() } == [
                "Background testing", "Storage", "App updates",
            ])
        let buttons = stack.arrangedSubviews.compactMap { $0 as? NSButton }
        precondition(buttons.count == (updates == nil ? 1 : 2))
        let reveal = buttons[0]
        precondition(element(reveal)?.accessibilityRole() == .button)
        precondition(element(reveal)?.accessibilityTitle() == "Show Storage in Finder")
        precondition(window.initialFirstResponder === reveal && window.makeFirstResponder(reveal))
        if let updates {
            let automatic = buttons[1]
            precondition(element(automatic)?.accessibilityRole() == .checkBox)
            precondition(
                element(automatic)?.accessibilityTitle() == "Automatically check for updates")
            precondition(automatic.acceptsFirstResponder, "Update checkbox rejects focus")
            precondition(
                automatic.canBecomeKeyView, "Update checkbox is excluded from Tab navigation")
            precondition(
                reveal.nextValidKeyView === automatic, "Tab should reach the update checkbox")
            precondition(automatic.previousValidKeyView === reveal)
            precondition(window.makeFirstResponder(automatic))
            automatic.performClick(nil)
            precondition(updates.automaticallyChecksForUpdates)
        }
        precondition(content.bounds.contains(stack.frame))
        let detail = labels[1]
        let originalSize = detail.frame.size
        window.setContentSize(NSSize(width: 750, height: content.frame.height))
        content.layoutSubtreeIfNeeded()
        precondition(detail.frame.width > originalSize.width)
        precondition(detail.frame.height < originalSize.height)
        precondition(content.bounds.contains(stack.frame))
        window.setContentSize(window.contentMinSize)
        content.layoutSubtreeIfNeeded()
        precondition(detail.frame.height >= originalSize.height)
        precondition(content.bounds.contains(stack.frame))
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let commands = ApplicationMenu(websites: URL(string: "https://example.org")!)
        commands.install(in: app)
        guard let menu = app.mainMenu?.items.first?.submenu,
            let quit = menu.items.last,
            let settings = menu.item(withTitle: "Settings…"),
            let check = menu.item(withTitle: "Check for Updates…"),
            let stop = menu.item(withTitle: "Stop Virtual Mac…"),
            let websites = menu.item(withTitle: "Manage Websites in AccessLint"),
            let hide = menu.item(withTitle: "Hide Screen Reader Lab"),
            let hideOthers = menu.item(withTitle: "Hide Others")
        else { fatalError("Missing app commands") }

        precondition(app.delegate === commands)
        precondition(menu.items.first?.title == "About Screen Reader Lab")
        precondition(menu.item(withTitle: "Services")?.submenu === app.servicesMenu)
        precondition(
            settings.keyEquivalent == "," && settings.keyEquivalentModifierMask == .command)
        precondition(hide.keyEquivalent == "h" && hide.keyEquivalentModifierMask == .command)
        precondition(
            hideOthers.keyEquivalent == "h"
                && hideOthers.keyEquivalentModifierMask == [.option, .command])
        precondition(quit.title == "Quit Screen Reader Lab")
        precondition(quit.action == #selector(NSApplication.terminate(_:)))
        precondition(quit.keyEquivalent == "q" && quit.keyEquivalentModifierMask == .command)
        precondition(websites.target === commands && commands.validateMenuItem(websites))
        precondition(!commands.validateMenuItem(check) && !commands.validateMenuItem(stop))
        var actions: [String] = []
        commands.checkForUpdates = { actions.append("check") }
        commands.stopVirtualMac = { actions.append("stop") }
        precondition(commands.validateMenuItem(check) && commands.validateMenuItem(stop))
        menu.performActionForItem(at: menu.index(of: check))
        menu.performActionForItem(at: menu.index(of: stop))
        precondition(actions == ["check", "stop"])
        precondition(commands.applicationShouldTerminate(app) == .terminateNow)
        commands.cancelSetup = { actions.append("cancel") }
        precondition(commands.applicationShouldTerminate(app) == .terminateLater)
        precondition(commands.quitRequested && actions == ["check", "stop", "cancel"])
        checkSettings(updates: nil)
        checkSettings(updates: Updates())
        print("App menu commands, Settings accessibility, shortcuts and quit handling passed.")
    }
}
