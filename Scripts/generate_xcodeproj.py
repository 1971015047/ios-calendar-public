#!/usr/bin/env python3
"""Generate a deterministic Xcode project for the MIUICalendar sources."""

from __future__ import annotations

import hashlib
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
PROJECT = ROOT / "MIUICalendar.xcodeproj"
APP = ROOT / "MIUICalendar"
TESTS = ROOT / "MIUICalendarTests"


def uid(*parts: str) -> str:
    return hashlib.md5("|".join(parts).encode("utf-8")).hexdigest().upper()[:24]


def rel(path: pathlib.Path) -> str:
    return path.relative_to(ROOT).as_posix()


SOURCES = sorted(
    p for p in APP.rglob("*.swift")
    if p.is_file()
)
TEST_SOURCES = sorted(p for p in TESTS.rglob("*.swift") if p.is_file())
FONTS = sorted((APP / "Resources" / "Fonts").glob("*.otf"))
ASSETS = APP / "Resources" / "Assets.xcassets"
ICONS = APP / "Resources" / "DateIcons.xcassets"
WIDGET = ROOT / "CalendarWidgets"
WIDGET_FILES = [WIDGET / n for n in ("CalendarWidgets.swift", "Info.plist", "Shared.entitlements")]
WIDGET_SOURCES = [WIDGET_FILES[0], APP / "Models/CalendarEvent.swift", APP / "Views/Components/WidgetCards.swift"]
WIDGET_SOURCES += [APP / "Core" / (n + ".swift") for n in (
    "CalendarMath", "ChineseCalendar", "Festivals", "SolarTermCalculator", "HolidayData", "YearContext", "WidgetCalendar"
)]
HOLIDAYS = APP / "Resources" / "holidays.json"
PRIVACY = APP / "Resources" / "PrivacyInfo.xcprivacy"
INFO = APP / "Resources" / "Info.plist"


def file_ref(path: pathlib.Path) -> str:
    return uid("file", rel(path))


def build_file(path: pathlib.Path) -> str:
    return uid("build", rel(path))


def file_type(path: pathlib.Path) -> str:
    suffix = path.suffix.lower()
    if path.name.endswith(".xcassets"):
        return "folder.assetcatalog"
    if suffix == ".swift":
        return "sourcecode.swift"
    if suffix == ".plist":
        return "text.plist.xml"
    if suffix == ".json":
        return "text.json"
    if suffix == ".otf":
        return "file"
    if suffix == ".xcprivacy":
        return "text.xml"
    return "file"


def quote(value: str) -> str:
    if any(ch in value for ch in " :;()$@=,"):
        escaped = value.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'
    return value


group_root = uid("group", "root")
group_app = uid("group", "MIUICalendar")
group_app_code = uid("group", "App")
group_models = uid("group", "Models")
group_core = uid("group", "Core")
group_design = uid("group", "Design")
group_views = uid("group", "Views")
group_components = uid("group", "Views/Components")
group_resources = uid("group", "Resources")
group_fonts = uid("group", "Resources/Fonts")
group_tests = uid("group", "MIUICalendarTests")
group_products = uid("group", "Products")
ui_source = ROOT / "CalendarUITests/CalendarInteractionTests.swift"
group_ui = uid("group", "CalendarUITests")
target_ui = uid("target", "ui")
product_ui = uid("product", "CalendarUITests.xctest")
config_ui = uid("configlist", "ui")

target_app = uid("target", "app")
target_tests = uid("target", "tests")
project_id = uid("project")

product_app = uid("product", "MIUICalendar.app")
group_widget = uid("group", "CalendarWidgets")
target_widget = uid("target", "widget")
product_widget = uid("product", "CalendarWidgets.appex")
embed_phase = uid("phase", "embed")
embed_item = uid("build", "embed")
widget_proxy = uid("proxy", "widget")
widget_dependency = uid("dependency", "widget")
widget_configs = uid("configlist", "widget")
product_tests = uid("product", "MIUICalendarTests.xctest")

phases_app_sources = uid("phase", "app-sources")
phases_app_frameworks = uid("phase", "app-frameworks")
phases_app_resources = uid("phase", "app-resources")
phases_tests_sources = uid("phase", "tests-sources")
phases_tests_frameworks = uid("phase", "tests-frameworks")
phases_tests_resources = uid("phase", "tests-resources")

