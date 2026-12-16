# Screen Reader Lab for Mac

This repo contains the native setup app, its Swift client for the hosted runtime and build and release scripts. [AccessLint/screen-reader-lab](https://github.com/AccessLint/screen-reader-lab) owns the runtime, including Tart, VM lifecycle, guest workers, permission checks and the tunnel. The app consumes a versioned runtime ZIP. You can build it without another checkout.

## Run the client check

On an Apple silicon Mac with a Swift 6.2 or newer toolchain and the macOS SDK, run the following from the repository root.

```sh
./scripts/check.sh
```

The check type-checks the app and runs its client with a simulated launcher. It needs no runtime download or VM. The first check or build downloads [Sparkle](https://sparkle-project.org/documentation/) into `.build/`. Both verify the archive against [scripts/dependencies.json](scripts/dependencies.json) before extracting it.

[Renovate](.github/renovate.json) checks Sparkle and GitHub Actions weekly. Review the Sparkle version and archive checksum together. The [Mac setup check](.github/workflows/check.yml) verifies the download and tests the client on pull requests.

## Build the test app

Obtain the hosted runtime artifact from a trusted build of the [Screen Reader Lab Runtime workflow](https://github.com/AccessLint/screen-reader-lab/actions/workflows/screen-reader-lab-runtime.yml). It produces the following pair for Apple silicon.

- `screen-reader-lab-hosted-runtime-darwin-arm64.zip`
- `screen-reader-lab-hosted-runtime-darwin-arm64.zip.sha256`

Keep both files in the same directory. Pass that directory to the build script, or place both files in `.build/runtime/` and omit the argument.

```sh
./scripts/build-hosted-setup.sh /path/to/runtime-directory
open ".build/Screen Reader Lab Setup.app"
```

The script checks the ZIP checksum, requires interface version 1 with in-app pairing support, embeds the runtime and signs the app ad hoc. The app runs `scripts/screen-reader-lab hosted` from the embedded runtime. The build also writes `.build/screen-reader-lab-setup-test-arm64.zip` and a checksum. These are development builds for local testing. Build products and runtime archives stay outside Git.

## Try setup

Opening the app displays the download prompt. **Download** starts real setup. The runtime reuses its verified hosted virtual Mac or creates one from the pinned macOS image. A fresh download is about 32 GB. **Cancel** or Escape stops setup. An interrupted download may restart.

Approve access inside the virtual Mac. Once the app verifies VoiceOver and Screen Recording, choose **Connect to AccessLint**.

1. Choose **Copy**, then **Open AccessLint**. Sign in and enter the eight-character code before the displayed expiry time. Keep the code out of chat.
2. Choose a workspace, name the Mac, and allow the websites you want to test. Choose **Approve Mac**. If you deny the request or the code expires, choose **Try Again** in the app for a new code.
3. Wait for **Connected to AccessLint**. The app starts the guest service and checks that the tunnel is reachable. **Check Again** retries an unconfirmed connection without registering another Mac.

The enrollment credential stays in the virtual Mac. Closing setup leaves the service running. Keep the host awake and the guest signed in. Choose **Manage Websites** to change site approvals or disconnect in AccessLint.

## Test app updates

The app embeds Sparkle. By default, it makes no update requests. Configure an HTTPS feed and a public signing key at build time to add **Check for Updates…** to the opening dialog. Dismissing the update returns to the download prompt. Checks are manual so an update cannot interrupt VM setup.

Set up a dedicated test signing key once on the signing Mac. Sparkle stores the private key in Keychain. Back it up securely. Keep private keys out of this repository and off the update server.

```sh
./scripts/prepare-sparkle.sh
.build/sparkle/bin/generate_keys --account screen-reader-lab-test
```

Use your own test feed URL. Build the first app, then increase `BUILD_NUMBER` for each update. Sparkle compares that number and displays `MARKETING_VERSION` to users.

```sh
export SPARKLE_FEED_URL=https://updates.example.com/lab/appcast.xml
export SPARKLE_PUBLIC_KEY="$(.build/sparkle/bin/generate_keys --account screen-reader-lab-test -p)"
BUILD_NUMBER=1 MARKETING_VERSION=0.1.0 ./scripts/build-hosted-setup.sh
BUILD_NUMBER=2 MARKETING_VERSION=0.1.1 ./scripts/build-hosted-setup.sh
mkdir -p .build/updates
cp .build/screen-reader-lab-setup-test-2-arm64.zip .build/updates/
.build/sparkle/bin/generate_appcast --account screen-reader-lab-test .build/updates
```

Serve the generated `appcast.xml` and ZIP together at the configured HTTPS location. Open the app from the first ZIP and choose **Check for Updates…**. Sparkle verifies the signed feed, its bundle identifier and the archive signature before extraction. Keep the same signing key for future ZIPs.

These test builds use ad hoc signing and a separate bundle identifier.

## Publish a Mac update

The release workflow uses the `mac-signing` environment. Restrict it to `v*` tags and require a release reviewer. Keep the Developer ID Application identity and the Sparkle key pair stable across releases. Back up the Sparkle key securely outside GitHub.

| Environment setting | Value |
| --- | --- |
| `VOICEOVER_CERTIFICATE_BASE64` | Base64 of the Developer ID Application PKCS#12 export, including its private key |
| `VOICEOVER_CERTIFICATE_PASSWORD` | Password for that export |
| `VOICEOVER_NOTARY_KEY_BASE64` | Base64 of the App Store Connect API key file |
| `VOICEOVER_NOTARY_KEY_ID` | Key ID |
| `VOICEOVER_NOTARY_ISSUER` | Issuer UUID for a team key. Omit for an individual key. |
| `SPARKLE_PRIVATE_KEY` | The unmodified EdDSA key exported by Sparkle’s `generate_keys -x` |
| `SPARKLE_PUBLIC_KEY` | Public key from `generate_keys -p`, stored as an environment variable |

Store all settings except the public key as environment secrets. Use the same Apple identity as the hosted runtime. Preserve the independent production Sparkle key when rotating Apple credentials.

1. For the first release or a runtime change, run [Publish hosted Screen Reader Lab runtime](https://github.com/AccessLint/screen-reader-lab/actions/workflows/publish-hosted-runtime.yml) on `main`. Copy its JSON summary into `runtime.lock.json` at this repo’s root. Review and merge the runtime revision and SHA-256 before tagging. Subsequent app versions can keep the same pin.
2. Push a new stable `vMAJOR.MINOR.PATCH` tag pointing to a reviewed commit on `main`. Only push a release tag when ready to distribute the app.
3. Verify the tagged commit and runtime pin before approving [Release Screen Reader Lab for Mac](https://github.com/AccessLint/screen-reader-lab-mac/actions/workflows/release.yml). The workflow uses its run number for `CFBundleVersion`. It signs the app and Sparkle helpers, notarizes and staples the app, and verifies signatures on the final ZIP and appcast.
4. Test **Check for Updates…** from the previous build. Sparkle reads `appcast.xml` from the latest GitHub Release and downloads a version-specific ZIP. Keep the ZIP, checksum, and signed XML together. Editing the feed after signing invalidates it.

## License

Screen Reader Lab for Mac is available under the [MIT License](LICENSE). Bundled dependencies retain their own licenses.
