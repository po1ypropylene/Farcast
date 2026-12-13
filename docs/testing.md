# Testing

Run from the repository root on Apple silicon with macOS 27 or later. See [AGENTS.md](../AGENTS.md) for delivery checks. Prepare native dependencies and the Release app before compilation-based suites. Run these suites sequentially. For SSH fixture dependencies and the RDP sample peer:

```sh
python3 -m venv .dependencies/test-venv
.dependencies/test-venv/bin/python -m pip install 'paramiko==4.0.0'
scripts/prepare-rdp-fixture.sh
```

## Select a regression suite

Stay in the repository root. Prefix each script name below with `scripts/`, for example `scripts/test-ssh.sh`. Start with the affected code path. A fixture peer checks the wire protocol, a session test checks the production controller, and a migration test must open a store written with the older schema.

| Change | Checks |
| --- | --- |
| Model, import or credentials | `swift test --scratch-path .build/core-tests`. For schema changes also run the corresponding display, sidebar, library, VNC or WireGuard migration script. |
| SSH and files | `test-ssh.sh`, `test-sftp.sh`, `test-rsync.sh`. For forwarding run `test-ssh-forwarding.sh` and `test-ssh-forwarding-session.sh`. |
| FTP and FTPS | `test-ftp.sh` covers direct FTP, WireGuard, passive transfers, both TLS modes and certificate rejection. |
| RDP transport and devices | `test-rdp.sh` exercises TLS. `test-rdp-nla.sh` runs the harness with NLA. Drives, clipboard files, audio, keyboard, resize, display session and health each have a targeted `test-rdp-*.sh` runner. |
| RDP graphics | Use the GFX channel, GFX fallback, H.264 and dirty-region runners for negotiation or rendering changes. Frame memory, presentation load and input latency have separate measurement scripts. |
| VNC | `test-vnc.sh` covers RFB. `test-vnc-apple.sh` covers Mac authentication and controls. `test-vnc-video.sh` exercises encrypted video and requires an active local IPv4 interface. |
| VPN | `test-wireguard.sh`, `test-wireguard-rdp.sh`, `test-wireguard-sessions.sh` and `test-wireguard-lifecycle.sh` cover engine, encrypted transport, mixed sessions and teardown. `test-openvpn.sh` uses a disposable OpenVPN peer. |
| Workspace and UI | `test-workspace.sh` includes RDP reconnect and window-return checks. Run those separately for a targeted change. Use `test-connection-ui.sh` and `test-vpn-ui.sh` for editors, Settings and storage flows. |
| Maintenance and signing | `python3 -m unittest discover -s Tests/Maintenance -v`, `python3 scripts/check-repository-hygiene.py`. Use `test-signing-continuity.sh` when changing credential access or signing. |
| Protected-file probe | `test-live-fixtures.sh` uses synthetic peers. Use the [real-server procedure](local-testing.md) for authorized live checks. |

## Keep Awake

1. Run `swift test --scratch-path .build/core-tests --filter PowerAssertionTests`. The tests query `pmset` for synthetic session IDs and check system and display requests independently.
2. Run `scripts/test-display-migration.sh`, `scripts/test-workspace.sh` and `scripts/test-connection-ui.sh` for older profiles, SSH teardown, RDP recovery and button behavior.
3. In the Release app, open two disposable connections with synthetic names. Toggle **⌥⌘K** in each. Check the menu checkmark, cup icons and status text. Confirm each has its own `PreventUserIdleSystemSleep` entry in `pmset -g assertions`. Inspect locally because reasons include connection names.
4. Enable **Also keep display on** for one session. Check for one additional `PreventUserIdleDisplaySleep` entry. Move that session to its own window and back, then close it. Only the other session’s request should remain. Disconnect it and verify both requests are gone.

## Measurements and manual checks

Use `test-sftp-throughput.sh` for byte-verified upload windows and `test-sftp-terminal-latency.sh` for interactive echo during transfers. For comparisons run `scripts/benchmark-sftp.sh` with the same RTT, file count and file size on both revisions. An adapter source path selects a compatible baseline.

Fixture scripts use disposable owner-only directories and clean up child processes, keys and logs. Keep private server data out of fixtures. See [validation](validation.md) for checks that need a real device, server or interactive session.
