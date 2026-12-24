# Screen Reader Lab for Mac

Screen Reader Lab runs Safari and VoiceOver in a virtual Mac. Connect it to AccessLint to test websites you approve from ChatGPT or Claude.

You’ll need an Apple silicon Mac running macOS 26 or later. The first setup downloads about 27 GB and expands it into a virtual disk of about 50 GB. Actual storage use varies.

## Set up your Mac

1. Download the app ZIP from the [latest Mac release](https://github.com/AccessLint/screen-reader-lab-mac/releases/latest), unzip it, and move **Screen Reader Lab** to Applications.
2. Open the app and choose **Download** to install the virtual Mac. If setup warns about storage, free up space and choose **Check Again**.
3. If prompted, choose **Start Guide** and approve each request **inside the virtual Mac**. Setup continues automatically after each approval. If the guide pauses, choose **Start Guide** again.
4. Choose **Connect to AccessLint**, copy the verification code, and choose **Open AccessLint**.
5. Sign in to AccessLint and enter the code. Choose a workspace, name your Mac, and approve the websites you want to test.
6. When you see **Connected to AccessLint**, choose **Set Up ChatGPT or Claude** or **Done**. You can also [set up chat on another computer](https://app.accesslint.com/settings/voiceover_workers/chat) using the same account and workspace.

Keep your Mac awake and the virtual Mac signed in while you run tests. Once connected, you can quit the setup app and keep testing.

## Manage the virtual Mac

- **Return to setup.** Closing the window leaves setup running. Click the app in the Dock or choose **Window → Show Setup**.
- **Review approved websites.** Choose **Screen Reader Lab → Manage Websites in AccessLint**.
- **Find the virtual disk and image cache.** Choose **Screen Reader Lab → Settings… → Show Storage in Finder**.
- **Stop testing.** Finish any active test and save your work inside the virtual Mac. Choose **Screen Reader Lab → Stop Virtual Mac…** and confirm. Shutdown preserves your disk and pairing. If you choose **Stop Waiting**, shutdown can continue in the background.
- **Start testing again.** Open Screen Reader Lab and choose **Start Virtual Mac** or **Resume** when prompted.

## Updates

Choose **Screen Reader Lab → Check for Updates…** to check manually. To check periodically while the app is open, turn on **Automatically check for updates** in **Settings…**. You choose when to install.

When you open the updated app, it checks the tools on your existing virtual Mac and updates them if needed. Your pairing and approved websites stay in place.

## Connection problems

| What you see | What to do |
| --- | --- |
| The verification code expired | Choose **Try Again** and enter the new code in AccessLint. |
| **Waiting for DNS** | Your Mac is already paired. Keep the virtual Mac signed in, wait a few minutes, then choose **Check Again**. |
| **A VoiceOver test is running** | Finish the session in the app that started it, then choose **Check Again**. |
| **Quit Safari inside the virtual Mac** | Save your work and quit Safari inside the virtual Mac, then choose **Check Again**. Safari on your physical Mac can stay open. |
| **Mac disconnected from AccessLint** | Choose **Pair Again** to reuse the existing virtual Mac. Enter the new code in AccessLint and approve the websites you want to test. |

## License

[MIT](LICENSE). Bundled dependencies retain their own licenses.
