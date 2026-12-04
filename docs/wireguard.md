# Connections through embedded WireGuard

## Set up

1. Open **File → VPN Connections…**, or **Add → WireGuard Connections…**.
   The connection editor also has **Manage WireGuard Connections…**.
2. Choose **New**. Import your WireGuard `.conf` file, or enter a name, interface
   address/prefix, private key, peer public key and endpoint. Routing is automatic;
   optional Allowed IPs, DNS and preshared key settings are under **Advanced**. Save.
3. Add or edit an **SSH, RDP, VNC, FTP or FTPS** connection. Enter the server's private IP address or
   its internal DNS name as **Address**, with its normal protocol port.
4. Choose the saved profile under **General → Network → Connect via**, then **Save & Connect**.
   The app establishes the encrypted path automatically before the selected protocol negotiates.
   Verify any SSH host-key or RDP/VNC certificate prompt against your administrator's fingerprint,
   as with a direct connection.

You can keep several named WireGuard profiles. **Direct** is
an explicit selection; a missing/deleted profile or tunnel failure never selects
it automatically. Deleting a WireGuard profile leaves references in connection profiles
unresolved so they refuse to connect. Edit those connection profiles to choose a valid
profile or deliberately select Direct. Active sessions retain their configuration
until disconnected. Reconnect loads the current connection and WireGuard settings.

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
- The server must allow outbound UDP to the WireGuard endpoint and route/permit
  the configured peer address to the private server. The app does not change
  the server's routing/firewall. RDP UDP multitransport is disabled on this path;
  the existing desktop, input, clipboard and audio channels continue over TCP.
- Allow passive FTP data ports on the same server address as the control connection.
- All tabs using the same saved profile share one encrypted device with independent
  destination connections. Disconnecting one tab leaves the others connected.
  Disconnect all sessions using a profile before applying edited keys/settings.
  Do not create separate profiles with the same private key for simultaneous use,
  or use that same WireGuard identity concurrently in an external VPN client:
  competing endpoints can disrupt connectivity at the server.
