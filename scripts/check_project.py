"""Validate privacy metadata and checked-in app icon sizes; no signing or data access."""
import argparse
import json
import plistlib
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "YearView/Assets.xcassets/AppIcon.appiconset"
FULL_ACCESS_KEY = "NSCalendarsFullAccessUsageDescription"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check_plist(path, built=False):
    with path.open("rb") as stream:
        info = plistlib.load(stream)
    require(bool(info.get(FULL_ACCESS_KEY)), f"{path}: missing full-access Calendar purpose string")
    if built:
        require(info.get("CFBundleIdentifier") == "com.yearview.app",
                f"{path}: unexpected bundle identity")


def check_manifest(path):
    with path.open("rb") as stream:
        manifest = plistlib.load(stream)
    accessed = manifest.get("NSPrivacyAccessedAPITypes", [])
    require(any(entry.get("NSPrivacyAccessedAPIType") == "NSPrivacyAccessedAPICategoryUserDefaults"
                and "CA92.1" in entry.get("NSPrivacyAccessedAPITypeReasons", []) for entry in accessed),
            f"{path}: missing app-local UserDefaults reason")
    require(manifest.get("NSPrivacyTracking") is False, f"{path}: unexpected tracking")


def check_icons():
    images = json.loads((CATALOG / "Contents.json").read_text())["images"]
    mac = set()
    ios = set()
    for entry in images:
        path = CATALOG / entry["filename"]
        with path.open("rb") as stream:
            header = stream.read(26)
        require(header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR",
                f"{path}: expected PNG")
        width, height = struct.unpack(">II", header[16:24])
        nominal_width, nominal_height = map(float, entry["size"].split("x"))
        scale = int(entry.get("scale", "1x").rstrip("x"))
        require((width, height) == (nominal_width * scale, nominal_height * scale),
                f"{path}: actual {width}x{height}, expected {nominal_width * scale}x{nominal_height * scale}")
        if entry["idiom"] == "mac":
            mac.add((int(nominal_width), scale))
        else:
            appearance = next((a["value"] for a in entry.get("appearances", [])
                               if a["appearance"] == "luminosity"), "default")
            ios.add(appearance)
            if appearance == "dark":
                require(header[25] == 6, f"{path}: dark icon needs RGBA foreground")
    require(mac == {(size, scale) for size in (16, 32, 128, 256, 512) for scale in (1, 2)},
            "missing macOS icon size or scale")
    require(ios == {"default", "dark", "tinted"}, "missing iOS appearance variant")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, help="optional built macOS or iOS app bundle")
    args = parser.parse_args()
    check_plist(ROOT / "YearView/Info.plist")
    check_icons()
    check_manifest(ROOT / "YearView/PrivacyInfo.xcprivacy")
    if args.app:
        mac_plist = args.app / "Contents/Info.plist"
        check_plist(mac_plist if mac_plist.is_file() else args.app / "Info.plist", built=True)
        manifest_root = args.app / "Contents/Resources" if mac_plist.is_file() else args.app
        check_manifest(manifest_root / "PrivacyInfo.xcprivacy")
        if mac_plist.is_file():
            require((args.app / "Contents/Resources/AppIcon.icns").is_file(),
                    "built macOS app is missing legacy AppIcon.icns")
    print("PASS: Calendar permission metadata, privacy manifest and app icon assets")


if __name__ == "__main__":
    main()