config_list_project = uid("configlist", "project")
config_list_app = uid("configlist", "app")
config_list_tests = uid("configlist", "tests")
config_project_debug = uid("config", "project-debug")
config_project_release = uid("config", "project-release")
config_app_debug = uid("config", "app-debug")
config_app_release = uid("config", "app-release")
config_tests_debug = uid("config", "tests-debug")
config_tests_release = uid("config", "tests-release")

dependency_proxy = uid("proxy", "tests-app")
dependency_target = uid("dependency", "tests-app")


def group_children_for(directory: pathlib.Path, group_id: str, path_prefix: str) -> list[str]:
    """Build direct children for a directory group."""
    children = []
    for child in sorted(directory.iterdir(), key=lambda p: p.name):
        if child.is_dir():
            if directory == APP and child.name == "Resources":
                children.append(group_resources)
            elif directory == APP and child.name == "Views" and child.name == "Components":
                pass
        else:
            if child == INFO:
                continue
            children.append(file_ref(child))
    return children


def group_block(group_id: str, name: str, path: str | None, children: list[str]) -> str:
    lines = [f"\t\t{group_id} /* {name} */ = {{"]
    lines.append("\t\t\tisa = PBXGroup;")
    lines.append("\t\t\tchildren = (")
    for child in children:
        lines.append(f"\t\t\t\t{child},")
    lines.append("\t\t\t);")
    if path:
        lines.append(f"\t\t\tpath = {quote(path)};")
    lines.append('\t\t\tsourceTree = "<group>";')
    lines.append("\t\t};")
    return "\n".join(lines)


def file_ref_block(path: pathlib.Path) -> str:
    return (
        f"\t\t{file_ref(path)} /* {path.name} */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = {file_type(path)}; path = {quote(path.name)}; "
        'sourceTree = "<group>"; };'
    )


def build_file_block(path: pathlib.Path) -> str:
    return (
        f"\t\t{build_file(path)} /* {path.name} in Sources */ = {{isa = PBXBuildFile; "
        f"fileRef = {file_ref(path)} /* {path.name} */; }};"
    )


def build_file_resource_block(path: pathlib.Path) -> str:
    return (
        f"\t\t{build_file(path)} /* {path.name} in Resources */ = {{isa = PBXBuildFile; "
        f"fileRef = {file_ref(path)} /* {path.name} */; }};"
    )


code_children = {
    "App": sorted([p for p in SOURCES if p.parent == APP / "App"]),
    "Models": sorted([p for p in SOURCES if p.parent == APP / "Models"]),
    "Core": sorted([p for p in SOURCES if p.parent == APP / "Core"]),
    "Design": sorted([p for p in SOURCES if p.parent == APP / "Design"]),
    "Views": sorted([p for p in SOURCES if p.parent == APP / "Views"]),
    "Components": sorted([p for p in SOURCES if p.parent == APP / "Views" / "Components"]),
}

resources_files = [ASSETS, ICONS, HOLIDAYS, PRIVACY] + FONTS

app_group_children = [
    group_app_code,
    group_models,
    group_core,
    group_design,
    group_views,
    group_resources,
]

objects: list[str] = []

objects.append(group_block(group_root, "Main", None, [group_app, group_widget, group_tests, group_ui, group_products]))
objects.append(group_block(group_widget, WIDGET.name, WIDGET.name, [file_ref(p) for p in WIDGET_FILES]))
objects.append(group_block(group_app, "MIUICalendar", "MIUICalendar", app_group_children))
objects.append(group_block(group_app_code, "App", "App", [file_ref(p) for p in code_children["App"]]))
objects.append(group_block(group_models, "Models", "Models", [file_ref(p) for p in code_children["Models"]]))
objects.append(group_block(group_core, "Core", "Core", [file_ref(p) for p in code_children["Core"]]))
objects.append(group_block(group_design, "Design", "Design", [file_ref(p) for p in code_children["Design"]]))
objects.append(group_block(group_views, "Views", "Views", [file_ref(p) for p in code_children["Views"]] + [group_components]))
objects.append(group_block(group_components, "Components", "Components", [file_ref(p) for p in code_children["Components"]]))
objects.append(
    group_block(
        group_resources,
        "Resources",
        "Resources",
        [file_ref(ASSETS), file_ref(ICONS), file_ref(HOLIDAYS), file_ref(PRIVACY), file_ref(INFO), group_fonts],
    )
)
objects.append(group_block(group_fonts, "Fonts", "Fonts", [file_ref(p) for p in FONTS]))
objects.append(group_block(group_tests, "MIUICalendarTests", "MIUICalendarTests", [file_ref(p) for p in TEST_SOURCES]))
objects.append(group_block(group_products, "Products", None, [product_app, product_widget, product_tests, product_ui]))
objects.append(group_block(group_ui, "CalendarUITests", "CalendarUITests", [file_ref(ui_source)]))
objects.append(file_ref_block(ui_source))
objects.append(build_file_block(ui_source))
objects.append(f'\t\t{product_ui} /* CalendarUITests.xctest */ = {{isa = PBXFileReference; '
               'explicitFileType = wrapper.cfbundle; includeInIndex = 0; '
               'path = CalendarUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };')
