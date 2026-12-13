# Architecture

## Session ownership

The main-actor workspace owns each RemoteSession, its connection draft snapshot and persistent terminal or desktop surface. Recreating a view or returning a detached window must preserve the session. Generation IDs reject callbacks from retired attempts. Disconnect cancels prompts and transport work. Wait for worker cleanup before reconnecting.

RemoteSession holds local idle sleep requests by session UUID through the main-actor PowerAssertionManager. It applies saved defaults on first connection and defers release through RDP worker cleanup until the retry decision. Changing views or windows leaves the requests intact.

Each native adapter owns its protocol handles on its worker. Deliver UI updates on the main actor. SSH terminal output uses backpressure. Desktop producers publish the latest frame to a bounded mailbox so rendering cannot accumulate stale frames. Immutable snapshots also supply screenshots. Keep conversion and file writes off the main actor.

## Application updates

One app-scoped Sparkle controller checks the public GitHub latest-release feed. Sparkle compares integer bundle builds and verifies Ed25519 signatures on the feed and archive. Its installer XPC service uses the two bundle-specific Mach lookup exceptions. Farcast downloads through its existing network entitlement. A requested relaunch waits for active workspace sessions, tunnels and file work, then uses normal application shutdown.

## Persistence and trust

SwiftData stores profile, folder and VPN metadata. Preserve entity names, UUIDs and optional-field defaults when migrating. In particular, both VPN engines use the existing SavedWireGuard identity and wireGuardID relationship. Resolve credentials through the active library’s credential store. Keep passwords, private keys and imported OpenVPN configuration out of metadata, previews and diagnostics.

The app library uses device-local Keychain records or an owner-only unencrypted fallback (700 directory, atomic 600 files). Folder libraries use key-file or password AES-128-GCM protection, or explicit unencrypted storage. Stage credentials before switching the manifest. Storage changes and imports require review. Open a private copy of an imported SwiftData store because opening the source can migrate or checkpoint it. Preserve source credentials and bookmarks’ access boundaries.

Trust belongs to the logical server, protocol and port, including through a VPN. Retain hostname validation for CA-backed certificates and require explicit decisions on unknown identities. A test-server import cannot grant trust.

## SSH and files

One authenticated libssh2 worker serves the shell, on-demand SFTP, forwarding and rsync exec channels. Retry nonblocking calls with their pending buffers intact. Bound forwarding queues and yield between file operations so typing and disconnect remain responsive. Shell refusal can leave a usable file-only session.

The bundled rsync process hands its streams to the worker via a signed remote-shell helper and inherited socketpair. Only the worker opens the exec channel. Quote the remote path as a literal. Automatic can fall back on startup failure. SFTP handles browsing, remote copies and verified moves. Snapshot source and destination before a transfer so navigation cannot redirect it. Stage replacements, enforce traversal and identity checks, and verify the source before deleting it during a move.

Local forwards and SOCKS5 CONNECT listen on loopback. Remote listeners depend on SSH server policy. A tunnel rule owns its listeners and active flows. Stopping one rule must leave other channels running.

## FTP and FTPS

The shared Files controller sends jobs to the SSH worker or a serial FTP worker using system libcurl. FTPS requires verified TLS on control and passive data sockets. Stage replacements beside the destination. Cross-system moves require separate copy and delete operations.

## Remote desktops

Only a mounted viewport in the current presentation slot can reclaim the persistent desktop after a pop-out returns.

FreeRDP owns RDP transport, authentication and channels. Keep input ordered across graphics reactivation and release held keys on focus changes. Distinguish requested geometry from server-confirmed pixels during resize and full-screen transitions. Only established sessions qualify for bounded automatic recovery. Experimental GFX can retry compatible graphics once when initial frames fail. [Keyboard contract](rdp-keyboard.md)

RDP drive exports hold security-scoped bookmarks to selected roots. Enforce read-only access, reject traversal and symlinks, and retain the scope until pending operations retire. Clipboard file offers advertise metadata first. Fulfill on demand, cancel on ownership loss and publish URLs only for complete batches.

The VNC worker owns the RFB socket, TLS, decoder and framebuffer. Bound rectangles and payloads before allocation. Mac mode is explicit and requires verifying the Apple RSA identity before sending credentials. Adaptive video and TCP frames share the desktop presentation surface.

## Private VPN transport

All protocols acquire independent destination leases on a userspace helper shared by VPN profile. The signed FarcastWireGuard executable serves both engines. Pass secrets through anonymous pipes and authenticate loopback listeners with per-lease tokens. FTP authenticates each socket on its lease and supplies a port. Passive sockets stay on the control peer’s address. Disconnect releases one lease. Final release stops the helper, and helper failure interrupts all affected sessions. Never retry direct on a missing profile, denied route or failed tunnel. macOS routes and DNS stay unchanged. [WireGuard routing](wireguard.md)

See the [agent guide](../AGENTS.md) for source placement, [UI guidelines](ui-guidelines.md) for native controls and [validation](validation.md) for interoperability limits.
