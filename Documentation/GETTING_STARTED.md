# Getting Started with Year View

This guide helps developers set up and run Year View locally.

## Requirements

- **Xcode 26 or newer** recommended; install on a supported development Mac.
- **Supported app deployment targets:** macOS 14+, iOS/iPadOS 17+.
- **Apple Developer account** for signed device builds, archives and distribution; not required for unsigned CI builds or hosted unit tests.
- **Python 3** for asset and Info.plist validation.

## Quick Start

### 1. Clone the Repository

```bash
git clone https://github.com/peterjthomson/year-view.git
cd year-view
```

### 2. Open in Xcode

```bash
open YearView.xcodeproj
```

### 3. Select a Scheme

Choose from the available schemes:
- **YearView** — iOS/iPadOS/macOS multiplatform app

### 4. Configure Signing

1. Select the project in the navigator
2. Select your target
3. Under "Signing & Capabilities", select your team
4. Xcode will automatically manage provisioning profiles

### 5. Build and Run

Press `Cmd+R` or click the Run button.

## Project Structure

```
year-view/
├── YearView.xcodeproj/     # Xcode project
├── YearView/               # Main app source
├── YearViewTests/          # Unit tests
├── Documentation/          # Architecture & API docs
├── README.md
└── LICENSE
```

## Running Tests

### In Xcode

1. Select the YearView scheme
2. Press `Cmd+U` or go to Product → Test

### From Command Line

```bash
xcodebuild test \
  -project YearView.xcodeproj \
  -scheme YearView \
  -destination 'platform=macOS' \
  -derivedDataPath .derivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=''

python3 scripts/check_project.py
python3 scripts/check_project.py --app .derivedData/Build/Products/Debug/YearView.app

# iOS simulator compile smoke (does not launch the simulator)
xcodebuild build -project YearView.xcodeproj -scheme YearView \
  -destination 'generic/platform=iOS Simulator' -sdk iphonesimulator \
  -derivedDataPath .derivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=''
```

## Calendar Access

Year View requires calendar access to function. On first launch:

1. The app will request calendar permission
2. Grant "Full Access" when prompted
3. If denied, direct users to Settings → Privacy → Calendars

## Event Display

Open **Settings → Event Display → Event Text Size** to adjust event titles in
the **Months** and **Year** views from 1–24 points. The default is 10 pt. At 1 pt,
events appear as thin colored lines without titles. Sizes use native display
points, which may span more than one physical pixel on Retina displays.

Overlapping events occupy separate rows. When the available space cannot fit
all events, a **+N** indicator shows how many are hidden on that day. Very
compact cells use a small dot instead. Select the day to see its full event list.
The Months view also shows overflow when event titles are turned off.

The text size is saved between launches and restored to 10 pt by **Reset to
Defaults**. The all-day and time-based event toggles still control which events
are included.

### Testing with Sample Data

For development without real calendar data, you can:

1. Use an isolated iOS Simulator or separate OS test account with synthetic events, never personal calendars.
2. Use the preview data in `CalendarEvent.preview` and `CalendarSource.previewList` and the hosted unit tests for calendar ranges, event layout, search and navigation.
3. Do not grant Calendar access to an unsigned build on the development account. For an end-to-end fresh-install permission test, use an isolated test device/account.

## Google Calendar Prototype

The repository contains an experimental direct Google Calendar service, but it
is not wired into the shipping UI or supported as a release feature. Calendars
from Google accounts configured in Apple Calendar are supported through
EventKit.

## Troubleshooting

### "Calendar access denied"

1. Go to Settings → Privacy & Security → Calendars
2. Find Year View and enable access
3. Restart the app

### Build errors with @Observable

Ensure you're using:
- Xcode 26 or newer recommended; @Observable requires at least Swift 5.9
- iOS 17.0 / macOS 14.0 deployment target
- Swift 5.9 or later

## Next Steps

- Read [ARCHITECTURE.md](ARCHITECTURE.md) for design patterns
- Read [API.md](API.md) for type reference
- Check [MARKETING.md](MARKETING.md) for App Store assets

## Support

For issues and feature requests, please open a GitHub issue.
