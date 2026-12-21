"""Check the assetutil report from the Release target, without opening Xcode."""

import argparse
import json
from collections import Counter
from pathlib import Path


def check_catalog(path: Path) -> None:
    assets = json.loads(path.read_text(encoding="utf-8"))
    legacy = not any(item.get("Name") == "CalendarGridV2" for item in assets)
    base, prefix = ("CalendarBase", "Today") if legacy else ("CalendarGridV2", "CalendarDateV2D")
    names = {base} | {f"{prefix}{d:02}W{w}" for d in range(1, 32) for w in range(1, 8)}
    if not legacy and any(item.get("Name", "").startswith(("CalendarBase", "Today")) for item in assets):
        raise ValueError("Release includes obsolete icon keys")
    appearances = {None: "icon.png", "UIAppearanceDark": "dark.png",
                   "ISAppearanceTintable": "tinted.png"}
    expected = Counter((name, style) for name in names for style in appearances)
    icons = [item for item in assets if item["AssetType"] == "Icon Image" and item["Name"] in names]
    seen = Counter((item["Name"], item.get("Appearance")) for item in icons)
    if expected != seen:
        raise ValueError(f"Missing {expected - seen}, unexpected {seen - expected}")
    digests = set()
    for item in icons:
        style = item.get("Appearance")
        if item["PixelWidth"] != 1024 or item["PixelHeight"] != 1024:
            raise ValueError(f"Unexpected dimensions of {item['Name']} {style}")
        if item["RenditionName"] != appearances[style] or item["Opaque"] != (style != "UIAppearanceDark"):
            raise ValueError(f"Unexpected rendition or alpha for {item['Name']} {style}")
        if item["SHA1Digest"] in digests:
            raise ValueError(f"Duplicate artwork for {item['Name']} {style}")
        digests.add(item["SHA1Digest"])
    preview = {i.get("Appearance") for i in assets
               if i["Name"] == "CalendarPreview" and i["AssetType"] == "Image"}
    if preview != {None, "UIAppearanceDark"}:
        raise ValueError(f"Missing About screen variant: {preview}")
    print(f"Verified {len(names)} x 3 = {len(icons)} icon renditions and both About screen variants")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, help="Path to icon-catalog.json in the screenshots artifact")
    check_catalog(parser.parse_args().report)