ui_phases = []
for title in ["Sources", "Frameworks", "Resources"]:
    phase = uid("ui-phase", title)
    ui_phases.append(phase)
    files = f"{build_file(ui_source)}, " if title == "Sources" else ""
    objects.append(f'\t\t{phase} = {{isa = PBX{title}BuildPhase; buildActionMask = 2147483647; '
                   f'files = ({files}); runOnlyForDeploymentPostprocessing = 0; }};')
ui_proxy = uid("proxy", "ui-app")
ui_dependency = uid("dependency", "ui-app")
objects.append(f'\t\t{ui_proxy} = {{isa = PBXContainerItemProxy; containerPortal = {project_id}; '
               f'proxyType = 1; remoteGlobalIDString = {target_app}; remoteInfo = MIUICalendar; }};')
objects.append(f'\t\t{ui_dependency} = {{isa = PBXTargetDependency; target = {target_app}; targetProxy = {ui_proxy}; }};')
objects.append(
    f'\t\t{target_ui} /* CalendarUITests */ = {{isa = PBXNativeTarget; buildConfigurationList = {config_ui}; '
    f'buildPhases = ({", ".join(ui_phases)}, ); buildRules = (); dependencies = ({ui_dependency}, ); '
    f'name = CalendarUITests; productName = CalendarUITests; productReference = {product_ui}; '
    'productType = "com.apple.product-type.bundle.ui-testing"; };'
)

for path in SOURCES + TEST_SOURCES + WIDGET_FILES:
    objects.append(file_ref_block(path))
for path in resources_files:
    objects.append(file_ref_block(path))
objects.append(file_ref_block(INFO))

# The extension compiles the same Foundation calculations and card views as the host.
# Each target needs its own build references, even when file references are shared.
objects.append(f'\t\t{product_widget} /* CalendarWidgets.appex */ = {{isa = PBXFileReference; '
               'explicitFileType = "wrapper.app-extension"; includeInIndex = 0; '
               'path = CalendarWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; };')
objects.append(f'\t\t{embed_item} = {{isa = PBXBuildFile; fileRef = {product_widget}; '
               'settings = { ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };')
objects.append(f'\t\t{embed_phase} /* Embed App Extensions */ = {{isa = PBXCopyFilesBuildPhase; '
               'buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; '
               f'files = ({embed_item}, ); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0; }};')
objects.append(f'\t\t{widget_proxy} = {{isa = PBXContainerItemProxy; containerPortal = {project_id}; '
               f'proxyType = 1; remoteGlobalIDString = {target_widget}; remoteInfo = CalendarWidgets; }};')
objects.append(f'\t\t{widget_dependency} = {{isa = PBXTargetDependency; target = {target_widget}; '
               f'targetProxy = {widget_proxy}; }};')
widget_phases = []
for title, paths in [("Sources", WIDGET_SOURCES), ("Frameworks", []), ("Resources", [ASSETS, HOLIDAYS, PRIVACY])]:
    phase = uid("widget-phase", title)
    widget_phases.append(phase)
    entries = []
    for p in paths:
        build_id = uid("widget-build", rel(p))
        objects.append(f'\t\t{build_id} /* {p.name} in {title} */ = {{isa = PBXBuildFile; fileRef = {file_ref(p)}; }};')
        entries.append(f'{build_id}, ')
    objects.append(f'\t\t{phase} = {{isa = PBX{title}BuildPhase; buildActionMask = 2147483647; '
                   f'files = ({"".join(entries)}); runOnlyForDeploymentPostprocessing = 0; }};')
