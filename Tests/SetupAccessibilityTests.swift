import AppKit

@main
@MainActor
private enum SetupAccessibilityTests {
    static func main() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        checkPrompt()
        try await checkPermissions(supportsSettings: false)
        try await checkPermissions(supportsSettings: true)
        try checkPairing()
        checkProgress()
        print("Setup accessibility, keyboard focus, pairing feedback and progress passed.")
    }

    private static func element(_ view: NSView) -> (any NSAccessibilityProtocol)? {
        NSAccessibility.unignoredDescendant(of: view) as? any NSAccessibilityProtocol
    }

    private static func content(_ window: NSWindow) -> [NSView] {
        window.layoutIfNeeded()
        guard let root = window.contentView, let stack = root.subviews.first as? NSStackView else {
            fatalError("Missing setup content")
        }
        precondition(root.bounds.contains(stack.frame))
        return stack.arrangedSubviews
    }

    private static func checkPrompt() {
        let panel = SetupPrompt(
            title: "Stop the virtual Mac?", detail: "Save your work before shutting down.",
            buttons: ["Cancel", "Stop Virtual Mac"])
        let buttons = buttonsInKeyViewLoop(of: panel)
        guard buttons.count == 2, let cancel = buttons.first, let stop = buttons.last
        else { fatalError("Missing shutdown actions") }
        precondition(cancel.title == "Cancel" && cancel.keyEquivalent == "\r")
        precondition(stop.title == "Stop Virtual Mac" && stop.keyEquivalent.isEmpty)
        precondition(panel.makeFirstResponder(stop))
    }

    private static func checkPermissions(supportsSettings: Bool) async throws {
        let panel = PermissionPanel(supportsSettings: supportsSettings, pollInterval: .zero)
        let buttons = buttonsInKeyViewLoop(of: panel)
        guard buttons.count == 2, let shortcut = buttons.first, let cancel = buttons.last
        else { fatalError("Missing permission actions") }
        precondition(shortcut.keyEquivalent == "\r" && cancel.keyEquivalent == "\u{1b}")
        for permission in Permission.allCases {
            panel.configure(permission)
            let fields = content(panel).compactMap { $0 as? NSTextField }
            precondition(element(fields[0])?.accessibilityRole() == .headingRole)
            precondition(
                element(fields[0])?.accessibilityLabel()?.contains(permission.step) == true)
            precondition(fields[1].stringValue.contains("five minutes"))
            let expected =
                supportsSettings || permission == .appleScript ? permission.shortcut : "Check Again"
            let requested = try await panel.waitForApproval()
            precondition(!requested && element(shortcut)?.accessibilityTitle() == expected)
            if permission == .automation { precondition(panel.firstResponder === shortcut) }
            precondition(panel.makeFirstResponder(shortcut))
            shortcut.performClick(nil)
            precondition(panel.firstResponder !== cancel)
            let repeated = try await panel.waitForApproval()
            precondition(repeated && panel.firstResponder === shortcut)
            precondition(panel.makeFirstResponder(cancel))
            shortcut.performClick(nil)
            let opened = try await panel.waitForApproval()
            precondition(opened && panel.firstResponder === cancel)
        }
        precondition(panel.makeFirstResponder(shortcut))
        panel.update(.progress(.connecting, nil), process: Process())
        precondition(shortcut.isHidden && panel.firstResponder === cancel)
        precondition(cancel.title == "Stop Waiting")
        precondition(element(content(panel)[0])?.accessibilityLabel() == "Permissions verified")
    }

    private static func checkPairing() throws {
        let pairing = try Pairing(
            userCode: "ABCD1234",
            expiresAt: Int64(Date.now.addingTimeInterval(60).timeIntervalSince1970 * 1000),
            verificationURL: Pairing.approvalURL.absoluteString)
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        let panel = PairingPanel(pairing, cancel: NSButton(), clipboard: clipboard) { _ in false }
        defer { panel.dismiss() }
        let views = content(panel)
        let buttons = buttonsInKeyViewLoop(of: panel)
        guard let row = views[1] as? NSStackView,
            let code = row.arrangedSubviews.first as? NSTextField,
            let copy = buttons.first,
            let cancel = buttons.first(where: { $0.title == "Cancel" }),
            let open = buttons.first(where: { $0.title == "Open AccessLint" }),
            let expiry = views[2] as? NSTextField, let status = views[3] as? NSTextField
        else { fatalError("Missing pairing controls") }
        precondition(element(code)?.accessibilityLabel() == "Verification code")
        precondition(element(code)?.accessibilityValue() as? String == "A B C D 1 2 3 4")
        precondition(code.stringValue == pairing.userCode)
        precondition(element(copy)?.accessibilityLabel() == "Copy verification code")
        precondition(copy.keyEquivalent == "c" && copy.keyEquivalentModifierMask == .command)
        precondition(open.keyEquivalent == "\r" && cancel.keyEquivalent == "\u{1b}")
        precondition(buttons == [copy, cancel, open])
        precondition(panel.makeFirstResponder(open))
        let deadline = expiry.stringValue
        precondition(deadline.hasPrefix("Expires at "))
        let canWrite = clipboard.setString("Test", forType: .string)
        copy.performClick(nil)
        precondition(!status.isHidden)
        if canWrite {
            precondition(clipboard.string(forType: .string) == pairing.userCode)
            precondition(status.stringValue == "Verification code copied.")
        } else {
            precondition(status.stringValue.contains("Couldn’t copy"))
        }
        open.performClick(nil)
        precondition(!status.isHidden && status.stringValue.contains("Couldn’t open"))
        precondition(expiry.stringValue == deadline)
        _ = content(panel)
        panel.expire()
        precondition(code.stringValue.isEmpty && element(code)?.accessibilityValue() == nil)
        precondition(clipboard.string(forType: .string) == nil)
        precondition(status.isHidden && expiry.stringValue.contains("expired"))
        precondition(!copy.isEnabled && !open.isEnabled && panel.firstResponder === cancel)
        _ = content(panel)
        if canWrite {
            let next = PairingPanel(pairing, cancel: NSButton(), clipboard: clipboard)
            defer { next.dismiss() }
            (next.initialFirstResponder as? NSButton)?.performClick(nil)
            precondition(clipboard.string(forType: .string) == pairing.userCode)
            clipboard.clearContents()
            precondition(clipboard.setString("New text", forType: .string))
            next.expire()
            precondition(clipboard.string(forType: .string) == "New text")
        }
    }

    private static func checkProgress() {
        let panel = SetupPanel(imageSize: nil)
        let process = Process()
        guard let cancel = panel.initialFirstResponder as? NSButton else {
            fatalError("Missing progress action")
        }
        func visibleIndicator() -> NSProgressIndicator {
            panel.layoutIfNeeded()
            let children = panel.accessibilityChildren() ?? []
            let indicators = children.compactMap { $0 as? NSProgressIndicator }
            precondition(indicators.count == 1 && !indicators[0].isHidden)
            for case let element as any NSAccessibilityProtocol in children
            where element.accessibilityRole() == .staticText {
                let text = element.accessibilityValue() as? String
                precondition(text?.isEmpty == false && text?.hasSuffix("%") == false)
            }
            return indicators[0]
        }
        let activity = visibleIndicator()
        precondition(activity.isIndeterminate && activity.accessibilityLabel() == panel.title)
        for percent in [0, 42, 100] {
            panel.update(.progress(.creating, percent), process: process)
            let download = visibleIndicator()
            precondition(
                download !== activity && download.accessibilityRole() == .progressIndicator)
            precondition(download.accessibilityLabel() == panel.title)
            precondition(download.accessibilityValueDescription() == "\(percent)%")
            precondition(download.doubleValue == Double(percent))
        }
        precondition(panel.makeFirstResponder(cancel))
        panel.update(.progress(.updating, nil), process: process)
        precondition(
            visibleIndicator() === activity && activity.accessibilityValueDescription() == nil)
        precondition(!cancel.isEnabled)
        panel.update(.progress(.connecting, nil), process: process)
        panel.layoutIfNeeded()
        precondition(cancel.isEnabled && cancel.title == "Stop Waiting")
        precondition(panel.firstResponder === cancel)
        precondition(cancel.frame.width >= cancel.fittingSize.width)
        cancel.performClick(nil)
        precondition(panel.cancelRequested && activity.accessibilityLabel() == "Canceling setup…")
    }
}
