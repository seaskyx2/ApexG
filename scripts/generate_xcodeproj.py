import hashlib
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAFE_FILENAME_RE = re.compile(r"^[A-Za-z0-9._/-]+$")


def oid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def plist_quote(val: str) -> str:
    if re.fullmatch(r"[A-Za-z0-9_./-]+", val):
        return val
    escaped = val.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def collect_swift_files(rel_dir: str) -> list[str]:
    full = os.path.join(ROOT, rel_dir)
    if not os.path.isdir(full):
        return []
    out = []
    for root, _, files in os.walk(full):
        for fn in sorted(files):
            if fn.endswith(".swift"):
                rel = os.path.relpath(os.path.join(root, fn), ROOT).replace(os.sep, "/")
                if not SAFE_FILENAME_RE.fullmatch(rel):
                    raise ValueError(f"Unsafe path: {rel}")
                out.append(rel)
    return sorted(out)


def main():
    core_swift = collect_swift_files("ApexG/Core")
    sensors_swift = collect_swift_files("ApexG/Sensors")
    ui_swift = collect_swift_files("ApexG/UI")
    app_sources = core_swift + sensors_swift + ui_swift
    test_sources = ["Tests/ApexGTests.swift"]

    app_resources = [
        "ApexG/Assets.xcassets",
        "ApexG/PrivacyInfo.xcprivacy",
    ]
    all_files = app_sources + app_resources + ["ApexG/Info.plist"] + test_sources

    proj_dir = os.path.join(ROOT, "ApexG.xcodeproj")
    scheme_dir = os.path.join(proj_dir, "xcshareddata", "xcschemes")
    os.makedirs(scheme_dir, exist_ok=True)

    project_id = oid("PROJECT:ApexG")
    app_target_id = oid("TARGET:ApexG")
    test_target_id = oid("TARGET:ApexGTests")

    app_product_id = oid("PROD:ApexG.app")
    test_product_id = oid("PROD:ApexGTests.xctest")

    app_sources_phase = oid("PHASE:APP:SOURCES")
    app_frameworks_phase = oid("PHASE:APP:FRAMEWORKS")
    app_resources_phase = oid("PHASE:APP:RESOURCES")
    test_sources_phase = oid("PHASE:TEST:SOURCES")
    test_frameworks_phase = oid("PHASE:TEST:FRAMEWORKS")

    proj_cfg_list = oid("CFGLIST:PROJ")
    app_cfg_list = oid("CFGLIST:APP")
    test_cfg_list = oid("CFGLIST:TEST")
    proj_debug, proj_release = oid("CFG:PROJ:DEBUG"), oid("CFG:PROJ:RELEASE")
    app_debug, app_release = oid("CFG:APP:DEBUG"), oid("CFG:APP:RELEASE")
    test_debug, test_release = oid("CFG:TEST:DEBUG"), oid("CFG:TEST:RELEASE")

    test_dep_id = oid("DEP:TEST_ON_APP")
    app_proxy_id = oid("PROXY:APP")

    main_group = oid("GRP:MAIN")
    app_group = oid("GRP:APEXG")
    core_group = oid("GRP:CORE")
    sensors_group = oid("GRP:SENSORS")
    ui_group = oid("GRP:UI")
    tests_group = oid("GRP:TESTS")
    frameworks_group = oid("GRP:FRAMEWORKS")
    products_group = oid("GRP:PRODUCTS")

    file_refs = {p: oid("FREF:" + p) for p in all_files}
    build_files = {}
    for p in app_sources:
        build_files[("APP_SRC", p)] = oid("BF:APPSRC:" + p)
    for p in app_resources:
        build_files[("APP_RES", p)] = oid("BF:APPRES:" + p)
    for p in test_sources:
        build_files[("TEST_SRC", p)] = oid("BF:TESTSRC:" + p)

    sys_frameworks = {
        "SwiftUI": "System/Library/Frameworks/SwiftUI.framework",
        "UIKit": "System/Library/Frameworks/UIKit.framework",
        "CoreMotion": "System/Library/Frameworks/CoreMotion.framework",
        "CoreLocation": "System/Library/Frameworks/CoreLocation.framework",
        "AVFoundation": "System/Library/Frameworks/AVFoundation.framework",
        "QuartzCore": "System/Library/Frameworks/QuartzCore.framework",
    }
    fw_refs = {k: oid("FWREF:" + k) for k in sys_frameworks}
    app_fw_bfs = [(oid("BF:APPFW:" + k), fw_refs[k], k) for k in sys_frameworks]

    lines = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
        "/* Begin PBXBuildFile section */",
    ]
    for p in app_sources:
        lines.append(f"\t\t{build_files[('APP_SRC', p)]} /* {p} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_refs[p]} /* {p} */; }};")
    for p in app_resources:
        lines.append(f"\t\t{build_files[('APP_RES', p)]} /* {p} in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs[p]} /* {p} */; }};")
    for p in test_sources:
        lines.append(f"\t\t{build_files[('TEST_SRC', p)]} /* {p} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_refs[p]} /* {p} */; }};")
    for bf_id, fref_id, name in app_fw_bfs:
        lines.append(f"\t\t{bf_id} /* {name}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {name}.framework */; }};")
    lines.extend([
        "/* End PBXBuildFile section */",
        "",
        "/* Begin PBXContainerItemProxy section */",
        f"\t\t{app_proxy_id} /* PBXContainerItemProxy */ = {{",
        "\t\t\tisa = PBXContainerItemProxy;",
        f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
        "\t\t\tproxyType = 1;",
        f"\t\t\tremoteGlobalIDString = {app_target_id};",
        "\t\t\tremoteInfo = ApexG;",
        "\t\t};",
        "/* End PBXContainerItemProxy section */",
        "",
        "/* Begin PBXFileReference section */",
        f"\t\t{app_product_id} /* ApexG.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ApexG.app; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f"\t\t{test_product_id} /* ApexGTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = ApexGTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};",
    ])

    for p in all_files:
        ftype = "sourcecode.swift" if p.endswith(".swift") else ("folder.assetcatalog" if p.endswith(".xcassets") else "text.plist.xml")
        lines.append(f'\t\t{file_refs[p]} /* {p} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = {plist_quote(os.path.basename(p))}; path = {plist_quote(p)}; sourceTree = "<group>"; }};')
    for k, fw_path in sys_frameworks.items():
        lines.append(f"\t\t{fw_refs[k]} /* {k}.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = {k}.framework; path = {fw_path}; sourceTree = SDKROOT; }};")

    lines.extend([
        "/* End PBXFileReference section */",
        "",
        "/* Begin PBXFrameworksBuildPhase section */",
        f"\t\t{app_frameworks_phase} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, name in app_fw_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {name}.framework in Frameworks */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{test_frameworks_phase} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXFrameworksBuildPhase section */",
        "",
        "/* Begin PBXGroup section */",
        f"\t\t{main_group} = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_group} /* ApexG */,",
        f"\t\t\t\t{tests_group} /* Tests */,",
        f"\t\t\t\t{frameworks_group} /* Frameworks */,",
        f"\t\t\t\t{products_group} /* Products */,",
        "\t\t\t);",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{app_group} /* ApexG */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{core_group} /* Core */,",
        f"\t\t\t\t{sensors_group} /* Sensors */,",
        f"\t\t\t\t{ui_group} /* UI */,",
        f"\t\t\t\t{file_refs['ApexG/Assets.xcassets']} /* Assets.xcassets */,",
        f"\t\t\t\t{file_refs['ApexG/Info.plist']} /* Info.plist */,",
        f"\t\t\t\t{file_refs['ApexG/PrivacyInfo.xcprivacy']} /* PrivacyInfo.xcprivacy */,",
        "\t\t\t);",
        "\t\t\tname = ApexG;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
    ])
    for grp_id, grp_name, flist in [(core_group, "Core", core_swift), (sensors_group, "Sensors", sensors_swift), (ui_group, "UI", ui_swift), (tests_group, "Tests", test_sources)]:
        lines.extend([
            f"\t\t{grp_id} /* {grp_name} */ = {{",
            "\t\t\tisa = PBXGroup;",
            "\t\t\tchildren = (",
        ])
        for p in flist:
            lines.append(f"\t\t\t\t{file_refs[p]} /* {p} */,")
        lines.extend([
            "\t\t\t);",
            f"\t\t\tname = {grp_name};",
            '\t\t\tsourceTree = "<group>";',
            "\t\t};",
        ])

    lines.extend([
        f"\t\t{frameworks_group} /* Frameworks */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for k in sys_frameworks:
        lines.append(f"\t\t\t\t{fw_refs[k]} /* {k}.framework */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = Frameworks;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{products_group} /* Products */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_product_id} /* ApexG.app */,",
        f"\t\t\t\t{test_product_id} /* ApexGTests.xctest */,",
        "\t\t\t);",
        "\t\t\tname = Products;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        "/* End PBXGroup section */",
        "",
        "/* Begin PBXNativeTarget section */",
        f"\t\t{app_target_id} /* ApexG */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f'\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget "ApexG" */;',
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{app_sources_phase} /* Sources */,",
        f"\t\t\t\t{app_frameworks_phase} /* Frameworks */,",
        f"\t\t\t\t{app_resources_phase} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        "\t\t\t);",
        "\t\t\tname = ApexG;",
        "\t\t\tproductName = ApexG;",
        f"\t\t\tproductReference = {app_product_id} /* ApexG.app */;",
        '\t\t\tproductType = "com.apple.product-type.application";',
        "\t\t};",
        f"\t\t{test_target_id} /* ApexGTests */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f'\t\t\tbuildConfigurationList = {test_cfg_list} /* Build configuration list for PBXNativeTarget "ApexGTests" */;',
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{test_sources_phase} /* Sources */,",
        f"\t\t\t\t{test_frameworks_phase} /* Frameworks */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{test_dep_id} /* PBXTargetDependency */,",
        "\t\t\t);",
        "\t\t\tname = ApexGTests;",
        "\t\t\tproductName = ApexGTests;",
        f"\t\t\tproductReference = {test_product_id} /* ApexGTests.xctest */;",
        '\t\t\tproductType = "com.apple.product-type.bundle.unit-test";',
        "\t\t};",
        "/* End PBXNativeTarget section */",
        "",
        "/* Begin PBXProject section */",
        f"\t\t{project_id} /* Project object */ = {{",
        "\t\t\tisa = PBXProject;",
        "\t\t\tattributes = {",
        "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
        "\t\t\t\tLastSwiftUpdateCheck = 1600;",
        "\t\t\t\tLastUpgradeCheck = 1600;",
        "\t\t\t\tTargetAttributes = {",
        f"\t\t\t\t\t{app_target_id} = {{ CreatedOnToolsVersion = 16.0; }};",
        f"\t\t\t\t\t{test_target_id} = {{ CreatedOnToolsVersion = 16.0; TestTargetID = {app_target_id}; }};",
        "\t\t\t\t};",
        "\t\t\t};",
        f'\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject "ApexG" */;',
        'compatibilityVersion = "Xcode 14.0";',
        "\t\t\tdevelopmentRegion = en;",
        "\t\t\thasScannedForEncodings = 0;",
        "\t\t\tknownRegions = (en, \"zh-Hans\", Base);",
        f"\t\t\tmainGroup = {main_group};",
        f"\t\t\tproductRefGroup = {products_group} /* Products */;",
        '\t\t\tprojectDirPath = "";',
        '\t\t\tprojectRoot = "";',
        "\t\t\ttargets = (",
        f"\t\t\t\t{app_target_id} /* ApexG */,",
        f"\t\t\t\t{test_target_id} /* ApexGTests */,",
        "\t\t\t);",
        "\t\t};",
        "/* End PBXProject section */",
        "",
        "/* Begin PBXResourcesBuildPhase section */",
        f"\t\t{app_resources_phase} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for p in app_resources:
        lines.append(f"\t\t\t\t{build_files[('APP_RES', p)]} /* {p} in Resources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXResourcesBuildPhase section */",
        "",
        "/* Begin PBXSourcesBuildPhase section */",
        f"\t\t{app_sources_phase} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for p in app_sources:
        lines.append(f"\t\t\t\t{build_files[('APP_SRC', p)]} /* {p} in Sources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{test_sources_phase} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for p in test_sources:
        lines.append(f"\t\t\t\t{build_files[('TEST_SRC', p)]} /* {p} in Sources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXSourcesBuildPhase section */",
        "",
        "/* Begin PBXTargetDependency section */",
        f"\t\t{test_dep_id} /* PBXTargetDependency */ = {{",
        "\t\t\tisa = PBXTargetDependency;",
        f"\t\t\ttarget = {app_target_id} /* ApexG */;",
        f"\t\t\ttargetProxy = {app_proxy_id} /* PBXContainerItemProxy */;",
        "\t\t};",
        "/* End PBXTargetDependency section */",
        "",
        "/* Begin XCBuildConfiguration section */",
    ])

    for cid, name, extra in [
        (proj_debug, "Debug", ['ENABLE_TESTABILITY = YES;', 'ONLY_ACTIVE_ARCH = YES;', 'GCC_OPTIMIZATION_LEVEL = 0;', 'SWIFT_OPTIMIZATION_LEVEL = "-Onone";']),
        (proj_release, "Release", ['SWIFT_OPTIMIZATION_LEVEL = "-O";', 'ENABLE_NS_ASSERTIONS = NO;']),
    ]:
        lines.extend([
            f"\t\t{cid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            '\t\t\t\tCLANG_ENABLE_MODULES = YES;',
            '\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;',
            '\t\t\t\tSDKROOT = iphoneos;',
            '\t\t\t\tSWIFT_VERSION = 6.0;',
            '\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";',
            *[f"\t\t\t\t{x}" for x in extra],
            "\t\t\t};",
            f"\t\t\tname = {name};",
            "\t\t};",
        ])

    for cid, name in [(app_debug, "Debug"), (app_release, "Release")]:
        lines.extend([
            f"\t\t{cid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            '\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;',
            '\t\t\t\tCODE_SIGN_STYLE = Automatic;',
            '\t\t\t\tCURRENT_PROJECT_VERSION = 1;',
            '\t\t\t\tINFOPLIST_FILE = ApexG/Info.plist;',
            '\t\t\t\tLD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks");',
            '\t\t\t\tMARKETING_VERSION = 1.0.0;',
            '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.apexg.cockpit;',
            '\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";',
            '\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            '\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;',
            "\t\t\t};",
            f"\t\t\tname = {name};",
            "\t\t};",
        ])

    for cid, name in [(test_debug, "Debug"), (test_release, "Release")]:
        lines.extend([
            f"\t\t{cid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            '\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";',
            '\t\t\t\tCODE_SIGN_STYLE = Automatic;',
            '\t\t\t\tCURRENT_PROJECT_VERSION = 1;',
            '\t\t\t\tGENERATE_INFOPLIST_FILE = YES;',
            '\t\t\t\tMARKETING_VERSION = 1.0.0;',
            '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.apexg.cockpit.tests;',
            '\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";',
            '\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            '\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/ApexG.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/ApexG";',
            "\t\t\t};",
            f"\t\t\tname = {name};",
            "\t\t};",
        ])

    lines.extend([
        "/* End XCBuildConfiguration section */",
        "",
        "/* Begin XCConfigurationList section */",
        f'\t\t{proj_cfg_list} /* Build configuration list for PBXProject "ApexG" */ = {{',
        "\t\t\tisa = XCConfigurationList;",
        f"\t\t\tbuildConfigurations = ({proj_debug}, {proj_release});",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f'\t\t{app_cfg_list} /* Build configuration list for PBXNativeTarget "ApexG" */ = {{',
        "\t\t\tisa = XCConfigurationList;",
        f"\t\t\tbuildConfigurations = ({app_debug}, {app_release});",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f'\t\t{test_cfg_list} /* Build configuration list for PBXNativeTarget "ApexGTests" */ = {{',
        "\t\t\tisa = XCConfigurationList;",
        f"\t\t\tbuildConfigurations = ({test_debug}, {test_release});",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        "/* End XCConfigurationList section */",
        "\t};",
        f"\trootObject = {project_id} /* Project object */;",
        "}",
        "",
    ])

    with open(os.path.join(proj_dir, "project.pbxproj"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "ApexG.app"
               BlueprintName = "ApexG"
               ReferencedContainer = "container:ApexG.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "ApexGTests.xctest"
               BlueprintName = "ApexGTests"
               ReferencedContainer = "container:ApexG.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "ApexG.app"
            BlueprintName = "ApexG"
            ReferencedContainer = "container:ApexG.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""
    with open(os.path.join(scheme_dir, "ApexG.xcscheme"), "w", encoding="utf-8") as f:
        f.write(scheme_xml)

    print("Generated ApexG.xcodeproj and ApexG.xcscheme cleanly")


if __name__ == "__main__":
    main()