objects.append(
    f'\t\t{target_widget} /* CalendarWidgets */ = {{\n'
    f'\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {widget_configs};\n'
    f'\t\t\tbuildPhases = ({", ".join(widget_phases)}, );\n'
    '\t\t\tbuildRules = ();\n\t\t\tdependencies = ();\n\t\t\tname = CalendarWidgets;\n'
    f'\t\t\tproductName = CalendarWidgets;\n\t\t\tproductReference = {product_widget};\n'
    '\t\t\tproductType = "com.apple.product-type.app-extension";\n\t\t};'
)

objects.append(
    f"\t\t{product_app} /* MIUICalendar.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; "
    'includeInIndex = 0; path = MIUICalendar.app; sourceTree = BUILT_PRODUCTS_DIR; };'
)
objects.append(
    f"\t\t{product_tests} /* MIUICalendarTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; "
    'includeInIndex = 0; path = MIUICalendarTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };'
)

for path in SOURCES:
    objects.append(build_file_block(path))
for path in TEST_SOURCES:
    objects.append(build_file_block(path))
for path in resources_files:
    objects.append(build_file_resource_block(path))

objects.append(
    "\n".join(
        [
            f"\t\t{phases_app_sources} /* Sources */ = {{",
            "\t\t\tisa = PBXSourcesBuildPhase;",
            "\t\t\tbuildActionMask = 2147483647;",
            "\t\t\tfiles = (",
            *[f"\t\t\t\t{build_file(p)} /* {p.name} in Sources */," for p in SOURCES],
            "\t\t\t);",
            "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
            "\t\t};",
        ]
    )
)
objects.append(
    "\n".join(
        [
            f"\t\t{phases_app_resources} /* Resources */ = {{",
            "\t\t\tisa = PBXResourcesBuildPhase;",
            "\t\t\tbuildActionMask = 2147483647;",
            "\t\t\tfiles = (",
            *[f"\t\t\t\t{build_file(p)} /* {p.name} in Resources */," for p in resources_files],
            "\t\t\t);",
            "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
            "\t\t};",
        ]
    )
)
objects.append(
    "\n".join(
        [
            f"\t\t{phases_tests_sources} /* Sources */ = {{",
            "\t\t\tisa = PBXSourcesBuildPhase;",
            "\t\t\tbuildActionMask = 2147483647;",
            "\t\t\tfiles = (",
            *[f"\t\t\t\t{build_file(p)} /* {p.name} in Sources */," for p in TEST_SOURCES],
            "\t\t\t);",
            "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
            "\t\t};",
        ]
    )
)
for phase_id in (phases_app_frameworks, phases_tests_frameworks):
    objects.append(
        "\n".join(
            [
                f"\t\t{phase_id} /* Frameworks */ = {{",
                "\t\t\tisa = PBXFrameworksBuildPhase;",
                "\t\t\tbuildActionMask = 2147483647;",
                "\t\t\tfiles = (",
                "\t\t\t);",
                "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                "\t\t};",
            ]
        )
    )
objects.append(
    "\n".join(
        [
            f"\t\t{phases_tests_resources} /* Resources */ = {{",
            "\t\t\tisa = PBXResourcesBuildPhase;",
            "\t\t\tbuildActionMask = 2147483647;",
            "\t\t\tfiles = (",
            "\t\t\t);",
            "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
            "\t\t};",
        ]
    )
)

