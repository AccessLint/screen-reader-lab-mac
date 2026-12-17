# Screen Reader Lab for Mac

[Screen Reader Lab](https://github.com/AccessLint/screen-reader-lab) runs VoiceOver and Safari in a dedicated macOS virtual machine so you can check websites through AccessLint.

You’ll need an Apple silicon Mac that can run macOS 27 in a virtual machine. The initial download is about 32 GB.

## Set up your Mac

1. Open Screen Reader Lab and choose **Download**.
2. Follow the prompts to grant permissions **inside the virtual Mac**.
3. Choose **Connect to AccessLint**, copy the code, then choose **Open AccessLint**.
4. Sign in and enter the code. Choose a workspace, name your Mac, and approve the websites AccessLint can open.
5. Once you see **Connected to AccessLint**, choose **Set Up ChatGPT or Claude** or **Done**. You can also [set up chat on another computer](https://app.accesslint.com/settings/voiceover_workers/chat). Use the same AccessLint account and workspace you chose for this Mac.

Keep your Mac awake and the virtual Mac signed in after closing setup.

If setup shows **Waiting for DNS**, the Mac is already paired. Keep the virtual Mac signed in, wait a few minutes, then choose **Check Again**.

## Update an existing connection

If you paired a Mac with version 0.1.2 or earlier, finish any active tests and wait for cleanup. Before running setup with the new version, pause the previous worker in Terminal. For an app installed in Applications, run

```sh
"/Applications/Screen Reader Lab.app/Contents/Resources/Runtime/scripts/screen-reader-lab" hosted pause
```

Open the updated app and choose **Download** to reuse the existing virtual Mac and install the updated worker. Choose **Connect to AccessLint** to resume with your saved pairing.

## License

[MIT](LICENSE). Bundled dependencies retain their own licenses.
