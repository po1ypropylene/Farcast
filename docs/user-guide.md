# Using Farcast

## Import a Farcast folder or backup

Choose **File → Import Connections…** (Shift–Command–I), **Add → Import Connections…**,
or **Settings → Storage → Import Connections…**. Apply or revert pending Storage
changes and close session tabs first.

1. Choose the `.farcast-connections` folder itself. Hidden folders are visible in
   the picker, including folders copied from another Mac or stored outside Home.
2. For key-file protection, choose its matching `.farcast-key` wherever you keep
   it. For password protection, enter the source library password. Neither changes
   your current key or protection. You can turn off **Include saved passwords and
   private keys** to import metadata without unlocking.
3. Review the connection list and choose **Merge with existing connections**
   (the default) or **Clear existing and import**. Merge skips matching stable IDs
   and keeps their existing settings and credentials; different IDs are added even
   when names match. Clear replaces current connections, folders and VPN profiles,
   and removes their associated credentials, after a destructive confirmation.
4. Import, then check the completion counts. Imported credentials use your current
   library protection, including the disclosed Keychain/local fallback in app-library
   mode. A malformed credential aborts before destination changes; retry without
   credentials only if that is what you want.

The source folder and key are read-only inputs. Keep both until you have checked
connections. Quit other Farcast instances using the source before importing. Import
does not change storage location, preferences or server trust, and never connects
automatically. Shared-folder access may require selecting folders again. Clearing
applies to credentials associated with current profiles, not unrelated orphaned
credential records. Import has no Undo after successful completion.

## Move an existing library to Farcast

Farcast starts with its own library. Importing a previous library leaves its
original data and credentials in place; do not run a data-reset script to migrate.

1. Quit the previous app. In Farcast, close all session tabs and use an empty
   library. Import refuses to overwrite existing profiles, folders or tunnels.
2. Choose **File → Import Connections… → Previous App Library…** (also available from **Add**).
3. Enable **Copy saved local credentials** only if you want to copy passwords,
   imported keys and WireGuard keys stored in local files. Copies use the selected
   storage mode’s credential protection. The original mode’s local copies are
   unencrypted, owner-only files. Keychain credentials are not copied.
4. Choose **Choose Library Folder…**. In the macOS folder picker, press
   **Command–Shift–G** and enter the previous container location:
   `~/Library/Containers/com.peterpo.UniversalRemote/Data/Library`.
   Select that **Library** directory, not Application Support or the repository.
5. Saved profiles/folders/tunnels and their IDs, notes, dates, settings and prior
   trust decisions are imported. Restored tabs stay disconnected. Enter any
   Keychain credentials again and reselect local/shared folders when macOS asks.

The importer opens a disposable copy of the database and leaves original files
unchanged. It does not export Keychain, connect to servers or copy unrelated
preferences. A rejected import preserves the original library; errors omit paths,
server information and credential values.

## Open the app

The local release build is at:

```text
.build/Xcode/Build/Products/Release/Farcast.app
```

