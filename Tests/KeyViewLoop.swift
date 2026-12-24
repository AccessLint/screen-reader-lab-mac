import AppKit

@MainActor
func buttonsInKeyViewLoop(of window: NSWindow) -> [NSButton] {
    window.layoutIfNeeded()
    var buttons: [NSButton] = []
    var visited = Set<ObjectIdentifier>()
    var next = window.initialFirstResponder
    while let view = next, visited.insert(ObjectIdentifier(view)).inserted {
        if let button = view as? NSButton, !button.isHiddenOrHasHiddenAncestor {
            precondition(button.acceptsFirstResponder)
            buttons.append(button)
        }
        next = view.nextKeyView
    }
    return buttons
}
