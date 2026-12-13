# UI interaction guidelines

- Use compact native Mac controls and body fonts. Reuse 24-point IconActionButton outside the toolbar. Native toolbar buttons use ToolbarItem and an unframed Label. Preserve tooltips, accessible names and visible keyboard focus.
- Session tabs are 28 points high with a separate 22-point close target. Announce session name, protocol, state and selection. Use an underline for secondary tools. Sidebar selection is independent of the active session.
- Use the shared SSH, RDP and VNC symbols and adaptive teal, indigo and orange colors. Target 3:1 icon contrast in both appearances, selected states and Increase Contrast. Pair status colors with accessible state text. Use SessionState.color consistently across windows.
- Keep Awake uses the same moon and cup control beside the SSH tools and in other sessions’ toolbars. Pair the cup with “Keeping awake” in the status bar. Keep the menu checkmark and accessible value tied to the focused session.
- Keep editor tabs, header and actions fixed around a single scrolling body. Use a shared 128-point label column and 12-point gap. Show errors once inline after field interaction or Save and identify invalid tabs accessibly.
- Match hit regions to visible labels, including full-row disclosure headers. Keep folder drop targets separate from nested rows and preserve the blank sidebar drop area for moving profiles to the root.
- Keep terminal and file surfaces full width. Match local and remote panel heights. Show terminal zoom and Find where a terminal is available. Separate transfer cancellation from destructive confirmations. Confirm session interruption when files or tunnels are active.