objects.append(
    "\n".join(
        [
            f"\t\t{target_app} /* MIUICalendar */ = {{",
            "\t\t\tisa = PBXNativeTarget;",
            f"\t\t\tbuildConfigurationList = {config_list_app};",
            "\t\t\tbuildPhases = (",
            f"\t\t\t\t{phases_app_sources} /* Sources */,",
            f"\t\t\t\t{phases_app_frameworks} /* Frameworks */,",
            f"\t\t\t\t{phases_app_resources} /* Resources */,",
            f"\t\t\t\t{embed_phase} /* Embed App Extensions */,",
            "\t\t\t);",
            "\t\t\tbuildRules = ();",
            f"\t\t\tdependencies = ({widget_dependency}, );",
            "\t\t\tname = MIUICalendar;",
            "\t\t\tproductName = MIUICalendar;",
            f"\t\t\tproductReference = {product_app} /* MIUICalendar.app */;",
            '\t\t\tproductType = "com.apple.product-type.application";',
            "\t\t};",
        ]
    )
)
objects.append(
    "\n".join(
        [
            f"\t\t{target_tests} /* MIUICalendarTests */ = {{",
            "\t\t\tisa = PBXNativeTarget;",
            f"\t\t\tbuildConfigurationList = {config_list_tests};",
            "\t\t\tbuildPhases = (",
            f"\t\t\t\t{phases_tests_sources} /* Sources */,",
            f"\t\t\t\t{phases_tests_frameworks} /* Frameworks */,",
            f"\t\t\t\t{phases_tests_resources} /* Resources */,",
            "\t\t\t);",
            "\t\t\tbuildRules = ();",
            "\t\t\tdependencies = (",
            f"\t\t\t\t{dependency_target} /* PBXTargetDependency */,",
            "\t\t\t);",
            "\t\t\tname = MIUICalendarTests;",
            "\t\t\tproductName = MIUICalendarTests;",
            f"\t\t\tproductReference = {product_tests} /* MIUICalendarTests.xctest */;",
            '\t\t\tproductType = "com.apple.product-type.bundle.unit-test";',
            "\t\t};",
        ]
    )
)

objects.append(
    "\n".join(
        [
            f"\t\t{dependency_proxy} /* PBXContainerItemProxy */ = {{",
            "\t\t\tisa = PBXContainerItemProxy;",
            f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
            "\t\t\tproxyType = 1;",
            f"\t\t\tremoteGlobalIDString = {target_app};",
            "\t\t\tremoteInfo = MIUICalendar;",
            "\t\t};",
        ]
    )
)
objects.append(
    "\n".join(
        [
            f"\t\t{dependency_target} /* PBXTargetDependency */ = {{",
            "\t\t\tisa = PBXTargetDependency;",
            f"\t\t\ttarget = {target_app} /* MIUICalendar */;",
            f"\t\t\ttargetProxy = {dependency_proxy} /* PBXContainerItemProxy */;",
            "\t\t};",
        ]
    )
)

common_project_settings = {
    "CALENDAR_APP_GROUP": "group.com.coldcoffee.miuicalendar",
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
    "CLANG_CXX_LANGUAGE_STANDARD": '"gnu++20"',
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_COMMA": "YES",
    "CLANG_WARN_CONSTANT_CONVERSION": "YES",
    "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
    "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_EMPTY_BODY": "YES",
    "CLANG_WARN_ENUM_CONVERSION": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_INT_CONVERSION": "YES",
    "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
    "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
    "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
    "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
    "CLANG_WARN_STRICT_PROTOTYPES": "YES",
    "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
    "COPY_PHASE_STRIP": "NO",
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_TESTABILITY": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)")',
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
    "MTL_FAST_MATH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"',
    "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": "5.0",
}

release_settings = dict(common_project_settings)
release_settings.update(
    {
        "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
        "ENABLE_NS_ASSERTIONS": "NO",
        "ENABLE_TESTABILITY": "NO",
        "GCC_OPTIMIZATION_LEVEL": "s",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL": '"-O"',
        "VALIDATE_PRODUCT": "YES",
    }
)
release_settings.pop("GCC_DYNAMIC_NO_PIC", None)
release_settings.pop("SWIFT_ACTIVE_COMPILATION_CONDITIONS", None)
release_settings.pop("GCC_PREPROCESSOR_DEFINITIONS", None)


def settings_block(config_id: str, name: str, settings: dict[str, str]) -> str:
    lines = [
        f"\t\t{config_id} /* {name} */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
    ]
    for key in sorted(settings):
        lines.append(f"\t\t\t\t{key} = {settings[key]};")
    lines.extend(
        [
            "\t\t\t};",
            f"\t\t\tname = {name};",
            "\t\t};",
        ]
    )
    return "\n".join(lines)


objects.append(settings_block(config_project_debug, "Debug", common_project_settings))
objects.append(settings_block(config_project_release, "Release", release_settings))

app_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "CalendarGridV2",
    "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": "(" + ", ".join(
        f"CalendarDateV2D{d:02}W{w}" for d in range(1, 32) for w in range(1, 8)) + ", )",
    "CODE_SIGN_ENTITLEMENTS": "CalendarWidgets/Shared.entitlements",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "7",
    "DEVELOPMENT_ASSET_PATHS": '""',
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": '"MIUICalendar/Resources/Info.plist"',
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks")',
    "MARKETING_VERSION": "1.4.2",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.coldcoffee.miuicalendar",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