Open it directly, or copy the app to Applications. Its protocol libraries are
bundled: users do not need Homebrew, an SSH agent, FreeRDP, or OpenSSL installed.
If macOS blocks the unnotarized app, follow the README’s
[first-launch steps](../README.md#install-and-first-launch) to approve Farcast in
System Settings → Privacy & Security.
This local development build is Apple Development signed with hardened runtime disabled,
not Developer ID signed or notarized. Enable hardened runtime explicitly when
using a real distribution identity.
A public release still needs signing, notarization, and validation on real servers.
The deployment target is macOS 27 and architecture is arm64. Intel and older macOS
releases are unsupported.

### Keychain approval after updates

Local updates retain a certificate-backed identity. When moving from an ad-hoc
build, macOS may ask again for existing saved credentials. Enter your
**Mac login/Keychain password** in the macOS
dialog and choose **Always Allow** once per saved credential to retain the approval. Future builds with the
same signing identity should reuse it. This is separate from your server password.
The app preserves existing credentials and their protection. A signing-team/channel
change, renewed certificate with a changed identity, or a locked Keychain can still
require approval; report recurring prompts rather than deleting your saved credentials.

## Connect

1. Choose **SSH Terminal**, **Remote Desktop**, **VNC Desktop**, **FTP**, **FTPS**, or **Quick Connect**.
2. Enter the protocol, name, server address, port, username and password in the
   connection editor. Server address is just the IP address or host name. Port is
   a separate field, initially 22 for SSH, 3389 for RDP, 5900 for VNC or 21 for FTP and FTPS. VNC usernames are optional except with X509Plain authentication. RDP also has an optional domain. Use the pinned **Display**, **Devices & audio**,
   **Terminal** and **Security** tabs for the applicable options. The form opens on
   **General**; tab changes keep the values you entered.
3. For SSH, choose Password or select an imported private key. Password also supports
   servers that request it through keyboard-interactive; additional codes/questions
   appear separately. Explicit Keyboard-interactive displays every server prompt.
   Keys and their passphrases can be saved on this Mac. There is no SSH-agent requirement.
4. Save the connection, or choose **Save & Connect**. Quick Connect uses credentials
   for the session only and does not create a saved profile. Its **Quick address**
   field accepts user@host:port, ssh://, rdp://, vnc://, ftp:// and ftps:// addresses; choose **Use**
   or press Return to fill the ordinary fields. Enter passwords only in Password.
5. Compare an unknown SSH host-key or untrusted RDP certificate fingerprint with
   your administrator's fingerprint before accepting it. Changed remembered
   identities trigger a separate warning. In SSH **Security**, or **General** for a desktop connection, **Forget trusted identity**
   removes the remembered exception.

Double-click a saved connection to connect. For connections with a VPN selected,
right-click and choose **Connect Direct** below **Connect** to bypass that VPN for
this session, including reconnects. The saved VPN setting stays unchanged; ordinary
**Connect** and double-click still use it. Direct connections follow the Mac’s normal
network routing. Context menus provide editing, duplication, and deletion.
Choose SSH, RDP, VNC, FTP or FTPS in Edit Connection to change a saved connection’s protocol.
While the editor is open, switching back restores that protocol’s port and sign-in
details, including an SSH key. The connection keeps its name, address, username,
and VPN selection when you switch. Save uses the selected protocol and its credentials.
When an edit changes the endpoint, sign-in, network or another session setting,
**Save & Reconnect** applies it to the open tab, including a disconnected tab.
Files and terminal appearance edits take effect on Save.
**Save** closes the editor and keeps your current tab selected.
After SSH rejects credentials, **Retry sign-in**
asks for fresh credentials instead of silently reusing the saved value. Check the
username/authentication option in Edit Connection if needed. Saving replacement
credentials remains optional; reconnecting alone does not delete the stored value.
Create folders from Add and subfolders from a folder’s context menu. Drag a
connection onto a folder label to move it there. To remove it from a folder, drop
it onto Connections or anywhere in the empty sidebar space below the list.
Search matches names, hosts, users, protocols, notes and ancestor folder names.

Connection dots use the same colours in the sidebar, tabs and bottom status bar:
orange while connecting or stale, green when connected, red on failure and grey
when disconnected. Sessions configured to use a VPN also show its profile name
and transport status in the bottom bar. Ready means the session’s VPN destination
lease is available; it does not continuously verify the remote peer’s health.
Direct sessions show no VPN indicator.

The window title shows the active connection. Rounded session tabs sit above the
lighter SSH view tabs; desktop sessions show no SSH view tabs. Terminal/Split View
show zoom controls in minus/percentage/plus order (click the percentage to reset)
and a labeled Find action. Files/Tunnels hide these tools. Status and sidebar
uptime use compact elapsed time, such as `47s`, `1:47` and `1h 02m`.

Session tabs can be reordered by dragging. Switching tabs does not reconnect or
terminate their sessions. The toolbar provides reconnect, disconnect, full screen,
and connection details. Closing a session disconnects it. Restored tabs remain
disconnected until you choose Reconnect; ad hoc connections are not restored.
Closing the last app window quits Farcast. Closing the window or choosing
Quit disconnects SSH/SFTP and RDP sessions and stops all embedded VPN tunnels
before the app exits.

In **Farcast → Settings → General → When already connected**, choose **Open a new
session** (the default) or **Switch to connected session**. Switching selects an
already connected tab for the same saved profile and route, or brings its
popped-out window forward, without signing in again. If several sessions match,
the first in tab order is selected. Disconnected, failed and connecting tabs do
not prevent a new session. Separate saved profiles remain independent even when
they point to the same server. **Connect** and **Connect Direct** reuse matching
sessions independently.

### Connection details

Connection Details opens as an overlay, keeping the session work area unchanged.
Use the pin button in its header to keep it beside the session and reserve space.
RDP resizes to the remaining area when **Resize with window** is enabled and the
server supports it. The pin choice is remembered across launches and shared with
popped-out windows. Close details with its × button or ⌥⌘I; reopening uses the saved
pin choice. Unpinning restores the full work area while keeping details visible.

Connection Details (⌥⌘I) shows the current session status, VPN lease status, latest
connection failure and timestamped activity. Desktop sessions include the initial RDP
resolution request, received server resolution and display options. Resize activity
distinguishes requests and submissions from server geometry changes and records
restrictions or confirmation timeouts. VPN Ready means a destination lease is
available; it does not continuously verify peer health. The latest failure stays
visible through recovery and disconnect. Activity is kept only for the open session
and is limited to the most recent 200 events.

### WireGuard for private servers

Open **File → VPN Connections…** to import or create named WireGuard
profiles. The first profile opens selected; New starts an Untitled VPN draft.
Import or drop a `.conf` file, or enter Interface and Peer settings. Optional DNS,
MTU, preshared key and keepalive are under Advanced. Secrets start masked; the
adjacent controls reveal, paste or clear them. Save applies edits, Revert restores
the saved values, and Done asks how to handle unsaved changes. Changing profiles
or creating another also protects unsaved edits. In an SSH or RDP connection’s editor, choose a profile under
**General → Network → Connect via** and enter the private server address. The tunnel
starts automatically and closes when its last session disconnects. SSH and RDP
tabs using the same saved profile share one tunnel. This embedded userspace transport needs no separate
WireGuard app or macOS VPN setup and does not change other applications’ routes.
Keys follow the app’s existing credential storage policy. See
[WireGuard setup and limits](wireguard.md).

### SSH

- Password, encrypted private-key, and keyboard-interactive authentication.
- Embedded SwiftTerm terminal with Unicode, ANSI colors, resizing, terminal
  search, 10,000 scrollback lines, themes, and font zoom.
- Keepalives and explicit cancellation.
- Terminal copy/paste uses the normal macOS commands. Remote escape sequences
  cannot read or replace the local clipboard.
- In **Farcast → Settings → SSH terminal right-click**, choose **Show context menu**
  (default) or **Copy or paste automatically**. Changes apply to existing terminals.
  Right-click or Control-click opens Copy, Paste, Select All and Search with Google.
  Copy/search uses selected text, or the clicked output line when nothing is selected.
  Automatic mode copies a selection first; otherwise it pastes text on the live cursor
  line and copies a clicked output line elsewhere. Files/images are never pasted.
  Menu Paste works anywhere in a connected terminal, including scrollback, and sends
  text to the remote cursor like ⌘V. Paste is disabled when disconnected or when the
  clipboard has no supported text. Cut is always disabled: a terminal selection cannot
  safely delete remote input. For automatic mode, the cursor line
  approximates editable input; full-screen programs and wrapped prompts may differ.
  Mouse-aware programs receive right-click normally; hold Shift for local actions.
- SFTP opens on demand over the same authenticated SSH connection. No local shell
  process or SSH agent is started. Normal remote shell commands may also read/write
  files on the server.
- `~/.ssh/config`, ProxyCommand, jump hosts, SSH certificates, and
  hardware-backed private keys are outside this release's supported configuration.

### SSH tunnels

The **Tunnels** page keeps its header and cards in one centered column. Its empty
card offers **Local forward**, **SOCKS5 proxy** and **Remote forward** shortcuts that
open the editor with that type selected. Saved rules with **Start on connect** off
appear as stopped cards with a **Start** button. **Edit saved tunnels…** appears only
when saved rules exist.

Use **Add Tunnel…** in a connected SSH session’s **Tunnels** view to add a live
tunnel. **Save to this connection** is the default for saved connections;
**This session only** leaves the saved defaults unchanged and ends at reconnect.
Use the card’s **…** menu to Edit, Duplicate or Remove. Edits replace that tunnel’s
listener and connections without reconnecting SSH. Choose **Start now** to start
it immediately, and **Start on connect** for the saved default.

The connection editor’s **Tunnels** tab edits saved defaults for the next
connection. **Edit saved tunnels…** links there from the live view; saved cards
show status when that rule is also live. Validation starts after editing and
leaving a field or attempting Save. Errors appear once under the fields, with a
short footer summary. Empty fields initially show placeholders.

| Type | Listener | Destination |
| --- | --- | --- |
| Local forward | This Mac, 127.0.0.1 or ::1 | A fixed service reached from the SSH server |
| SOCKS5 proxy | This Mac, 127.0.0.1 or ::1 | CONNECT destinations requested by applications; names resolve on the SSH server |
| Remote forward | An explicit address on the SSH server | A fixed service reached from this Mac |

For example, a local rule listening on 127.0.0.1:15432 with destination
db.internal:5432 lets a Mac database client connect to 127.0.0.1:15432. A remote
rule listening on the server's 127.0.0.1:8080 with destination 127.0.0.1:3000
exposes a Mac service to programs on that server. Server policy may reject rules
or restrict remote binding. Selecting a non-loopback remote address may expose
the listener to other machines when the server permits it.

Leave the listen port empty for **Auto**, or enter a fixed port. The Tunnels view
shows the actual port, state, active connection count and actionable failures.
Use the copy button for host:port; SOCKS5 also offers a socks5:// URL. Fixed-port
collisions fail instead of choosing another port. Up to 16 rules share the same
SSH login, with up to 64 active forwarding connections across the session.

Configure proxy-consuming applications explicitly to use the SOCKS listener.
It supports SOCKS5 CONNECT with IPv4, IPv6 or a domain name and no proxy password;
other local programs can also access it. BIND, UDP, HTTP CONNECT and automatic
system-proxy configuration are unsupported. SSH protects the Mac-to-server hop;
use the destination application's encryption where required beyond that server.

Terminal, SFTP and tunnels share authentication and the selected VPN
transport. Forwarding remains serviced during file transfers and overwrite
prompts, and active rules use the smaller interactive file-transfer budget.
**Stop** closes that rule's listener and current connections. Other rules and
terminal/files remain usable. **Cancel** in Files affects only file work.
Disconnect, reconnect and Close Session ask for confirmation when tunnels or SFTP
file work are active. **Session → Disconnect All** (⇧⌥⌘D) ends all sessions and uses
the same conditional confirmation. Remote applications' unsaved editor state cannot
be detected through the terminal protocol; save remote work before ending its session. Disconnecting or closing closes all listeners; reconnect restarts
enabled rules and may assign new automatic ports. A detached session keeps its
tunnels until the session itself disconnects.

Accounts that allow forwarding but deny both shell and SFTP open in **Tunnels**;
unavailable terminal/file modes are disabled. Forwarding permission is checked
when the server receives each listener or destination request, so a successful
login alone does not mean every rule will work.

### SSH file transfer

During a transfer, you can open folders, enter paths and refresh either Files pane. The transfer continues between the locations you selected when you started it.

In Files, choose Automatic, rsync only or SFTP only. Automatic selects the
highest runnable rsync version on each end and uses SFTP if rsync cannot start.
Farcast includes rsync for Macs where App Sandbox blocks external installations.
Compress applies to the next rsync copy. Use the overwrite menu to ask, replace
or skip. Open the Files tab in Edit Connection for version details, Re-check,
path overrides and supported extra options. Moves use SFTP source verification.

Connect with an existing SSH profile, then choose **Files** in its session tab.
**Split View** keeps the terminal above the local and server file panels; **Terminal**
returns to the full terminal. Switching views preserves the same signed-in session.
Terminal and Split prioritise keyboard responsiveness during transfers. Files
uses the larger transfer pipeline for maximum throughput, which can help on
high-latency links. Switching back to Split may briefly wait for queued file data
to drain before the terminal becomes responsive.
The server must allow its SFTP subsystem for browsing and file inspection. If it refuses an
interactive terminal or ends the shell, the app checks SFTP and switches to
**Files** when available. **Terminal**, **Split View** and terminal tools are disabled
for that connection. Reconnecting checks the server's capabilities again.

- The left panel starts at your actual Home folder. macOS asks for folder access
  the first time; approve Home to remember that permission for future sessions.
  Type or paste a path and press Return, or click the triangle at the right edge to show recent folders over the file pane. Typing filters the suggestions in either pane.
  Press Return to open your entry, or use the arrow keys and Return to open a suggestion.
  Local history is shared across connections. Use **Choose local folder** to grant access. No credentials are added.
- The right panel starts in the server's SFTP home folder. Double-click folders,
  use the parent arrow, type or paste a server path, pick a recent folder for this connection, or use **Back/Forward** to revisit
  successfully opened folders. Recent server listings may be cached for up to
  30 seconds; the status bar identifies cached results. **Refresh** always reads
  the server again. Remote changes made in this tab invalidate cached listings;
  reconnecting clears both the cache and navigation history.
- Filter either panel by filename. Matching ignores case and accents and does
  not query the server or search inside subfolders. Hidden items are deselected;
  **Select All**, transfers and context actions apply only to visible items.
- Select files and folders with Command-click or Shift-click, then choose
  **Upload →** or **← Download**. Folders include their nested contents and empty
  folders. Selected items run sequentially; the batch stops at the first error.
  You can also drag selections or Finder files anywhere in the destination file
  area, even when empty. Drops copy into the open folder; open a subfolder first
  to use it as the destination.
- Right-click a selection for **Open**, **Rename**, **Cut**, **Copy**, **Copy Path(s)**,
  upload/download, **Paste into this folder**, **New Folder**, **Select All** and
  **Refresh**. Local items also offer **Reveal in Finder** and **Move to Trash**;
  server items offer confirmed permanent **Delete**, including folder contents.
- Copy/Cut uses a file buffer within the current SSH tab. Navigate or choose
  another local folder, then Paste on either side. It supports local-to-local,
  server-to-server and cross-side copies/moves. Copy Path writes newline-separated
  paths to the Mac clipboard; Paste does not read the Mac clipboard. Disconnect
  clears the file buffer. Copied local sources retain their selected-folder access.
- Same-side moves rename items when possible. Cross-side moves copy first and check
  source metadata again before removing originals. Moves require confirmation;
  completed batch items stay completed when a later item fails. Work with sources
  that other clients are not editing: SFTP metadata cannot establish a transactional
  snapshot or detect every concurrent content change.
- Opening a local file uses its default Mac application. **Open local copy…** on
  a server file downloads a snapshot into the app's temporary previews folder, then
  opens it locally. Edits are not uploaded automatically. Previews remain temporary
  local files until macOS removes them; do not rely on them for saved work.
- Upload/download file conflicts offer **Stop Transfer**, **Overwrite Once**, or
  **Overwrite All** for the remaining batch. Matching folders merge their contents;
  each conflicting file follows the chosen policy. SFTP refuses links. Rsync preserves links inside transferred folders. Both engines check the top-level destination type. Completed items remain if you stop the batch.
  With SFTP, downloads publish atomically after completion and upload overwrites retain the old
  file until an atomic server rename succeeds (requires the OpenSSH POSIX rename
  extension). Unsupported servers retain the original and report an error.
  Same-side local copies and renames still refuse existing destinations.
  Failed folder operations may leave completed files or partial folders. Refresh to inspect.
- Drag selected local files/folders onto the server list to upload; drag server
  items onto the local list to download. Folder rows are destinations; dropping on
  the list background uses the displayed folder. Finder files/folders can also be
  dropped onto the server panel. Dragging copies items and does not remove sources.
- **Cancel** stops current file work and the remaining batch while retaining the
  SSH terminal/login. A pending network request drains before its file handle closes;
  up to the current 4 MiB upload window may finish. Interrupted uploads and recursive
  batches can leave partial destinations. Closing the tab disconnects everything.
  Completed rename/Trash actions cannot be undone by cancellation.

Symbolic links and special files are displayed but not followed. Recursive copying,
transferring or deleting a tree containing them fails its preflight without modifying
that tree's destination or removing its sources. Tree operations are limited to
20,000 items and 64 folder levels; remote listings require UTF-8 names and file-type
attributes. Server-to-server copies stream through a temporary local tree and need
sufficient local disk space. Local file publication requires hard-link support.
Resume and dragging server files directly into Finder remain unsupported.
File operation stalls disconnect SSH after 30 seconds without transfer progress;
the SSH connection remains usable after cancellation, including file-only sessions.
See [known limits](validation.md) for remaining interoperability checks.

### RDP

RDP sessions disconnect when the Mac sleeps. Farcast stops the connected timer and
hides the old desktop, including after waking. In **Farcast → Settings → Remote
Desktop**, enable **Automatically reconnect RDP after Mac wakes** to reconnect
interrupted sessions in the same tabs after wake. This is off by default; otherwise
choose Reconnect yourself. Automatic recovery waits for the old connection to close
and uses the session’s sign-in details in memory. Closing, disconnecting or cancelling
a session prevents its automatic wake recovery. Display sleep alone does not disconnect.

- If an established connection is lost, Farcast shows its status and tries to
  reconnect in the same tab up to three times, after 2, 5 and 10 seconds. A stalled
  protocol worker shows **Stale** while it is stopped. **Cancel connection** stops
  recovery; after the final failure, choose **Reconnect** when ready. Explicit
  server logoff and sign-in/trust failures require manual action. Recovery cannot
  detect a frozen Windows application while the connection itself remains healthy.
- Embedded FreeRDP desktop, TLS, and Network Level Authentication (NLA).
- Certificate chains and host names evaluated through macOS Security.framework.
  Untrusted certificates require explicit approval; trust exceptions are scoped
  to host, port, and protocol. No accept-all certificate setting is enabled.
- BGRA framebuffer rendered through Metal. In **Display**,
  choose **Fit to window**, **100% with scrolling**, or **Match window at connection**.
  Fit scales the entire desktop. The separate **Resize with window** checkbox
  requests server resizing and takes precedence over the Display menu, fitting the
  desktop while waiting or when unsupported. It is off by default for new connections
  and always editable. With resizing enabled, the initial resolution uses the settled
  window size in every Display mode, and subsequent resizing follows the window.
  With resizing off, Match window at connection uses the current window for the
  initial resolution and hides the resolution controls; other modes start at the
  selected resolution. Turn resizing off to restore
  fixed-resolution behavior. 100% uses
  one remote pixel per Mac point, with your chosen desktop dimensions. Choose a
  preset in **Resolution / Initial resolution**, or **Custom…** to enter width and
  height (200–8192 pixels each); existing custom sizes remain editable. Match window
  starts at the available desktop area and, with resizing off, keeps that resolution until reconnecting;
  shrinking the window adds scrolling. Use scrollbars or Option-scroll to pan;
  ordinary scrolling goes to Windows. Display changes apply after reconnecting.
  **Open in full screen** disables the windowed display mode and resolution controls
  because full screen uses the selected displays’ sizes. Turn it off to edit the
  retained windowed settings; all-monitor and Retina choices remain available.
- In **Display**, enable **Open in full screen** to start on the current display after
  authentication. Enable **Use all monitors** for separate remote monitors matching
  the connected screens; these use their screen sizes instead of the preset/custom
  resolution. Mirrored displays are represented once. The session opens full screen
  only after the server confirms its geometry (and monitor layout for multiple screens).
  Missing or restricted confirmation keeps the desktop in the workspace with a notice.
- **Optimize for Retina** requests more source pixels and Windows UI scaling using
  each screen's backing density. The selected resolution becomes a **Logical size**
  in Mac points (custom units change to **pt**); stored numbers are preserved when
  toggling Retina. For example, a 1440 × 900 point region on a 2× display
  requests 2880 × 1800 pixels and 200% desktop scaling. Fixed/100% modes then map remote
  pixels to backing pixels. **Resize with window** uses the usable viewport's Mac points
  when Retina is off, or its backing pixels and matching desktop scale when Retina is on.
  Windows policies and application DPI support can
  affect sharpness and UI size. More pixels require more memory and bandwidth.
- **Resize with window** updates the single-monitor remote desktop on the same
  connection after dragging ends or a short debounce. The existing image fits locally
  while Windows changes resolution. A server without Display Control, or one that
  restricts/ignores an update, keeps its actual desktop size and shows a notice.
  Another viewport change can request a new size. Resizing the aggregate workspace
  view of a multi-monitor session keeps its negotiated monitors unchanged.
- Click **Exit Full Screen** or press **Control–Command–F** to return without disconnecting;
  click **Enter Remote Desktop Full Screen** in the top-right toolbar to return to full
  screen on the same connection. This also works in detached session windows and after
  windowed startup. Confirmed multiple monitors are reused; a single display fits the
  current remote desktop resolution. Escape stays available to Windows. Display hotplug, rotation or topology changes return
  the session to the workspace: reconnect to use the new arrangement/density. Live
  multi-monitor topology updates are not implemented. Each monitor is limited to
  200–8192 pixels per side; the combined desktop is limited to 16384 pixels per side
  and 64 Mi pixels. Unusable layouts fail explicitly; try disabling Retina or all monitors.

- Mouse, keyboard, scrolling, remote cursor, Unicode text input, and
  **Ctrl + Alt + Delete**.
- Optional text, file and folder clipboard sharing while the session is selected. It defaults off.
  Enable **Share clipboard** under **Devices & audio**, save and
  reconnect. Use Command+C / Command+V or Control+C / Control+V inside Windows.
  Command+C/X/V/A map to Windows Control shortcuts; otherwise Command maps to the Windows key;
  app shortcuts such as Command+W and Command+Q remain local.
  Copy files/folders in Finder and paste into Windows Explorer, or copy in Explorer
  and paste into Finder. Copying in Windows advertises file availability on the Mac
  without downloading the contents. A Mac pasteboard consumer requesting the file
  URLs (normally Finder Paste) starts the download; the desktop status shows progress.
  Remote file offers stay on this Mac and are excluded from Universal Clipboard
  syncing to other Apple devices, so that syncing cannot initiate the download.
  Only fully downloaded batches become usable local file URLs. Clipboard managers
  that request file URLs can also trigger a download.
  Transfers always copy; they do not delete the sources, even when Cut is used.
  The server must permit file clipboard redirection. Local files need readable
  access and Windows-compatible names; symbolic links and special files are refused.
  Remote temporary storage is limited to 8 GiB and 20,000 entries per batch.
  Copying something else, switching tabs or disconnecting cancels an unfinished
  download. Once ready, completed files remain available after disconnect while the app
  remains open and the clipboard owns them. Keep the app open until Finder finishes
  copying; these temporary files are not permanent storage. Last-write timestamps
  are preserved.
- Configure **Local folders** under **Devices & audio**. Use
  **Add Folder…**, choose the Mac folders, give each a unique drive name,
  save and reconnect. Windows exposes them in **This PC** and at
  `\\tsclient\DriveName`; no drive letter is assigned automatically. You can map that
  path to a drive letter using Windows Explorer if desired.
  **Read-only** defaults on. Turning it off allows the server to create, change,
  rename and delete the selected Mac folder's contents directly. No other Mac
  folders are automatically shared. **Choose another folder…** repairs unavailable
  access; **Remove** stops exporting it after reconnect. The server must permit
  drive redirection, independently of the clipboard setting. Symlinks/special files
  are unavailable, and advanced Windows filesystem features such as change
  notifications, byte-range locks and ACL editing are unsupported.
- Remote sound plays through this Mac by default. Turn off **Play remote sound on
  this Mac** under **Devices & audio** to mute it after reconnecting.
  The server must allow audio playback redirection. Microphone sharing is unavailable.
- US physical scan-code layout plus Unicode text input. Additional physical
  keyboard layouts, advanced IME behavior, live monitor-topology changes, hardware video
  decoding, microphone capture, RD Gateway, RemoteApp, smart cards and printers
  are not included in this release.

## FTP and FTPS

Choose **New FTPS Connection**, enter the server, username and password, and select
**Direct** or a VPN under **Connect via**. Farcast uses explicit TLS on port 21
and other custom ports. Set port 990 for implicit TLS. The certificate must be
trusted and match the server address. Choose **FTP** only when plain text is
appropriate. Anyone able to read the unencrypted traffic can see the password
and file contents, including beyond the VPN endpoint.

The connection opens directly in **Files**. Browse, drag files or folders between
panes, and choose how to handle existing files as in SFTP. Both protocols use
passive mode. Allow the server’s passive ports on the selected route. The server
must provide UTF-8 MLSD or Unix-style LIST listings.

Rename or move items on the server with Rename or Cut and Paste. To move between
the Mac and server, copy, check the result and delete the source separately.
Copying within the server uses temporary space on your Mac. Uploads use a
temporary sibling and require server rename support. Some servers refuse to
replace existing files. An interrupted upload can leave a hidden .farcast- file.

## Take a session screenshot

Click the camera in the session toolbar, press **Shift–Command–S**, or choose
**Session → Take Screenshot**. You can also Control-click a session tab and
capture that tab. SSH captures the visible terminal, including the terminal pane
in Split View. RDP and VNC keep the desktop’s native pixel resolution. When the
visible area shows only part of the desktop, choose **Capture Entire Remote
Desktop** to include the rest.

Farcast saves PNG files to Desktop by default. The first time you save, macOS
asks you to select a folder so Farcast can retain access. Choosing **Not Now**
copies that capture to the clipboard. In **Settings → Screenshots**, choose a
different folder, JPEG, clipboard copying, preview feedback, or shutter sound.
For a one-off destination, open the camera menu and choose **Save Screenshot
As…** or **Copy Screenshot to Clipboard**. Clipboard screenshots use PNG.

## Shortcuts

| Action | Shortcut |
|---|---|
| New connection | Command+N |
| Quick Connect | Command+K |
| Find in SSH terminal | Command+F |
| Reconnect | Command+Shift+R |
| Close selected session | Command+W |
| Show connection details | Command+Option+I |
| Settings | Command+, |

## Privacy and storage

- SwiftData stores folders and connection metadata in the app container by default,
  or in your selected connection folder. Passwords and private-key bytes are excluded
  from its schema.
- In the original storage mode, Keychain stores credentials by connection UUID,
  with device-only accessibility. If unavailable, credentials use owner-only,
  unencrypted files in
  `~/Library/Application Support/Farcast/Credentials` (directory 700, files 600).
  Folder mode supports AES-128 key-file/password protection or unencrypted files.
  Deleting a profile also deletes its credential item in the active storage;
  duplicating a profile does not silently duplicate credentials.
- UserDefaults stores appearance, restored tab IDs, and explicitly trusted server
  fingerprints. Profiles and trust preferences are local and do not sync.
- Diagnostics record connection states, not credentials or terminal contents.
  There is no telemetry, updater, cloud account or background service.

See [local testing](local-testing.md) for the optional test-server import workflow.

## Connection windows and file-access setup

Use **Pop Out Connection** in the active connection toolbar to move SSH/SFTP or RDP
to a separate resizable window. Desktop windows start at the current remote resolution,
accounting for Retina density and native controls, up to the screen's usable area.
The existing connection stays authenticated. Use
**Return to Workspace**, or close that window, to return the live connection to its
tab. **Session → Close Session** disconnects and closes it. Session commands act on
the focused connection window. Window placement is not restored at next launch.

On first opening Files or Split, Farcast offers Full Disk Access setup. Open System
Settings → Privacy & Security → Full Disk Access, add Farcast with **+** if necessary,
and enable it. macOS may request a restart. Return to Farcast and click the local
folder path to choose Home or another folder; Home access is remembered. The shield button in
Local Mac reopens these settings. Choosing a folder alone lets you continue with
files macOS permits. Full Disk Access still requires a sandbox folder grant.

SFTP counts all files recursively across the selected items before copying and
shows one combined “File X of Y” counter. Empty files count; folder entries do not.
For multiple files the progress bar shows the fraction of files completed across
all selected folders. For a single file it shows the fraction of bytes transferred.
SFTP shows the average transfer speed of the current file in bytes per second.
The rate resets for each file in a folder transfer and disappears after the request
finishes or is cancelled. RDP file-clipboard messages share the bottom connection
status line, keeping the desktop height unchanged.

## VNC desktops

Choose **Add → New VNC Connection**, **VNC Desktop**, or select VNC in Quick Connect.
Enter the host and TCP port (default 5900); display `:1` normally uses port 5901.
Use the server’s VNC password, which may differ from the account password.
Classic VNC authentication uses only the first eight Latin-1 password bytes.
No-password servers accept an empty password. A username is needed only for
VeNCrypt X509Plain; X509Vnc uses the VNC password. Authentication rejection offers
Retry sign-in. Credentials follow the same disclosed saving policy as SSH/RDP.

Under **General → Network → Connect via**, choose a WireGuard profile to use the
same shared tunnel as other sessions. Plain VNC does not encrypt the desktop or
verify server identity; use WireGuard on untrusted networks. VeNCrypt X509None,
X509Vnc and X509Plain use TLS 1.2 or newer and require approval of the certificate
fingerprint for the original server endpoint before credentials are sent.
Anonymous TLS, legacy Apple DH/Kerberos modes and proprietary RealVNC
security modes are unsupported; configure a supported server mode.

**Display** offers Fit to window, 100% with scrolling and startup full screen.
The server controls desktop resolution. Window resizing only fits the local view;
server-initiated size changes update it. The full-screen action reuses the current
connection on one Mac display. Control–Command–F exits full screen.

For an Apple-silicon Mac running macOS 14 or later, select **Remote desktop is a
Mac** under **General → Sign in**. Enter the Mac account username and password,
not a separate VNC password. Verify the Apple RSA public-key fingerprint before
approving its identity; this trust decision is separate from VNC TLS identities.
The option requests one virtual display and can blank the Mac’s physical display
while the session is active. Existing profiles keep this option off.
When the Mac requests session selection, Farcast can hand off the same credentials
through Apple's encrypted desktop-login exchange. This does not guarantee that
macOS will unlock an existing desktop: its session state and security policy may
still require the password inside the remote screen. The fixed handoff fields
support up to 63 UTF-8 bytes per username/password, without embedded NULs; Farcast
reports unsupported values instead of truncating them.

In **Display**, choose an initial resolution, **Optimize for Retina**, or
**Resize with window**. The maximum backing size is 3840 × 2160 pixels; Retina
uses two backing pixels per logical point, limiting logical size to 1920 × 1080.
The Mac confirms its actual geometry and may select a different size. Connection
Details records requests and received geometry. Display changes apply on reconnect.
For direct connections, this experimental mode tries encrypted Adaptive HEVC
video with hardware decoding and falls back to full-quality TCP if negotiation or
video startup fails. Close another screen-sharing client if it occupies the media
port. Connection Details identifies Adaptive HEVC after the first decoded frame.
The Mac draws the pointer in its desktop image. Farcast suppresses its local
pointer over the connected desktop, including full screen and TCP fallback, and
keeps the normal local pointer over controls and letterboxing. Audio and HDR are
not supported. A selected VPN uses full-quality TCP for the complete connection;
media traffic does not bypass it.

A TCP error such as “No route to host” occurs before authentication. Check network
access and **System Settings → Privacy & Security → Local Network → Farcast**.
After a development rebuild, macOS may require turning the existing permission off
and back on, especially when multiple Farcast copies are present.

Click **Paste Text from Clipboard** in the session bar or Session menu (or press
Command–V while the desktop has focus). This takes a text snapshot only when
requested and simulates keyboard presses in the focused remote application.
Tabs and newlines are typed too, so select the intended remote field first.
Unicode support depends on the server/application’s X11 Unicode keysym handling.
Up to 16,384 Unicode scalars are accepted; other control characters are refused.
**Cancel Typing**, switching sessions and disconnecting stop the remaining text;
characters already sent remain. No automatic VNC clipboard/file sharing occurs.
**Ctrl + Alt + Delete** is available in the session bar and Session menu.

Standard RFB can support clipboard text, but Farcast’s VNC workflow uses explicit
keyboard typing. VNC file transfer, audio, server cursor images, standard-VNC remote
resolution requests and multiple local full-screen monitors are unsupported. Compatibility
with production VNC servers, remote keyboard layouts and IME still needs live testing.

## OpenVPN connections

Open **File → VPN Connections…**, choose **New**, select **OpenVPN**, and import a
`.ovpn` / `.conf` file, a ZIP bundle, or its extracted folder. A bundle must contain
one configuration; referenced certificates and keys are combined automatically.
For a configuration selected alone, use the import review’s **Choose…** buttons to
select each referenced certificate or key. Review then Import, or Cancel to leave
the draft unchanged. Supply a username/password when required, and a private-key
passphrase if the client key is encrypted. Give the profile a name and Save. In a saved
SSH, RDP, VNC, FTP or FTPS connection, choose that VPN under **Connect via**.

Sessions using one VPN profile share its tunnel. Only Farcast traffic uses it;
macOS networking stays unchanged. Disconnect its sessions before changing the
configuration or credentials. A missing/deleted profile or failed VPN never causes
a direct connection. Credentials and imported profile secrets use the selected
storage mode: original Keychain/local fallback, or the configured folder protection.

Supported profiles use TUN over UDP or TCP, certificates/keys, and certificate or
username/password authentication. For NETGEAR Orbi, download **For Smart Phone**
from the router’s VPN Service page. Its desktop “nonwindows” export uses TAP, which
Farcast detects with instructions to obtain the TUN export. ZIP is a common delivery
container, not a separate OpenVPN profile format. Bundled scripts are never run.

Older servers using `comp-lzo` require explicit **Allow legacy incoming LZO compression**
in the import review. Outgoing data remains uncompressed; disabling server compression
is preferable. Legacy AES-CBC ciphers are supported. Scripts, plugins, proxies, TAP,
other compression modes, interactive MFA and route exclusions remain unsupported. Server
certificate verification remains enabled. WireGuard remains available in the same library.

## Organize the sidebar

Use folder chevrons to show or hide connections; the choice survives renaming and
relaunch. Folder context menus create connections or subfolders, rename folders,
and confirm deletion. Deleting a folder moves its contents to the parent and keeps
saved credentials. Search includes folder paths and temporarily expands matches.

Folder drops move profiles. The footer counts saved connections. The Connections
heading appears only for ungrouped profiles. Folder counts include descendant connections.

Rows keep the host visible ahead of long usernames. Hover for the full endpoint,
protocol and VPN route, or choose Get Info for folder, VPN, last-connected time and
notes. SSH, RDP and VNC have different symbols; a shield marks VPN routing. Its color
shows the session's destination-lease state, not continuous peer health. Session
status dots also have text labels; saved profiles without tabs have no status dot.
Click the status-bar address to copy the host, or the VPN segment for session details.
A waveform on a background SSH tab indicates output since it was last selected.

Choose **Add → Import from ~/.ssh/config…** to select a config and review literal
Host aliases before importing into SSH Config. Matching Host defaults use the first
value for address, user and port; wildcard aliases are not separate connections.
Hosts requiring ProxyJump or ProxyCommand are omitted. Include files, Match blocks,
keys, passwords, trust decisions and all other SSH options are not imported. No
connection starts automatically; edit imported profiles before connecting. Existing
SSH endpoints with the same username and port are skipped.

## Experimental RDP features

Farcast → Settings → Remote Desktop offers an off-by-default experimental switch
for GFX/H.264, immediate input wakeups and dirty-region updates. Reconnect to apply
a change. Disabling also hides experimental metrics in Connection Details
immediately. GPU texture writes count cumulative local memory transfers, not
network uploads or SSD writes. H.264 requires server support and selection.

## Choose connection storage

Open **Settings → Storage**. The status strip shows the active library and its
credential protection. Choose **In Farcast’s app library** to retain the original
storage, or **In a folder I choose** for configurable folder storage. Changes stay
pending until you review and confirm them; **Revert** restores the active settings.
When local fallback credential files are present in the app library, Settings
shows an explicit unencrypted-files warning without querying Keychain.

Folder mode defaults to `~/.farcast-connections`, containing saved connections,
folders, VPN metadata and credential records. **Use Default Folder…** asks you to
authorize your home directory; **Choose Folder…** selects another location. The
default directory is hidden in Finder; **Reveal** opens the selected location.
The app remembers sandbox grants; revoked grants require reselection.

Folder credentials support **Key file** (the default), **Password** and **Unencrypted**. Hostnames, usernames and connection names are
stored as plain text. Passwords and imported private keys use the selected
protection. Unencrypted mode saves readable local files.

The labeled **Key file** row shows its path and whether the file is accessible.
**Change Key → Generate New Key…** asks for a filename, then a destination
folder. Generation defaults to `~/.farcast-key`, creates 16 random bytes in an
owner-only file and never overwrites an existing file. Generating a key creates
a file immediately; reverting the settings does not delete it.
**Use Existing Key…** selects a regular, raw 16-byte key file. Selecting or
generating a different key does not change active credentials until you confirm
re-encryption. Keep the original key for older backups and migration sources.

**Back Up Key…** copies the selected key into a user-chosen directory as
`farcast-key-backup`, with owner-only permissions and no overwrite. Keep it
separate from the connection folder. A successful backup is remembered for that key and
shown as a backup date with **Back Up Again…**; Farcast cannot verify that the backup still exists.
The info button beside protection explains encryption and key changes. Closing Settings
with pending edits offers review, discard or cancel. Losing the key or password makes encrypted
credentials unrecoverable. Keep the original key at the absolute location recorded
in the library when reopening it. Password mode uses PBKDF2-HMAC-SHA256 with a
random salt and asks you to unlock at launch; the password stays in memory.
Both encrypted modes use authenticated AES-128-GCM.

**Change Location…** (or **Apply Changes…** when protection also changes) opens a review showing source, destination, protection,
connection/VPN counts and readiness. **Migrate and Switch** copies saved
connections, folders, VPN profiles and their credentials, retaining IDs and the
original source. Keychain may ask for authorization; inaccessible credentials
stop migration. The review can close ordinary session tabs; finish transfers and
tunnels or close those tabs in the workspace first. Connection/import editors
must also be closed before switching.

Migration requires an empty destination without conflicting credentials. For an
existing Farcast library, **Use Existing Data** opens it without migration or
replacement; its recorded protection is fixed until opened. **Switch Without
Migrating** starts an empty folder or opens the original app library as it stands.
**Cancel** leaves the active storage untouched. Preferences and endpoint trust
remain on this Mac. No sessions connect automatically after switching.

For the currently open folder, **Change Protection…** reviews re-encryption or
saving without encryption. All credentials are staged before the manifest is
replaced; superseded credential files are removed after success. Older backups
and migration sources can retain previous copies. Only one Farcast instance
should use a library at a time. Back up the complete folder while Farcast is quit,
together with a separate copy of the key.
