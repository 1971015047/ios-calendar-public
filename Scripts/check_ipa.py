"""Check bundle metadata and required resources of an unsigned IPA."""
import plistlib
import sys
import zipfile


def check_ipa(path, version):
    prefix = "Payload/MIUICalendar.app/"
    with zipfile.ZipFile(path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            raise ValueError(f"Failed CRC check for {corrupt}")
        info = plistlib.loads(archive.read(prefix + "Info.plist"))
        if tuple(map(int, version.split("."))) >= (1, 4, 0):
            assert info["NSAlarmKitUsageDescription"].strip()
            binary = archive.read(prefix + "MIUICalendar")
            assert b"AlarmKit.framework/AlarmKit" in binary
            assert b"CALENDAR_FRAME_PROBE" not in binary
            assert b"CALENDAR_REMINDER_PROBE" not in binary
        for key, value in {
            "CFBundleIdentifier": "com.coldcoffee.miuicalendar",
            "CFBundleExecutable": "MIUICalendar",
            "CFBundleShortVersionString": version,
        }.items():
            if info.get(key) != value:
                raise ValueError(f"Unexpected {key}: {info.get(key)}")
        assert not any(n.lower().endswith((".otf", ".ttf")) for n in archive.namelist())
        for name in ["MIUICalendar", "Assets.car", "holidays.json", "PrivacyInfo.xcprivacy"]:
            if not archive.getinfo(prefix + name).file_size:
                raise ValueError(f"Empty file: {name}")
        if any(n.startswith(prefix + "_CodeSignature/") or n == prefix + "embedded.mobileprovision"
               for n in archive.namelist()):
            raise ValueError("Expected an unsigned bundle without provisioning data")
        if version != "1.0.0":
            widget = prefix + "PlugIns/CalendarWidgets.appex/"
            ext = plistlib.loads(archive.read(widget + "Info.plist"))
            assert ext["CFBundleIdentifier"] == info["CFBundleIdentifier"] + ".widgets"
            assert ext["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension"
            for key in ["CFBundleShortVersionString", "CFBundleVersion", "CalendarAppGroup"]:
                assert info[key] == ext[key]
            for file in ["CalendarWidgets", "Assets.car", "holidays.json", "PrivacyInfo.xcprivacy"]:
                assert archive.getinfo(widget + file).file_size > 0
            assert archive.read(widget + "CalendarWidgets")[:8] == bytes.fromhex("cffaedfe0c000001")
            assert not any("_CodeSignature/" in n or n.endswith("embedded.mobileprovision") for n in archive.namelist())
            icons = info["CFBundleIcons"]["CFBundleAlternateIcons"]
            legacy = version in {"1.1.0", "1.2.0"}
            base = "CalendarBase" if legacy else "CalendarGridV2"
            date_prefix = "Today" if legacy else "CalendarDateV2D"
            assert info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconName"] == base
            catalog = archive.read(prefix + "Assets.car")
            assert len(icons) == 217
            if not legacy:
                for bundle in (info, ext):
                    assert bundle["DTSDKName"].startswith("iphoneos")
                    assert int(bundle["DTSDKName"][8:].split(".")[0]) >= 26
                    assert bundle.get("MinimumOSVersion") == "17.0"
                assert not info.get("UIDesignRequiresCompatibility")
                assert not any(name.startswith("Today") for name in icons)
                assert b"Today20W1" not in catalog
                assert b"CalendarBase" not in catalog
                assert b"CalendarGridV2" in catalog
                assert archive.read(prefix + "MIUICalendar")[:8] == bytes.fromhex("cffaedfe0c000001")
                print("Verified iOS 26+ SDK, iOS 17 deployment, native design and new icon names")
            for d in range(1, 32):
                for w in range(1, 8):
                    key = f"{date_prefix}{d:02}W{w}"
                    assert icons[key]["CFBundleIconName"] == key and key.encode() in catalog
            print("Verified arm64 CalendarWidgets.appex and all 217 date icons")


if __name__ == "__main__":
    check_ipa(sys.argv[1], sys.argv[2])
