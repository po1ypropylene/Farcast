# Connections through embedded WireGuard

## Set up

1. Open **File → VPN Connections…** or choose **Manage VPN Connections…** from the connection editor’s **Connect via** menu.
2. Choose **New**, select **WireGuard**, then import your WireGuard `.conf` file, or enter a name, interface
   address/prefix, private key, peer public key and endpoint. Routing is automatic.
   Optional Allowed IPs, DNS and preshared key settings are under **Advanced**. Save.
3. Add or edit an **SSH, RDP, VNC, FTP or FTPS** connection. Enter the server's private IP address or
   its internal DNS name as **Address**, with its normal protocol port.
4. Choose the saved profile under **General → Network → Connect via**, then **Save & Connect**.
   The app establishes the encrypted path automatically before the selected protocol negotiates.
   Verify any SSH host-key or RDP/VNC certificate prompt against your administrator's fingerprint,
   as with a direct connection.

If a profile is missing or the tunnel fails, Farcast stops the connection. Choose another profile or **Direct** in the editor. **Connect Direct** bypasses the VPN for one session. Existing sessions keep their configuration until disconnected. Reconnect loads the current connection and WireGuard settings.

## Before changing keys

Disconnect all sessions using the profile before editing it. Tabs using one profile share a WireGuard device. Closing one tab leaves the others connected. Using the same private key in another profile or VPN client at the same time can disrupt both connections.

## Configuration details

- New profiles use automatic routing. **Advanced → Allowed IPs** can be left blank:
  selected session destinations and configured DNS servers use the VPN. This
  applies only inside Farcast; other applications and macOS routes are unaffected.
  Enter custom CIDR ranges to restrict destinations and use split DNS. Imported
  and previously saved ranges are preserved; imports still require valid AllowedIPs.
- One Interface and one Peer per WireGuard profile. Comma-separated IPv4/IPv6
  addresses and AllowedIPs use CIDR prefixes, for example `10.0.0.2/32` and
  `10.0.0.0/24`. An IPv6 peer endpoint uses `[address]:port`.
- DNS is optional and contains IP addresses, not search domains. Internal server
  names resolve through the explicitly configured servers. DNS servers covered
  by AllowedIPs use WireGuard; other configured DNS servers use the Mac's normal
  network, matching split routes. This can send hostname queries to a configured
  public resolver. It never changes system DNS settings. Literal server IP addresses
  skip DNS entirely. With custom ranges, the destination IP must be covered by AllowedIPs, with
  no direct fallback. The public WireGuard peer hostname resolves using the
  Mac's normal resolver before starting the tunnel.
- MTU is 1280–1500 (default 1420). Keepalive is 0–65535 seconds (default 25);
  zero disables persistent keepalives. ListenPort in an import is accepted but
  ignored: the app chooses its own ephemeral UDP port. Scripts, extra settings,
  duplicate fields, and multiple peers are rejected with a redacted error.
- Your Mac needs outbound UDP access to the WireGuard endpoint. The VPN gateway must allow traffic from the configured tunnel address to the private server. The app does not change
  the server's routing/firewall. RDP UDP multitransport is disabled on this path;
  the existing desktop, input, clipboard and audio channels continue over TCP.
- Allow passive FTP data ports on the same server address as the control connection.
