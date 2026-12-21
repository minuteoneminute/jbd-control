"""Check checked-in iOS configuration on Windows, Linux or macOS. No Xcode required."""
import json
import plistlib
from pathlib import Path
import re
import struct
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
IOS = ROOT / "app/ios"


def main():
    info = plistlib.loads((IOS / "Runner/Info.plist").read_bytes())
    assert info["CFBundleDisplayName"] == "Ronic Battery Manager"
    assert info["CFBundleShortVersionString"] == "$(FLUTTER_BUILD_NAME)"
    assert info["CFBundleVersion"] == "$(FLUTTER_BUILD_NUMBER)"
    for key in ["NSBluetoothAlwaysUsageDescription", "NSCameraUsageDescription"]:
        assert info.get(key, "").strip(), f"Missing permission purpose: {key}"
    assert not info.get("UIBackgroundModes"), "Background BLE has not been implemented"
    assert not info.get("NSAppTransportSecurity", {}).get("NSAllowsArbitraryLoads")

    for path in IOS.rglob("*.plist"):
        plistlib.loads(path.read_bytes())
    for pattern in ["*.storyboard", "contents.xcworkspacedata", "*.xcscheme"]:
        for path in IOS.rglob(pattern):
            ET.parse(path)
    privacy = plistlib.loads((IOS / "Runner/PrivacyInfo.xcprivacy").read_bytes())
    assert privacy["NSPrivacyTracking"] is False
    project = (IOS / "Runner.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    ids = re.findall(r"PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);", project)
    assert len(ids) == 6 and all(
        value in {"com.ronicenergy.batterymanager", "com.ronicenergy.batterymanager.RunnerTests"}
        for value in ids
    ), ids
    assert re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);", project) == ["13.0"] * 3
    assert "PrivacyInfo.xcprivacy in Resources" in project
    assert "platform :ios, '13.0'" in (IOS / "Podfile").read_text(encoding="utf-8")
    framework = plistlib.loads((IOS / "Flutter/AppFrameworkInfo.plist").read_bytes())
    assert framework["MinimumOSVersion"] == "13.0"

    icons = IOS / "Runner/Assets.xcassets/AppIcon.appiconset"
    manifest = json.loads((icons / "Contents.json").read_text(encoding="utf-8"))
    for item in manifest["images"]:
        data = (icons / item["filename"]).read_bytes()
        assert data[:8] == b"\x89PNG\r\n\x1a\n"
        width, height, depth, color = struct.unpack(">IIBB", data[16:26])
        scale = float(item["scale"].removesuffix("x"))
        expected = tuple(round(float(v) * scale) for v in item["size"].split("x"))
        assert (width, height) == expected, item["filename"]
        assert depth == 8 and color == 2, f"Icon must be opaque RGB: {item['filename']}"
    print("Static iOS project checks passed. Native compilation and hardware tests are separate.")


if __name__ == "__main__":
    main()
