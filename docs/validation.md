# Validation and known limits

The [test guide](testing.md) maps changes to reproducible checks. Synthetic peers verify protocol behavior against controlled inputs. Record production compatibility only for the server, policy and operation actually exercised.

| Area | Established coverage and outstanding checks |
| --- | --- |
| SSH and file transfer | Loopback fixtures cover authentication, SFTP-only accounts, rsync over the authenticated session, forwarding, navigation during transfer and cancellation. Verify production server policies, unusual filesystems, concurrent writers and long transfers separately. Atomic upload replacement requires OpenSSH POSIX rename. A tree scan cannot freeze a changing source. |
| FTP and FTPS | Direct and WireGuard fixtures cover recursive transfers, conflicts, cancellation, MLSD, Unix LIST and certificate rejection. OpenVPN checks route refusal on control and passive ports. Verify full OpenVPN transfers and production rename behavior separately. Interrupted uploads can leave temporary files. |
| RDP display and recovery | Fixtures exercise display negotiation, retries, graphics fallback and pixel delivery. Actual Windows codec selection, DPI, mixed physical monitors and sleep/wake need live checks. Reconnect after monitor hotplug or rotation. A healthy transport can carry a frozen remote application. The reported long-session hang has not been reproduced. |
| RDP input and files | Physical shortcuts assume a US layout. Check non-US keyboards, IME, audible sound, Finder paste and Universal Clipboard on devices. ASCII drive names and nested browsing have live Windows coverage. Unicode labels and real writes still need verification. |
| VNC | Owned peers cover RFB, Mac authentication, adaptive video and fallback. One authorized Mac confirmed RSA-SRP login, visible TCP and Adaptive SRTP desktops, Retina resize and aligned pointer and keyboard input. Other host versions, keyboard layouts, color, sustained 4K playback and Wi-Fi loss recovery still need live checks. Classic VNC provides no server identity or desktop encryption. |
| VPN | Private routes, DNS and shared lease teardown have synthetic coverage. Verify real peers, IPv6-only DNS, roaming, sleep/wake and end-to-end SSH/RDP/VNC over OpenVPN. OpenVPN supports TUN. TAP, interactive MFA and scripts are unsupported. |
| Keep Awake | Core checks inspect macOS assertions per session. Session checks cover SSH tab closure and RDP retries. Verify idle sleep over time, display dimming and the battery hint on hardware. |
| macOS integration | Verify Finder folder grants, drag destinations, Keychain prompts, VoiceOver, physical display transitions and screenshot color on the signed app. A synchronous Keychain authorization can block the UI. |
| Updates | Packaging verifies the feed and archive signatures. A sandboxed loopback test with a signed ZIP exercised installation and deferred restart during simulated sessions and transfers. Verify the GitHub latest-release redirect, DMG upgrade and Keychain continuity on a distribution Mac. The first update-capable release requires manual installation. |
| Distribution | Local signing checks cover the pinned development identity. Developer ID signing, notarization, clean-Mac installation and distribution review remain pending. |

Use the [redacted live probe](local-testing.md) for SSH/RDP authentication checks. A skipped entry supplies no live evidence.
