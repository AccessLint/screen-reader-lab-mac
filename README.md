# Screen Reader Lab for Mac

[Screen Reader Lab](https://github.com/AccessLint/screen-reader-lab) runs VoiceOver and Safari in a dedicated macOS virtual machine so you can check websites through AccessLint.

You’ll need an Apple silicon Mac running macOS 26 or later that can run macOS 27 in a virtual machine. The initial download is about 32 GB.

## Set up your Mac

1. Open Screen Reader Lab and choose **Download**.
2. Follow the prompts to grant permissions **inside the virtual Mac**.
3. Choose **Connect to AccessLint**, copy the code, then choose **Open AccessLint**.
4. Sign in and enter the code. Choose a workspace, name your Mac, and approve the websites AccessLint can open.
5. Once you see **Connected to AccessLint**, choose **Set Up ChatGPT or Claude** or **Done**. You can also [set up chat on another computer](https://app.accesslint.com/settings/voiceover_workers/chat). Use the same AccessLint account and workspace you chose for this Mac.

Before the first download, Screen Reader Lab checks available storage on the volume where it will create the virtual Mac. If space looks low or the estimate is unavailable, free up space and choose **Check Again**. Choose **Download Anyway** if you want to proceed, for example when retrying a partial download. A fresh download is about 32 GB and expands to a virtual disk of about 39 GB. Actual storage use varies.

Keep your Mac awake and the virtual Mac signed in after closing setup.

**File → Close** (⌘W) or the red close button hides the window while setup continues. Click Screen Reader Lab in the Dock or choose **Window → Show Setup** to return to the current step. If you’re pairing, the same code stays available until it expires or is approved.

If setup shows **Waiting for DNS**, the Mac is already paired. Keep the virtual Mac signed in, wait a few minutes, then choose **Check Again**.

## Grant access inside the virtual Mac

Make these changes in the virtual Mac’s desktop. Your everyday Mac’s privacy settings stay unchanged.

| Permission | What AccessLint VoiceOver Observer uses it for |
| --- | --- |
| Automation | Send commands to VoiceOver and read announcements. |
| Accessibility | Check which Safari window has focus and interact with the test page. |
| VoiceOver AppleScript control | Move the VoiceOver cursor and activate page items. |
| Screen Recording | Show Safari and the VoiceOver cursor during live previews. Setup checks this even if you never choose **Watch live**. |

If you denied a request, open **System Settings → Privacy & Security** in the virtual Mac and enable the requested access for **AccessLint VoiceOver Observer**. For AppleScript, use **VoiceOver Utility → General** instead. Return to Screen Reader Lab and choose **Check Again**.

## Manage your virtual Mac

Open the **Screen Reader Lab** menu in the menu bar.

- **Manage Websites in AccessLint** opens your Mac settings in the browser so you can review approved websites.
- **Settings…** (⌘,) explains background testing and lets you choose how to check for updates. Choose **Show Storage in Finder** to locate the virtual disk and image cache in `~/Library/Application Support/AccessLint/VoiceOverVM/hosted`.
- **Quit Screen Reader Lab** (⌘Q) closes setup and leaves a running virtual Mac and its service alone.
- **Stop Virtual Mac…** pauses the service and shuts down the virtual Mac after you confirm. Save your work inside the virtual Mac first and wait for any test to finish. Your pairing and virtual disk stay in place.

While the virtual Mac shuts down, choose **Stop Waiting** or press ⌘Q to leave setup. Shutdown can continue in the background. After a minute without confirmation, **Keep Waiting** checks the same shutdown request for another minute. Reopen Screen Reader Lab later to check whether the virtual Mac stopped.

## Update an existing connection

App updates are checked manually by default. In a release build, turn on **Automatically check for updates** in **Settings…** to check periodically while the app is open. You still choose when to install an update.

Choose **Screen Reader Lab → Check for Updates…** in the menu bar. When you launch the updated app, it checks the VoiceOver tools on your existing virtual Mac and updates them if needed. You keep your pairing and approved websites. You only need to download macOS once.

If a test is running, the app checks again after five seconds. After 12 retries, choose **Check Again** or **Later**. If the virtual Mac is stopped, choose **Start Virtual Mac**. A paused connection stays paused until you choose **Resume**.

If the new tools need additional permissions, follow the prompts inside the virtual Mac. If the app says the previous version is running, choose **Try Again** to retry the update.

## Pair a disconnected Mac again

If you chose **Disconnect Mac** in AccessLint, open Screen Reader Lab. Choose **Pair Again** when the app reports the disconnection. If a VoiceOver test is running, finish it in the app that started it and choose **Check Again**.

After a restart, Screen Reader Lab clears old session locks when it can verify cleanup. If it asks you to quit Safari, save your work and quit Safari **inside the virtual Mac**, then choose **Check Again**. Safari on your physical Mac can stay open.

Enter the new code in AccessLint, choose a workspace and approve the websites you want to test. The app reuses the existing virtual Mac. Choose **Later** to leave it disconnected.

## License

[MIT](LICENSE). Bundled dependencies retain their own licenses.
