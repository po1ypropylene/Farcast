# Packaging and signing

## Signing identity

Local builds use a pinned Apple Development certificate with hardened runtime disabled. Keep the owner-only `.local-signing/identity.json` across cleanups. It records the public fingerprint and designated requirement checked on rebuild and on the mounted DMG. All bundled libraries and helpers must use the same certificate.

Renew in **Xcode → Settings → Accounts → Manage Certificates**. Check public identities with `security find-identity -v -p codesigning` in the approved build environment. Select a renewed certificate with `FARCAST_SIGNING_IDENTITY=<SHA1> scripts/build.sh`. It must satisfy the recorded requirement. Changing team or channel needs a separate signing transition. Keep credential ACLs intact.

Only an explicitly requested scratch build uses `FARCAST_SIGNING_IDENTITY=-`. Its changing code hash can trigger Keychain prompts. Combining ad-hoc signing and hardened runtime causes library validation to reject bundled dylibs. Distribution requires Developer ID signing, hardened runtime and notarization. Preserve App Sandbox and library validation.

## Update signing

The release Mac keeps the Sparkle Ed25519 private key in the login Keychain under account `com.peterpo.farcast`. Keep a secure backup and retain it across Mac changes. Only the public key belongs in `Configuration/Info.plist`. Restore the matching key on a replacement Mac. Follow Sparkle’s key rotation procedure before changing the embedded key.

The build verifies the pinned Sparkle archive, embeds the arm64 framework and signs its nested installer components. Packaging checks the public key, signs and verifies the final image bytes and signs and verifies the feed before moving it into releases. Keep the image unchanged after this step, including any notarization stapling. Apple distribution signing and notarization remain separate requirements. [Publication steps](development.md#publish-a-github-update)

## Bundle and entitlements

- Recreate the generated Release app before signing. Replacing libraries in an already sealed bundle can leave invalid resources. Bundle the entire dylib closure in Contents/Frameworks with relocated load paths.
- Keep user-selected read/write and app-scoped bookmark entitlements on the parent for persistent folder access. The parent needs incoming and outgoing networking. The VPN helper inherits the sandbox and needs exactly the sandbox and inherit entitlements.
- Bundle the app’s MIT license and third-party notices. Ship the corresponding rsync source, recipe and GPL license. Sign rsync and its remote-shell helper with sandbox inheritance.

## Verify and package

`scripts/build.sh` advances the build once. Its bundle verifier checks arm64, deployment target, load paths, signatures and entitlements. Signed-parent probes exercise the loader, VPN helper startup/teardown, SSH loopback listener and bundled rsync. Run `scripts/test-signing-continuity.sh` for signing or credential-access changes.

After testing that Release app, run `scripts/build-dmg.sh`. The script checks the bundle version against Version.xcconfig, stages the app, LICENSE, CHANGELOG.md and Applications shortcut, verifies the mounted app, then ejects the volume. If detach fails, preserve the staging directory until the volume is unmounted. Verify the SHA256 in `.build/releases` using the matching `.dmg.sha256` file. The default run also writes `appcast.xml`. A local `--dmg-only` run leaves any older feed in place. Never publish it with the new image. [Release workflow](development.md)
