#!/usr/bin/env python3
"""Check the draft storefront, Xcode settings, privacy, and local StoreKit config.

Run with no arguments for an offline check. CI supplies xcodebuild's JSON settings
to check the built simulator app as well. This does not contact App Store Connect.
"""
import argparse
import json
import plistlib
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE_ID = "com.jaekwang.plantlightmeter"
PRODUCT_ID = BUNDLE_ID + ".pro"
US_TEST_PRICE = "6.99"
CAMERA = "The camera estimates light levels for your plants. Photos and video are not saved or uploaded."
LIMITS = {
    "name": 30, "subtitle": 30, "keywords": 100,
    "promotional_text": 170, "description": 4000, "whats_new": 4000,
}
COMPETITOR = re.compile(
    r"\b(?:leaf[\s\-_.]*lux|photone|lux[\s\-_.]*deck|lumen[\s\-_.]*leaf|"
    r"plant\s+light\s+check|par\s+ppfd\s+grow\s+light\s+meter)\b",
    re.IGNORECASE,
)
ID = r"[0-9A-F]{24}"


def read(path):
    return path.read_text(encoding="utf-8").rstrip("\n")


def plist(path):
    return plistlib.loads(path.read_bytes())


def check_storefront(root, check):
    locales = sorted(path for path in (root / "appstore").iterdir()
                     if path.is_dir() and re.fullmatch(r"[a-z]{2,3}(?:-[A-Za-z0-9]+)*", path.name))
    check(any(p.name == "en-US" for p in locales), "appstore/en-US is missing")
    for folder in locales:
        values = {}
        for field, limit in LIMITS.items():
            path = folder / f"{field}.txt"
            if not path.is_file():
                check(False, f"{path.relative_to(root)} is missing")
                continue
            value = read(path)
            values[field] = value
            path_label = str(path.relative_to(root))
            check(bool(value.strip()) and value == value.strip(), f"{path_label}: empty or padded")
            check(not COMPETITOR.search(unicodedata.normalize("NFKC", value)),
                  f"{path_label}: competitor name in customer-facing text")
            texts = value.splitlines() if field == "name" else [value]
            if field == "name":
                check(len(texts) == 1, f"{path_label}: expected one confirmed release name")
                check(all(t and t == t.strip() for t in texts), f"{path_label}: blank or padded title")
            if field in {"subtitle", "keywords", "promotional_text"}:
                check("\n" not in value, f"{path_label}: expected a single line")
            for line in texts:
                size = len(line.encode("utf-8")) if field == "keywords" else len(line)
                unit = "UTF-8 bytes" if field == "keywords" else "characters"
                check(size <= limit, f"{path_label}: {size} {unit}, limit {limit}")
        if "keywords" in values:
            terms = values["keywords"].casefold().split(",")
            check(all(term == term.strip() and len(term) > 2 for term in terms),
                  f"{folder.name}/keywords: use terms longer than two characters and no spaces around commas")
            check(len(terms) == len(set(terms)), f"{folder.name}/keywords: duplicate terms")
            title_words = set(re.findall(r"\w+", (values.get("name", "") + " " +
                                                   values.get("subtitle", "")).casefold()))
            check(not title_words.intersection(terms), f"{folder.name}/keywords: repeats name/subtitle words")
    plan = read(root / "appstore/screenshot-plan.md")
    check("1320 × 2868" in plan and "6.9-inch" in plan, "screenshot plan: missing target format")
    captions = re.findall(r"^\|\s*[123]\s*\|[^|]+\|\s*([^|]+?)\s*\|\s*$", plan, re.M)
    check(len(captions) == 3, "screenshot plan: expected three customer-facing captions")
    check(all(not COMPETITOR.search(unicodedata.normalize("NFKC", c)) for c in captions),
          "screenshot plan: competitor name in screenshot caption")


