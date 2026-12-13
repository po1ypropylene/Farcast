# RDP keyboard input

## Input contract

`RDPDesktopView` owns AppKit input state on the main actor. Windowed, detached and
full-screen surfaces use the same implementation. Selection, presentation teardown,
manual disconnect and recovery call `releaseInput`; the view also
handles activation and responder changes locally. Releases are idempotent. A late
key-up after release does not emit another remote release. Repeated physical
key-down events remain repeated presses with one final key-up.

AppKit interprets printable input before deciding whether a US physical scan code
is appropriate. IME/other committed text is not guessed from the physical key:
UTF-16 code units, including surrogate pairs, each have a down/up pair. Physical
navigation, function keys, Control/Option shortcuts and Windows-key combinations
retain the existing scan-code path. Apple keypad digits and operators use committed
Unicode text without AppKit navigation bindings, including Shift and localized
decimal separators. Keypad Enter retains its extended Enter scan code.
Mac Option sends remote Alt, so local Option dead-key composition is unavailable. Command editing
shortcuts suppress forwarded Windows keys until Command is actually released.
App and session shortcuts release held input before handing control to AppKit.

Native callbacks enqueue events under the existing lock. Only the protocol worker
calls FreeRDP. Scan codes, Unicode and toggle synchronization share that ordered
queue with pointer/button events. Only consecutive pure pointer moves coalesce;
keys remain ordering barriers. Input waits through graphics reactivation/suspension;
clipboard ownership and control work still drain. Queue overload explicitly disconnects rather than
silently dropping a release. Disconnect stops draining and recovery creates a new
client; stale-generation UI callbacks cannot deliver into its replacement.

## Verification

Run `scripts/test-rdp-keyboard.sh` for AppKit event translation and `scripts/test-rdp.sh` and `scripts/test-rdp-nla.sh` for events decoded by the peer. Verify held modifiers across focus, pop-out and full-screen transitions on an authorized interactive Windows session. With the desktop focused, press **⌥⌘K**. Check that the local Keep Awake setting changes and that subsequent remote input has no stuck modifiers. Leave Sticky Keys prompts enabled. Non-US layouts, AltGr, IME and sustained typing need live validation.

## Protocol references

- [Microsoft: Keyboard and Mouse Input](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-rdpbcgr/f0ea088b-1398-43f0-af42-f4e027ab2009): input PDUs and toggle synchronization after focus changes.
- [Microsoft: Unicode Keyboard Event](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-rdpbcgr/551b9903-8fb9-4d00-b3ac-a187431efb86): UTF-16 input and release flag.
- Apple's macOS SDK `IOKit/hidsystem/IOLLEvent.h`: `NX_DEVICE*KEYMASK` constants used with AppKit event modifier snapshots.
- Pinned FreeRDP `libfreerdp/core/input.c`: scan-code/Unicode/synchronization API encoding; dependency revision is recorded in `scripts/prepare-dependencies.sh`.
