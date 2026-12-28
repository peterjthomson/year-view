# Release Checklist

This doc is focused on shipping **Year View** (iOS + macOS) from this repo, with a bias toward **P0 launch blockers** and "things App Review will ask about".

## P0: Before you touch App Store Connect

- **Build every target locally**
  - iOS/iPadOS app (`YearView`)
  - macOS app (`YearView`)
- **Verify calendar permission UX**
  - Fresh install (notDetermined → prompt)
  - Denied path (what does user see?)
  - "Limited / writeOnly" edge cases on iOS 17+ (you currently request full access)
- **Decide what "Google Calendar (Direct API)" means for v1**
  - Direct Google API is experimental, not a shipping feature; use EventKit for calendars configured in Apple Calendar.

## P0: App Store Connect requirements

- **Privacy Policy URL**
  - Even if you don't collect data, you'll want a real privacy policy URL ready (and the in-app "Privacy Policy" menu item should point to it).
- **App Privacy "nutrition label"**
  - If you truly collect nothing, select "Data Not Collected".
  - Calendar access still requires clear explanation; it's local, but it is still user data.
- **Required usage strings**
  - iOS/iPadOS 17+ and macOS 14+: `NSCalendarsFullAccessUsageDescription` in the built Info.plist; legacy key retained for compatibility.
- **Screenshots**
  - See current [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) for the required device sizes.

See [APP-STORE.md](APP-STORE.md) for detailed App Store Connect settings.

## P0: Distribution mechanics

### iOS / iPadOS

- **Archive**: Product → Archive (iOS device destination)
- **Upload**: Distribute App → App Store Connect → Upload
- **TestFlight**: create an internal testing group first, then external

### macOS

Decide whether you are shipping:
- **Mac App Store** (MAS) build, or
- **Developer ID notarized** build, or both.

You already have sandbox entitlements in `YearView/YearView.entitlements` including calendar and network client.

## P1: Release hardening

- **Crash-free "Help / Feedback / Privacy Policy" links**
- **Accessibility pass** (VoiceOver labels, Dynamic Type, contrast)
- **Performance sanity** (year view with thousands of events)
- **CI builds** (build all targets on supported macOS 26 runners)
- **Icon appearance** (validate default, dark and tinted on supported iOS/iPadOS; review modern macOS appearance and legacy fallback). See [APP-ICONS.md](APP-ICONS.md).

For the version actually being released, use [release notes](RELEASE-NOTES.md) and the repository’s release protocol. CI success does not validate a signed, notarized download or an App Store submission.