objects.append(settings_block(config_app_debug, "Debug", app_common))
objects.append(settings_block(config_app_release, "Release", app_common))

widget_common = {k: v for k, v in app_common.items() if not k.startswith("ASSETCATALOG_COMPILER_")}
widget_common.update({
    "INFOPLIST_FILE": "CalendarWidgets/Info.plist",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.coldcoffee.miuicalendar.widgets",
    "APPLICATION_EXTENSION_API_ONLY": "YES",
    "SKIP_INSTALL": "YES",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks")',
})
for name in ["Debug", "Release"]:
    objects.append(settings_block(uid("widget-config", name), name, widget_common))

tests_common = {
    "BUNDLE_LOADER": '"$(TEST_HOST)"',
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": app_common["CURRENT_PROJECT_VERSION"],
    "GENERATE_INFOPLIST_FILE": "YES",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks")',
    "MARKETING_VERSION": app_common["MARKETING_VERSION"],
    "PRODUCT_BUNDLE_IDENTIFIER": "com.coldcoffee.miuicalendar.tests",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "TARGETED_DEVICE_FAMILY": "1",
    "TEST_HOST": '"$(BUILT_PRODUCTS_DIR)/MIUICalendar.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/MIUICalendar"',
}
objects.append(settings_block(config_tests_debug, "Debug", tests_common))
objects.append(settings_block(config_tests_release, "Release", tests_common))


def config_list_block(config_list_id: str, debug_id: str, release_id: str) -> str:
    return "\n".join(
        [
            f"\t\t{config_list_id} /* Build configuration list for PBXNativeTarget */ = {{",
            "\t\t\tisa = XCConfigurationList;",
            "\t\t\tbuildConfigurations = (",
            f"\t\t\t\t{debug_id} /* Debug */,",
            f"\t\t\t\t{release_id} /* Release */,",
            "\t\t\t);",
            "\t\t\tdefaultConfigurationIsVisible = 0;",
            '\t\t\tdefaultConfigurationName = "Release";',
            "\t\t};",
        ]
    )


objects.append(config_list_block(config_list_project, config_project_debug, config_project_release))
objects.append(config_list_block(config_list_app, config_app_debug, config_app_release))
objects.append(config_list_block(widget_configs, uid("widget-config", "Debug"), uid("widget-config", "Release")))
objects.append(config_list_block(config_list_tests, config_tests_debug, config_tests_release))
ui_common = {k: v for k, v in tests_common.items() if k not in ("BUNDLE_LOADER", "TEST_HOST")}
ui_common["TEST_TARGET_NAME"] = "MIUICalendar"
ui_common["PRODUCT_BUNDLE_IDENTIFIER"] = "com.coldcoffee.miuicalendar.uitests"
for name in ["Debug", "Release"]:
    objects.append(settings_block(uid("ui-config", name), name, ui_common))
objects.append(config_list_block(config_ui, uid("ui-config", "Debug"), uid("ui-config", "Release")))

objects.append(
    "\n".join(
        [
            f"\t\t{project_id} /* Project object */ = {{",
            "\t\t\tisa = PBXProject;",
            "\t\t\tattributes = {",
            "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
            "\t\t\t\tLastSwiftUpdateCheck = 1600;",
            "\t\t\t\tLastUpgradeCheck = 1600;",
            "\t\t\t\tTargetAttributes = {",
            f"\t\t\t\t\t{target_app} = {{CreatedOnToolsVersion = 16.0; }};",
            f"\t\t\t\t\t{target_widget} = {{CreatedOnToolsVersion = 16.0; }};",
            f"\t\t\t\t\t{target_tests} = {{CreatedOnToolsVersion = 16.0; TestTargetID = {target_app}; }};",
            f"\t\t\t\t\t{target_ui} = {{CreatedOnToolsVersion = 16.0; TestTargetID = {target_app}; }};",
            "\t\t\t\t};",
            "\t\t\t};",
            f"\t\t\tbuildConfigurationList = {config_list_project} /* Build configuration list for PBXProject */;",
            '\t\t\tcompatibilityVersion = "Xcode 14.0";',
            "\t\t\tdevelopmentRegion = en;",
            '\t\t\thasScannedForEncodings = 0;',
            '\t\t\tknownRegions = (en, Base, "zh-Hans");',
            f"\t\t\tmainGroup = {group_root};",
            f"\t\t\tproductRefGroup = {group_products} /* Products */;",
            '\t\t\tprojectDirPath = "";',
            '\t\t\tprojectRoot = "";',
            "\t\t\ttargets = (",
            f"\t\t\t\t{target_app} /* MIUICalendar */,",
            f"\t\t\t\t{target_widget} /* CalendarWidgets */,",
            f"\t\t\t\t{target_tests} /* MIUICalendarTests */,",
            f"\t\t\t\t{target_ui} /* CalendarUITests */,",
            "\t\t\t);",
            "\t\t};",
        ]
    )
)

