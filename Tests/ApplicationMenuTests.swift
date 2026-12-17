import AppKit

@main
@MainActor
private enum ApplicationMenuTests {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let commands = ApplicationMenu(websites: URL(string: "https://example.org")!)
        commands.install(in: app)
        guard let menu = app.mainMenu?.items.first?.submenu,
            let quit = menu.items.last,
            let check = menu.item(withTitle: "Check for Updates…"),
            let stop = menu.item(withTitle: "Stop Virtual Mac…"),
            let websites = menu.item(withTitle: "Manage Websites in AccessLint"),
            let hide = menu.item(withTitle: "Hide Screen Reader Lab"),
            let hideOthers = menu.item(withTitle: "Hide Others")
        else { fatalError("Missing app commands") }

        precondition(app.delegate === commands)
        precondition(menu.items.first?.title == "About Screen Reader Lab")
        precondition(menu.item(withTitle: "Services")?.submenu === app.servicesMenu)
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
        print("App menu commands, shortcuts and quit handling passed.")
    }
}
