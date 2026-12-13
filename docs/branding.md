# Farcast identity

Use **Farcast** for the app and `com.peterpo.farcast` for its bundle ID. Preserve the signed helper name `FarcastWireGuard` for both VPN engines. Historical names belong only in migration input recognition, fixture provenance and the [migration workflow](user-guide.md#move-an-existing-library-to-farcast).

Edit the macOS Icon Composer document at `Farcast/AppIcon.icon`. Preserve the supplied `farcast-logo-v5.svg`, its metadata and the separate background, stand, monitor and broadcast layers. macOS supplies the mask. The sidebar uses the matching monochrome template.

- Regenerate layers and sidebar artwork with `scripts/update-icon-artwork.sh`. Review layer extraction if the SVG structure changes.
- Render appearance previews with `scripts/export-icon.sh`. Use `--readme` to refresh the README icon after artwork changes. Preserve README screenshots, captions, order and markup unless a change is explicitly requested. See the [UI guidelines](ui-guidelines.md) for session symbols and colors.
