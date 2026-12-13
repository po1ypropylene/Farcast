# Using Farcast

[Install Farcast](../README.md#install) on an Apple silicon Mac running macOS 27 or later.

## Update Farcast

Install the first update-capable version manually in Applications. Choose **Farcast → Check for Updates…** at any time. **Settings → General → Software Update** shows the last check and controls daily checks and optional automatic downloads. Checks contact GitHub while Farcast runs.

Review the release notes and choose when to install. If a restart is pending, finish transfers and disconnect active sessions, including detached sessions. Farcast can restart as soon as they finish.

## Connect

Press **⌘N** to create a saved connection or **⌘K** for Quick Connect. Choose SSH, RDP, VNC or FTP/FTPS, enter the server address and sign-in details, then connect. SSH accepts passwords, imported private keys and interactive prompts. Compare any unfamiliar host key or certificate fingerprint with one supplied by your administrator before trusting it.

On **FTP/FTPS**, leave **Use TLS (FTPS)** enabled for encrypted transfers or clear it for plain FTP. Quick Connect sets this option from the `ftps://` or `ftp://` address.

Double-click a saved connection to open it. Use folders and search in the sidebar to find it again. **⌥⌘I** opens Connection Details. Close a popped-out window to return the session to the workspace. **⇧⌘R** reconnects.

## Work in a session

### Keep your Mac awake

Press **⌥⌘K** or choose **Connection → Keep Computer Awake**. You can also click the moon beside the SSH tools or in the toolbar for other connections. The moon changes to a cup. Click it again to turn Keep Awake off.

A cup in a tab or sidebar row identifies a session keeping your Mac awake. If several sessions show a cup, each one can keep the Mac awake independently. Disconnecting or closing a session releases its request. Automatic RDP retries keep it active.

Use the arrow beside the moon or cup to keep the display on too. **Always turn on for this connection** saves the options for future connections. You can also set them in **General → Power** when editing a saved connection. Quick Connect settings last for one session. This prevents idle sleep on your Mac only. Choosing Sleep or closing the lid can still put the Mac to sleep.

### Files, tunnels and desktops

- **SSH files.** Open **Files** or **Split View**. Choose a local folder when macOS asks, open the destination folder, then drag files across or choose **Upload** or **Download**. You can browse elsewhere while the copy runs. Automatic prefers rsync and falls back to SFTP if rsync cannot start. Server browsing requires SFTP.
- **FTP and FTPS.** Both open directly in Files. FTPS requires a trusted certificate and uses implicit TLS on port 990 and explicit TLS on other ports. Plain FTP sends passwords and files unencrypted. Allow passive ports on the selected route. To move between the Mac and server, copy first, verify and delete separately.
- **SSH tunnels.** Open **Tunnels → Add Tunnel…** for a local forward, remote forward or local SOCKS5 proxy. Choose **This session only** for a temporary rule or **Start on connect** to start a saved rule next time.
- **RDP.** Use the connection’s display settings to choose scaling or resizing. Enable clipboard or shared folders only for servers you trust. Select individual folders and use read-only access when the server only needs to read them.
- **VNC.** Classic VNC password authentication leaves desktop traffic unencrypted. Use a trusted private network or VPN. For macOS Screen Sharing, **Remote desktop is a Mac** uses Mac account credentials and requires verifying the server identity. A virtual display can blank the physical screen.
- **Screenshots.** Press **⇧⌘S** to capture the visible terminal or desktop. Use the camera menu for the entire remote desktop or a one-off save location. Choose file format, folder and clipboard output in **Settings → Screenshots**.

## Connect through a VPN

In **File → VPN Connections…**, create a profile. Import a WireGuard configuration or an OpenVPN TUN configuration. If OpenVPN needs companion keys or certificates, select its ZIP bundle or folder, or choose the files during import. For NETGEAR Orbi, use the **For Smart Phone** export.

In the connection editor, choose the profile under **General → Network → Connect via** and enter the private server address. A failed tunnel stops the connection. **Connect Direct** deliberately bypasses it for one session. [WireGuard routing and DNS](wireguard.md)

## Store or restore connections

**Settings → Storage** selects the app library or a folder you manage. The app library uses Keychain when available and can fall back to unencrypted local credential files. Folder storage offers key-file or password encryption, or unencrypted files. Review the migration choice before applying a change. For a backup, quit Farcast, copy the entire connection folder and keep its matching key separately.

To import a Farcast backup, close session tabs, apply or revert pending storage changes, then choose **File → Import Connections…**. Select the connection folder and supply its key or password, or deselect credentials to import metadata alone. **Merge** keeps existing entries with matching IDs. **Clear existing and import** replaces current profiles and their associated credentials and has no Undo.

## Move an existing library to Farcast

Quit the previous app and start with an empty Farcast library and no session tabs. Choose **File → Import Connections… → Previous App Library…**. In the folder picker press **⇧⌘G** and select `~/Library/Containers/com.peterpo.UniversalRemote/Data/Library`. Enable **Copy saved local credentials** if needed. Enter previous Keychain credentials again and reselect shared folders when prompted. The source library stays in place.