def check_korean(root, check):
    folders = list((root / "appstore").glob("ko*"))
    app_sources = root / "Sources"
    catalogs = list(app_sources.rglob("*.xcstrings"))
    ko_resources = list(app_sources.rglob("ko*.lproj"))
    has_korean = bool(folders or ko_resources)
    parsed = [(path, json.loads(read(path))) for path in catalogs]
    for _, catalog in parsed:
        has_korean |= any("ko" in entry.get("localizations", {}) for entry in catalog.get("strings", {}).values())
    if not has_korean:
        print("note: no Korean localization declared; en-US only")
        return
    for path, catalog in parsed:
        for key, entry in catalog.get("strings", {}).items():
            if entry.get("shouldTranslate") is False or entry.get("extractionState") == "stale":
                continue
            source = catalog.get("sourceLanguage", "en")
            if source == "ko":
                continue
            unit = entry.get("localizations", {}).get("ko", {}).get("stringUnit", {})
            check(bool(unit.get("value", "").strip()) and unit.get("state") == "translated",
                  f"{path.name}: missing reviewed Korean translation for {key!r}")
    for path in ko_resources:
        for source in path.parent.glob("en*.lproj/*.strings"):
            translated = path / source.name
            english_keys = set(re.findall(r'^\s*"((?:[^"\\]|\\.)*)"\s*=', read(source), re.M))
            korean_keys = set(re.findall(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"[^"]', read(translated), re.M)) if translated.is_file() else set()
            check(not english_keys - korean_keys, f"{path.name}/{source.name}: missing Korean strings")


def check_configuration(root, check):
    config = read(root / "PlantLightMeter.xcconfig")
    settings = dict(re.findall(r"^([A-Z][A-Za-z0-9_]+)\s*=\s*(.*?)\s*$", config, re.M))
    check(settings.get("PRODUCT_BUNDLE_IDENTIFIER") == BUNDLE_ID, "xcconfig: wrong Bundle ID")
    release_name = read(root / "appstore/en-US/name.txt")
    check(len(release_name.splitlines()) == 1 and settings.get("INFOPLIST_KEY_CFBundleDisplayName") == release_name,
          "xcconfig: display name must match the confirmed en-US title")
    check(settings.get("GENERATE_INFOPLIST_FILE") == "YES", "xcconfig: expected generated Info.plist")
    check(settings.get("INFOPLIST_KEY_NSCameraUsageDescription") == CAMERA,
          "xcconfig: camera permission description differs from SPEC")
    check(CAMERA in read(root / "SPEC.md"), "SPEC: missing matching camera explanation")
    check(not [key for key in settings if key.startswith("INFOPLIST_KEY_NS")
               and key.endswith("UsageDescription") and key != "INFOPLIST_KEY_NSCameraUsageDescription"],
          "xcconfig: unexpected sensitive permission description")
    manifest = plist(root / "PrivacyInfo.xcprivacy")
    for key, value in {
        "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": [], "NSPrivacyCollectedDataTypes": [],
    }.items():
        check(type(manifest.get(key)) is type(value) and manifest[key] == value,
              f"PrivacyInfo: unexpected or missing {key}")
    swift = "\n".join(read(path) for path in (root / "Sources").rglob("*.swift"))
    defaults = bool(re.search(r"\bUserDefaults\b|@AppStorage\b", swift))
    expected_apis = ([{"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
                       "NSPrivacyAccessedAPITypeReasons": ["CA92.1"]}] if defaults else [])
    check(manifest.get("NSPrivacyAccessedAPITypes") == expected_apis,
          "PrivacyInfo: required-reason declaration does not match current watched APIs")
    check(not re.search(r"\b(URLSession|FirebaseAnalytics|ASIdentifierManager|AdSupport)\b", swift),
          "Sources: privacy review needed for networking, advertising or analytics")

    project = read(root / "PlantLightMeter.xcodeproj/project.pbxproj")
    fileid = re.search(rf"({ID})\s*=\s*\{{isa = PBXFileReference;[^}}]*path = PrivacyInfo\.xcprivacy;", project)
    buildid = re.search(rf"({ID})\s*=\s*\{{isa = PBXBuildFile;\s*fileRef = {fileid.group(1)};", project) if fileid else None
    app_target = next((m for m in re.findall(r"\{\s*isa = PBXNativeTarget;\s*[^}]+\}", project)
                       if "com.apple.product-type.application" in m), "")
    phases = re.search(r"buildPhases\s*=\s*\(([^)]+)\)", app_target)
    included = False
    if buildid and phases:
        for phase in re.findall(ID, phases.group(1)):
            block = re.search(rf"{phase}\s*=\s*\{{isa = PBXResourcesBuildPhase;[^}}]+\}}", project)
            included |= bool(block and buildid.group(1) in block.group())
    check(included, "Xcode project: PrivacyInfo must be in the app resources phase")

    storekit = json.loads(read(root / "PlantLightMeter.storekit"))
    pro = read(root / "Sources/LightMeterCore/ProAccess.swift")
    app_store = read(root / "Sources/PlantLightMeter/ProStore.swift")
    found_id = re.search(r'\bproductID\s*=\s*"([^"]+)"', pro)
    check(bool(found_id and found_id.group(1) == PRODUCT_ID) and
          bool(re.search(r"\bproductID\s*=\s*ProAccess\.productID\b", app_store)),
          "StoreKit: code does not use confirmed product ID")
    products = storekit.get("products", [])
    check(isinstance(products, list) and len(products) == 1 and isinstance(products[0], dict)
          and products[0].get("productID") == PRODUCT_ID
          and products[0].get("type") == "NonConsumable"
          and products[0].get("displayPrice") == US_TEST_PRICE,
          "StoreKit: expected one matching US $6.99 non-consumable product")
    check(storekit.get("settings", {}).get("_storefront") == "USA",
          "StoreKit: test price must use the USA storefront")
    check(storekit.get("subscriptionGroups") == [] and storekit.get("nonRenewingSubscriptions") == [],
          "StoreKit: no subscriptions allowed")
    return manifest


def check_built_app(settings_path, expected_manifest, check):
    items = json.loads(read(settings_path))
    matches = [entry["buildSettings"] for entry in items if entry.get("target") == "PlantLightMeter"]
    if not matches:
        check(False, "xcodebuild settings: PlantLightMeter app target missing")
        return
    settings = matches[0]
    app = Path(settings["TARGET_BUILD_DIR"]) / settings["FULL_PRODUCT_NAME"]
    info = plist(app / "Info.plist")
    check(info.get("CFBundleIdentifier") == BUNDLE_ID, "built app: wrong Bundle ID")
    check(info.get("CFBundleDisplayName") == read(ROOT / "appstore/en-US/name.txt"),
          "built app: display name does not match the confirmed en-US title")
    check(info.get("NSCameraUsageDescription") == CAMERA, "built app: wrong camera description")
    check(not [key for key in info if key.startswith("NS") and key.endswith("UsageDescription")
               and key != "NSCameraUsageDescription"], "built app: unexpected permission description")
    check(plist(app / "PrivacyInfo.xcprivacy") == expected_manifest,
          "built app: bundled PrivacyInfo differs from source")
    check(not any(app.rglob("*.storekit")), "built app: local StoreKit test config must not be bundled")
    print("checked simulator app Info.plist and bundled PrivacyInfo.xcprivacy")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-settings-json", type=Path, help="verify the app built by xcodebuild")
    args = parser.parse_args()
    errors = []

    def check(condition, message):
        if not condition:
            errors.append(message)

    try:
        check_storefront(ROOT, check)
        check_korean(ROOT, check)
        manifest = check_configuration(ROOT, check)
        if args.build_settings_json is not None:
            check_built_app(args.build_settings_json, manifest, check)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, IndexError, plistlib.InvalidFileException) as error:
        errors.append(f"Could not read release metadata: {error}")

    if errors:
        for error in errors:
            print(f"ERROR: {error}", file=sys.stderr)
        return 1
    print("release metadata checks passed (draft; no App Store Connect validation)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
