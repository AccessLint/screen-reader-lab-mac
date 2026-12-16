# Screen Reader Lab for Mac

This repo contains the native setup app, its Swift client for the hosted runtime and the development build scripts. [AccessLint/screenreaders](https://github.com/AccessLint/screenreaders) owns the runtime, including Tart, VM lifecycle, guest workers, permission checks and the tunnel. The app consumes a versioned runtime ZIP. You can build it without another checkout.

## Run the client check

On an Apple silicon Mac with a Swift 6.2 or newer toolchain and the macOS SDK, run the following from the repository root.

```sh
./scripts/check.sh
```

The check type-checks the app and runs its client with a simulated launcher. It needs no runtime download or VM.

## Build the test app

Obtain the hosted runtime artifact from a trusted Screenreaders build. The VoiceOver MCP workflow produces the following pair for Apple silicon.

- `screen-reader-lab-hosted-runtime-darwin-arm64.zip`
- `screen-reader-lab-hosted-runtime-darwin-arm64.zip.sha256`

Keep both files in the same directory. Pass that directory to the build script, or place both files in `.build/runtime/` and omit the argument.

```sh
./scripts/build-hosted-setup.sh /path/to/runtime-directory
open ".build/Screen Reader Lab Setup.app"
```

The script checks the ZIP checksum, requires interface version 1, embeds the runtime and signs the app ad hoc. It also writes `.build/screen-reader-lab-setup-test-arm64.zip` and a checksum. These are development builds for local testing. Build products and runtime archives stay outside Git.

## Try setup

Opening the app displays the download prompt. **Download** starts real setup. The runtime reuses its verified hosted virtual Mac or creates one from the pinned macOS image. A fresh download is about 32 GB. **Cancel** or Escape stops setup. An interrupted download may restart.

Approve access inside the virtual Mac. The app verifies VoiceOver and Screen Recording. Pairing with AccessLint is a separate step described in the runtime archive’s `README.md`.