section_order = [
    "PBXBuildFile",
    "PBXContainerItemProxy",
    "PBXCopyFilesBuildPhase",
    "PBXFileReference",
    "PBXFrameworksBuildPhase",
    "PBXGroup",
    "PBXNativeTarget",
    "PBXProject",
    "PBXResourcesBuildPhase",
    "PBXSourcesBuildPhase",
    "PBXTargetDependency",
    "XCBuildConfiguration",
    "XCConfigurationList",
]

grouped: dict[str, list[str]] = {name: [] for name in section_order}
for text in objects:
    match = re.search(r"isa = (\w+);", text)
    if not match:
        raise SystemExit(f"object without isa: {text[:80]}")
    section = match.group(1)
    grouped.setdefault(section, []).append(text)

body_parts: list[str] = []
for section in section_order:
    entries = grouped.get(section, [])
    if not entries:
        continue
    body_parts.append(f"/* Begin {section} section */")
    body_parts.extend(entries)
    body_parts.append(f"/* End {section} section */")

unknown = sorted(set(grouped) - set(section_order))
if unknown:
    raise SystemExit(f"unknown sections: {unknown}")

contents = (
    "// !$*UTF8*$!\n"
    "{\n"
    "\tarchiveVersion = 1;\n"
    "\tclasses = {\n"
    "\t};\n"
    "\tobjectVersion = 56;\n"
    "\tobjects = {\n\n"
    + "\n\n".join(body_parts)
    + "\n\n\t};\n"
    f"\trootObject = {project_id} /* Project object */;\n"
    "}\n"
)

PROJECT.mkdir(parents=True, exist_ok=True)
(PROJECT / "project.pbxproj").write_text(contents, encoding="utf-8")

scheme_dir = PROJECT / "xcshareddata" / "xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <PreActions>
         <ExecutionAction ActionType="Xcode.IDEStandardExecutionActionsCore.ExecutionActionType.ShellScriptAction">
            <ActionContent title="Prepare weekday and date icons" scriptText="bash &quot;$SRCROOT/Scripts/prepare_icons.sh&quot;">
               <EnvironmentBuildable>
                  <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_app}" BuildableName="MIUICalendar.app" BlueprintName="MIUICalendar" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
               </EnvironmentBuildable>
            </ActionContent>
         </ExecutionAction>
      </PreActions>
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_app}" BuildableName="MIUICalendar.app" BlueprintName="MIUICalendar" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
         </BuildActionEntry>
         <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_tests}" BuildableName="MIUICalendarTests.xctest" BlueprintName="MIUICalendarTests" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
      <MacroExpansion>
         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_app}" BuildableName="MIUICalendar.app" BlueprintName="MIUICalendar" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
      </MacroExpansion>
      <Testables>
         <TestableReference skipped="NO">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_tests}" BuildableName="MIUICalendarTests.xctest" BlueprintName="MIUICalendarTests" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_app}" BuildableName="MIUICalendar.app" BlueprintName="MIUICalendar" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_app}" BuildableName="MIUICalendar.app" BlueprintName="MIUICalendar" ReferencedContainer="container:MIUICalendar.xcodeproj"/>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration="Debug"/>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
"""
(scheme_dir / "MIUICalendar.xcscheme").write_text(scheme, encoding="utf-8")

ui_scheme = scheme.replace(target_tests, target_ui).replace("MIUICalendarTests", "CalendarUITests")
(scheme_dir / "CalendarGestures.xcscheme").write_text(ui_scheme, encoding="utf-8")

print(f"generated project with {len(SOURCES)} app sources, {len(TEST_SOURCES)} test sources, {len(resources_files)} resources")
