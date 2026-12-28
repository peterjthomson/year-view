# Application icons

Year View's calendar-grid identity is intentionally simple. Preserve it across
Apple platforms instead of introducing a new logo or baking rounded corners
into the modern foreground.

## Active assets

- iOS/iPadOS: the existing 1024 × 1024 default artwork, plus explicit Dark
  (transparent foreground) and Tinted (grayscale) appearance slots. Earlier
  OS versions continue to use the default artwork.
- macOS: existing ten size/scale assets remain in the active catalog, retaining
  the macOS 14/15 icon and compiled `AppIcon.icns` for compatibility.

Update appearance assets reproducibly with:

```bash
python3 scripts/generate_icon_variants.py
python3 scripts/check_project.py
```

The script adds no tool dependencies and doesn't overwrite the default or
legacy macOS artwork. CI checks actual PNG dimensions and verifies the built
macOS app still contains its icon.

## Modern macOS icon (Icon Composer)

Apple's modern icon workflow uses one 1024 × 1024 layered source, with the
system applying its mask and material. The unmasked foreground at
`Resources/IconLayers/CalendarGrid.svg` is ready for import. In **Xcode → Open
Developer Tool → Icon Composer**, import that SVG as a foreground layer,
configure the background to match the original charcoal gradient, and preview
Default, Dark and Mono/Liquid Glass renderings. Save the resulting icon and
select it in the target's App Icons and Launch Screen settings only after
checking both modern rendering and the generated fallback on supported older
systems. The layered source is not yet selected in the app; this change does
not claim a visually validated Liquid Glass icon.

References: [Apple Icon Composer](https://developer.apple.com/icon-composer/),
[create and integrate layered icons](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer),
[asset-catalog variants](https://developer.apple.com/documentation/xcode/configuring-your-app-icon).

Before release, inspect default/dark/tinted on an isolated iOS/iPadOS
simulator and the Dock/Finder icon on macOS, including a pre-Tahoe OS.
Do not change app signing, bundle identifier or minimum deployment target for
an icon-only update.
