# Development and maintenance

## Build from source

Install Xcode with the macOS SDK and Metal compiler, Git, CMake, Python 3 and Go 1.27+.
The first dependency build needs internet access. Install an Apple Development
certificate in Xcode → Settings → Accounts → Manage Certificates. Subsequent builds
must retain the [pinned signing identity](packaging.md).

Quit the development copy in `.build/Xcode/Build/Products/Release` before rebuilding
it. Replacing a bundle while its previous process is running can make macOS reject
that process's code identity and block saved Keychain credentials. If existing
connections unexpectedly ask for passwords after a rebuild, quit that copy and
reopen the verified app before changing or resaving credentials. An installed
copy in `/Applications` is separate from the development copy.

```sh
brew install cmake  # If needed
xcodebuild -downloadComponent MetalToolchain  # If Xcode reports it missing
scripts/prepare-dependencies.sh
scripts/build.sh
open ".build/Xcode/Build/Products/Release/Farcast.app"
```

The build script prepares Sparkle from a verified binary archive and builds the VPN helper and rsync. Xcode resolves SwiftTerm. See [testing](testing.md) for the separate Python fixture environment.

## Maintenance

- Preview dependency changes with `scripts/update-dependencies.py --latest`. Add `--apply --build` to update and rebuild. libssh2 tracks an immutable master commit for unreleased fixes. Review pins and bundled notices, then verify affected protocols.
- Preview cleanup with `scripts/clean-project.py`. Stop builds and fixtures before adding `--apply`. This removes generated outputs including release DMGs. Dependency caches, installed native libraries, private test inputs and the signing pin survive.
- `scripts/clean-user-data.py` previews a permanent reset of app-owned data and credentials. Quit the app and helper and back up first. Only use `--apply` when a reset is intended, as the current user without sudo.

## Build and package

`Version.xcconfig` owns both version fields. Each `scripts/build.sh` invocation reserves the next build number. Keep the marketing version until an explicit release request. Follow the [release rules](../AGENTS.md) for the changelog and version choice.

Test the warning-free Release app, then run `scripts/build-dmg.sh` once. It packages and verifies the existing bundle. The DMG and checksum are under `.build/releases`. From that directory, run `shasum -a 256 -c` followed by the exact checksum filename printed by the script. See [packaging](packaging.md) for signing and mounted-image checks.

### Publish a GitHub update

Use the release version as the GitHub tag (for example `2.13.0`). For a different tag, set `FARCAST_RELEASE_TAG` when running `scripts/build-dmg.sh`. The script prints the exact download URL. It reads the Unreleased notes for development packages and the matching version section after release promotion.

Attach the exact versioned DMG and the accompanying `appcast.xml` from the same packaging run to the GitHub release. The checksum is optional. Keep both filenames, publish as the latest stable release and verify **Check for Updates…** from an older update-capable installation. Each packaging run replaces the local feed. Editing the XML or changing the DMG requires signing again. Existing installations need one manual upgrade to get the updater.

Contributors without the project update key can package locally with `scripts/build-dmg.sh --dmg-only`. This skips feed generation. See [signing](packaging.md) before distribution.

## Moving a checkout

After relocating the checkout, discard `.build`, `.dependencies/build`, `.dependencies/rdp-fixture` and `Vendor/Native`, then rebuild. Native build trees/install prefixes retain absolute paths. Recreate the test venv at its new location; virtual environments are not relocatable. Preserve `.local-testing`. Source checkouts and package/module downloads can remain.

## VPN helper source migration

For a separately maintained older checkout, stop builds and run `python3 scripts/migrate-vpn-helper.py --root /path/to/older-checkout` from the updated checkout. Review the diff before rebuilding. Normal Git updates already include the source move.
