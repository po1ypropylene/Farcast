# Local credentials and real-server testing

Run `scripts/setup-local-testing.sh` to create or repair the ignored `.local-testing/servers.json` without overwriting values. The directory must be 700 and the file 600. Edit this plaintext file privately. Never print it, pass credentials in arguments or copy real data to fixtures. Keep IDs stable and unique.

Enable only authorized entries. The live probe supports SSH and RDP password authentication, including recognized masked SSH challenges. Supply an independently verified SHA256 fingerprint for SSH or an RDP certificate outside normal CA trust. Additional MFA and private-key selection require the app.

## Probe

`scripts/test-live-servers.sh` authenticates, opens an SSH shell or SFTP subsystem, or waits for nonblack RDP pixels, then disconnects. It sends no shell commands or desktop input. It can create an audit record or resume an RDP session. A black desktop can time out. Output identifies entries by ordinal and suppresses library diagnostics.

| Option | Purpose |
| --- | --- |
| `FARCAST_TEST_SERVER=1` | Select the first document entry. |
| `FARCAST_TEST_SFTP=1` | Check directory metadata for the selected SSH entry. |
| `FARCAST_TEST_SSH_PIN` | Supply an independently verified public pin for the selected SSH entry. |
| `FARCAST_TEST_CONFIGURED=1` | Include populated disabled entries only with explicit authorization. |
| `FARCAST_TEST_RDP=1` | Probe RDP at the standard 1024 × 768 baseline. |
| `FARCAST_TEST_RDP_FULLSCREEN=1` | Require received pixels at the primary display dimensions. Add `FARCAST_TEST_RDP_RETINA=1` for Retina. |

A skipped entry supplies no live evidence. The probe does not type commands or drive the desktop. Keep it separate from interactive UI tests. Use `scripts/test-live-fixtures.sh` to exercise the probe against disposable servers.

## Import into the app

Choose **File → Import Test Servers…** and review the enabled entries. Existing IDs are skipped. Saving passwords is optional and defaults off. Importing neither connects nor grants trust. VNC entries can be imported and connected manually. The live script covers SSH and RDP only.
