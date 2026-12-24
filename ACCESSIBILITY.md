# Screen Reader Lab for Mac accessibility checks

These checks cover the native setup and Settings windows on the host Mac. The virtual Mac has its own VoiceOver session and privacy prompts. Test switching between them separately.

## What to check

| Area | Expected behavior |
| --- | --- |
| Keyboard | Tab and Shift-Tab reach enabled controls in both directions. Space activates the focused control. Return defaults to Cancel in the shutdown confirmation. Escape cancels when available. |
| Focus during setup | Rechecking a permission preserves the chosen control. When the shortcut disappears, focus moves to Stop Waiting. After an update the available action regains focus. |
| VoiceOver navigation | Settings sections and the current permission step are headings. Each action has a name that includes its visible title. Detailed instructions remain available to read at any time. |
| Status changes | Announce a new step without repeating the entire guide, polling attempts, or every percentage. Report one progress value. Hidden and minimized windows stay quiet. |
| Pairing | Read the verification code one character at a time on request. Command-C copies the unspaced code. Show and announce copy or browser failures while keeping the expiration time visible. Remove expired codes from the interface and clear the clipboard only if it still contains the app’s copy. |
| Time limits | Explain how to restart the permission guide after five minutes. After a code expires, focus the remaining action and offer a new code when the service responds. |
| Readability and motion | Keep all actions and instructions visible when windows resize. Use system colors, visible text for status, and a stationary busy indicator with Reduce Motion enabled. |

## Verification

Run `./scripts/check.sh` on an Apple silicon Mac. The AppKit tests inspect exposed accessibility elements, keyboard focus, layout, and pairing feedback using a private test pasteboard. The runtime tests simulate setup, retries, and pairing.

For a live pass, use [Apple’s accessibility testing guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) and a test account.

1. With VoiceOver on the host, navigate by heading in Settings and the permission guide. Listen through a retry, a step change, and a return from the virtual Mac. Confirm speech stays concise and the cursor remains on the intended control.
2. Use the keyboard alone with Keyboard Navigation both on and off. Close setup with Command-W, return through **Window → Show Setup**, and check that the current step and focus are usable. Repeat after minimizing.
3. Copy a test code, replace it with unrelated clipboard text, and let the code expire. Verify the unrelated text survives. Check that a fresh code is available through **Try Again**.
4. Test light and dark appearances, Increase Contrast, larger text, Zoom, and Reduce Motion. Check focus rings, the longest permission instructions, and **Stop Waiting** at the smallest window size.
5. Use Voice Control and Switch Control to reach Copy, Open AccessLint, Cancel, and the Settings controls. Confirm every visible action can be identified and activated.
