#!/usr/bin/env node
// Generates Apple/StreamTube.xcodeproj (project.pbxproj, workspace data and
// shared schemes) from the files currently on disk. No dependencies required.
//
// Usage from the repository root:
//   node Apple/scripts/generate_xcodeproj.mjs
//   node Apple/scripts/generate_xcodeproj.mjs --check
//
// Run it again whenever a Swift file is added or removed, so the Xcode project
// stays in sync with the folder layout. `--check` exits non-zero when the
// checked-in project differs from what this script would generate (used by CI).

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const appleDir = path.resolve(scriptDir, "..");
const PROJECT_NAME = "StreamTube";
const projectDir = path.join(appleDir, `${PROJECT_NAME}.xcodeproj`);
const checkOnly = process.argv.includes("--check");

// MARK: - Stable identifiers

function makeID(key) {
  return crypto.createHash("sha256").update(key).digest("hex").slice(0, 24).toUpperCase();
}

const ID = {
  project: makeID("project"),
  mainGroup: makeID("group:main"),
  productsGroup: makeID("group:Products"),
  group: (dir) => makeID(`group:${dir}`),
  fileRef: (rel) => makeID(`fileref:${rel}`),
  productRef: (name) => makeID(`product:${name}`),
  buildFile: (target, rel) => makeID(`buildfile:${target}:${rel}`),
  target: (name) => makeID(`target:${name}`),
  phase: (target, phase) => makeID(`phase:${target}:${phase}`),
  config: (scope, name) => makeID(`config:${scope}:${name}`),
  configList: (scope) => makeID(`configlist:${scope}`),
  dependency: (target) => makeID(`dependency:${target}`),
  proxy: (target) => makeID(`proxy:${target}`),
};

// MARK: - File discovery

function walk(dir, prefix = "") {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === ".DS_Store") continue;
    const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walk(full, rel));
    else if (entry.isFile()) out.push(rel);
  }
  return out;
}

function requireFile(rel) {
  const full = path.join(appleDir, rel);
  if (!fs.existsSync(full)) throw new Error(`Missing expected path: ${rel}`);
  return full;
}

const appSwift = walk(path.join(appleDir, "StreamTube"))
  .filter((rel) => rel.endsWith(".swift"))
  .map((rel) => `StreamTube/${rel}`)
  .sort();

const testSwift = walk(path.join(appleDir, "StreamTubeTests"))
  .filter((rel) => rel.endsWith(".swift"))
  .map((rel) => `StreamTubeTests/${rel}`)
  .sort();

const appResources = [
  "StreamTube/Resources/Assets.xcassets",
  "StreamTube/Resources/PrivacyInfo.xcprivacy",
];
for (const rel of appResources) requireFile(rel);

const configFiles = [
  "StreamTube/Resources/Config/Info-iOS.plist",
  "StreamTube/Resources/Config/Info-macOS.plist",
  "StreamTube/Resources/StreamTube-macOS.entitlements",
];
for (const rel of configFiles) requireFile(rel);

if (appSwift.length === 0) throw new Error("No Swift files found under Apple/StreamTube");
if (testSwift.length === 0) throw new Error("No Swift files found under Apple/StreamTubeTests");

// MARK: - Targets

const iosDeployment = "17.0";
const macDeployment = "14.0";

const iOSAppSettings = {
  ASSETCATALOG_COMPILER_APPICON_NAME: "AppIcon",
  CODE_SIGN_STYLE: "Automatic",
  CURRENT_PROJECT_VERSION: "1",
  DEVELOPMENT_TEAM: "",
  ENABLE_PREVIEWS: "YES",
  GENERATE_INFOPLIST_FILE: "NO",
  INFOPLIST_FILE: "StreamTube/Resources/Config/Info-iOS.plist",
  IPHONEOS_DEPLOYMENT_TARGET: iosDeployment,
  LD_RUNPATH_SEARCH_PATHS: ["$(inherited)", "@executable_path/Frameworks"],
  MARKETING_VERSION: "1.0.0",
  PRODUCT_BUNDLE_IDENTIFIER: "com.streamtube.apple",
  PRODUCT_NAME: "StreamTube",
  SDKROOT: "iphoneos",
  SUPPORTED_PLATFORMS: "iphoneos iphonesimulator",
  SUPPORTS_MACCATALYST: "NO",
  SWIFT_EMIT_LOC_STRINGS: "YES",
  TARGETED_DEVICE_FAMILY: "1,2",
};

const macOSAppSettings = {
  ASSETCATALOG_COMPILER_APPICON_NAME: "AppIcon",
  CODE_SIGN_ENTITLEMENTS: "StreamTube/Resources/StreamTube-macOS.entitlements",
  CODE_SIGN_IDENTITY: "-",
  CODE_SIGN_STYLE: "Manual",
  COMBINE_HIDPI_IMAGES: "YES",
  CURRENT_PROJECT_VERSION: "1",
  DEVELOPMENT_TEAM: "",
  ENABLE_HARDENED_RUNTIME: "YES",
  ENABLE_PREVIEWS: "YES",
  GENERATE_INFOPLIST_FILE: "NO",
  INFOPLIST_FILE: "StreamTube/Resources/Config/Info-macOS.plist",
  LD_RUNPATH_SEARCH_PATHS: ["$(inherited)", "@executable_path/../Frameworks"],
  MACOSX_DEPLOYMENT_TARGET: macDeployment,
  MARKETING_VERSION: "1.0.0",
  PRODUCT_BUNDLE_IDENTIFIER: "com.streamtube.apple",
  PRODUCT_NAME: "StreamTube",
  SDKROOT: "macosx",
  SUPPORTED_PLATFORMS: "macosx",
  SWIFT_EMIT_LOC_STRINGS: "YES",
};

const iOSTestSettings = {
  BUNDLE_LOADER: "$(TEST_HOST)",
  CODE_SIGN_STYLE: "Automatic",
  CURRENT_PROJECT_VERSION: "1",
  DEVELOPMENT_TEAM: "",
  GENERATE_INFOPLIST_FILE: "YES",
  IPHONEOS_DEPLOYMENT_TARGET: iosDeployment,
  LD_RUNPATH_SEARCH_PATHS: [
    "$(inherited)",
    "@executable_path/Frameworks",
    "@loader_path/Frameworks",
  ],
  MARKETING_VERSION: "1.0.0",
  PRODUCT_BUNDLE_IDENTIFIER: "com.streamtube.apple.tests",
  PRODUCT_NAME: "$(TARGET_NAME)",
  SDKROOT: "iphoneos",
  SUPPORTED_PLATFORMS: "iphoneos iphonesimulator",
  SWIFT_EMIT_LOC_STRINGS: "NO",
  TARGETED_DEVICE_FAMILY: "1,2",
  TEST_HOST: "$(BUILT_PRODUCTS_DIR)/StreamTube.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/StreamTube",
};

const macOSDataTestSettings = {
  BUNDLE_LOADER: "$(TEST_HOST)",
  CODE_SIGN_IDENTITY: "-",
  CODE_SIGN_STYLE: "Manual",
  CURRENT_PROJECT_VERSION: "1",
  DEVELOPMENT_TEAM: "",
  GENERATE_INFOPLIST_FILE: "YES",
  LD_RUNPATH_SEARCH_PATHS: [
    "$(inherited)",
    "@executable_path/../Frameworks",
    "@loader_path/../Frameworks",
  ],
  MACOSX_DEPLOYMENT_TARGET: macDeployment,
  MARKETING_VERSION: "1.0.0",
  PRODUCT_BUNDLE_IDENTIFIER: "com.streamtube.apple.macos.tests",
  PRODUCT_NAME: "$(TARGET_NAME)",
  SDKROOT: "macosx",
  SUPPORTED_PLATFORMS: "macosx",
  SWIFT_EMIT_LOC_STRINGS: "NO",
  TEST_HOST: "$(BUILT_PRODUCTS_DIR)/StreamTube.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/StreamTube",
};

const targets = [
  {
    name: "StreamTube",
    productName: "StreamTube",
    productFile: "StreamTube.app",
    productType: "com.apple.product-type.application",
    productFileType: "wrapper.application",
    platform: "iOS",
    sources: appSwift,
    resources: appResources,
    settings: iOSAppSettings,
    dependency: null,
  },
  {
    name: "StreamTube-macOS",
    productName: "StreamTube",
    productFile: "StreamTube.app",
    productType: "com.apple.product-type.application",
    productFileType: "wrapper.application",
    platform: "macOS",
    sources: appSwift,
    resources: appResources,
    settings: macOSAppSettings,
    dependency: null,
  },
  {
    name: "StreamTubeTests",
    productName: "StreamTubeTests",
    productFile: "StreamTubeTests.xctest",
    productType: "com.apple.product-type.bundle.unit-test",
    productFileType: "wrapper.cfbundle",
    platform: "iOS",
    sources: testSwift,
    resources: [],
    settings: iOSTestSettings,
    dependency: "StreamTube",
  },
  {
    name: "StreamTube-macOSTests",
    productName: "StreamTube-macOSTests",
    productFile: "StreamTube-macOSTests.xctest",
    productType: "com.apple.product-type.bundle.unit-test",
    productFileType: "wrapper.cfbundle",
    platform: "macOS",
    sources: testSwift,
    resources: [],
    settings: macOSDataTestSettings,
    dependency: "StreamTube-macOS",
  },
];

const schemes = [
  {
    app: "StreamTube",
    test: "StreamTubeTests",
  },
  {
    app: "StreamTube-macOS",
    test: "StreamTube-macOSTests",
  },
];

// MARK: - Build settings

const projectDebug = {
  ALWAYS_SEARCH_USER_PATHS: "NO",
  CLANG_ENABLE_MODULES: "YES",
  CLANG_ENABLE_OBJC_ARC: "YES",
  CLANG_ENABLE_OBJC_WEAK: "YES",
  COPY_PHASE_STRIP: "NO",
  DEBUG_INFORMATION_FORMAT: "dwarf",
  ENABLE_STRICT_OBJC_MSGSEND: "YES",
  ENABLE_TESTABILITY: "YES",
  ENABLE_USER_SCRIPT_SANDBOXING: "YES",
  GCC_C_LANGUAGE_STANDARD: "gnu17",
  GCC_NO_COMMON_BLOCKS: "YES",
  GCC_OPTIMIZATION_LEVEL: "0",
  GCC_PREPROCESSOR_DEFINITIONS: ["DEBUG=1", "$(inherited)"],
  IPHONEOS_DEPLOYMENT_TARGET: iosDeployment,
  LOCALIZATION_PREFERS_STRING_CATALOGS: "YES",
  MACOSX_DEPLOYMENT_TARGET: macDeployment,
  MTL_ENABLE_DEBUG_INFO: "INCLUDE_SOURCE",
  ONLY_ACTIVE_ARCH: "YES",
  SWIFT_ACTIVE_COMPILATION_CONDITIONS: "DEBUG $(inherited)",
  SWIFT_OPTIMIZATION_LEVEL: "-Onone",
  SWIFT_STRICT_CONCURRENCY: "minimal",
  SWIFT_VERSION: "5.0",
};

const projectRelease = {
  ALWAYS_SEARCH_USER_PATHS: "NO",
  CLANG_ENABLE_MODULES: "YES",
  CLANG_ENABLE_OBJC_ARC: "YES",
  CLANG_ENABLE_OBJC_WEAK: "YES",
  COPY_PHASE_STRIP: "NO",
  DEBUG_INFORMATION_FORMAT: "dwarf-with-dsym",
  ENABLE_NS_ASSERTIONS: "NO",
  ENABLE_STRICT_OBJC_MSGSEND: "YES",
  ENABLE_USER_SCRIPT_SANDBOXING: "YES",
  GCC_C_LANGUAGE_STANDARD: "gnu17",
  GCC_NO_COMMON_BLOCKS: "YES",
  IPHONEOS_DEPLOYMENT_TARGET: iosDeployment,
  LOCALIZATION_PREFERS_STRING_CATALOGS: "YES",
  MACOSX_DEPLOYMENT_TARGET: macDeployment,
  MTL_ENABLE_DEBUG_INFO: "NO",
  SWIFT_COMPILATION_MODE: "wholemodule",
  SWIFT_OPTIMIZATION_LEVEL: "-O",
  SWIFT_STRICT_CONCURRENCY: "minimal",
  SWIFT_VERSION: "5.0",
  VALIDATE_PRODUCT: "YES",
};

// MARK: - pbxproj serialization

const UNQUOTED = /^[A-Za-z0-9_/]+$/;

function quote(value) {
  const string = String(value);
  if (string !== "" && UNQUOTED.test(string)) return string;
  return `"${string.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n")}"`;
}

function renderValue(value) {
  if (Array.isArray(value)) {
    const items = value.map((item) => quote(item)).join(", ");
    return items ? `(${items}, )` : "()";
  }
  return quote(value);
}

function renderSettings(settings, indent) {
  const pad = "\t".repeat(indent);
  const lines = [];
  for (const key of Object.keys(settings).sort()) {
    lines.push(`${pad}${quote(key)} = ${renderValue(settings[key])};`);
  }
  return lines;
}

function fileTypeFor(rel) {
  if (rel.endsWith(".swift")) return "sourcecode.swift";
  if (rel.endsWith(".xcassets")) return "folder.assetcatalog";
  if (rel.endsWith(".xcprivacy")) return "text.xml";
  if (rel.endsWith(".entitlements")) return "text.plist.entitlements";
  if (rel.endsWith(".plist")) return "text.plist.xml";
  return "text";
}

function buildPbxproj() {
  const lines = [];
  lines.push("// !$*UTF8*$!");
  lines.push("{");
  lines.push("\tarchiveVersion = 1;");
  lines.push("\tclasses = {");
  lines.push("\t};");
  lines.push("\tobjectVersion = 56;");
  lines.push("\tobjects = {");
  lines.push("");

  // PBXBuildFile
  lines.push("/* Begin PBXBuildFile section */");
  for (const target of targets) {
    for (const rel of [...target.sources, ...target.resources]) {
      const buildID = ID.buildFile(target.name, rel);
      lines.push(
        `\t\t${buildID} /* ${path.basename(rel)} in ${rel.endsWith(".swift") ? "Sources" : "Resources"} */ = {isa = PBXBuildFile; fileRef = ${ID.fileRef(rel)} /* ${path.basename(rel)} */; };`
      );
    }
  }
  lines.push("/* End PBXBuildFile section */");
  lines.push("");

  // PBXContainerItemProxy
  lines.push("/* Begin PBXContainerItemProxy section */");
  for (const target of targets.filter((item) => item.dependency)) {
    lines.push(`\t\t${ID.proxy(target.name)} /* PBXContainerItemProxy */ = {`);
    lines.push("\t\t\tisa = PBXContainerItemProxy;");
    lines.push(`\t\t\tcontainerPortal = ${ID.project} /* Project object */;`);
    lines.push("\t\t\tproxyType = 1;");
    lines.push(`\t\t\tremoteGlobalIDString = ${ID.target(target.dependency)};`);
    lines.push(`\t\t\tremoteInfo = ${quote(target.dependency)};`);
    lines.push("\t\t};");
  }
  lines.push("/* End PBXContainerItemProxy section */");
  lines.push("");

  // PBXFileReference
  const allSourceFiles = [
    ...appSwift,
    ...appResources,
    ...configFiles,
    ...testSwift,
  ];
  lines.push("/* Begin PBXFileReference section */");
  for (const rel of allSourceFiles) {
    lines.push(
      `\t\t${ID.fileRef(rel)} /* ${path.basename(rel)} */ = {isa = PBXFileReference; lastKnownFileType = ${fileTypeFor(rel)}; path = ${quote(path.basename(rel))}; sourceTree = "<group>"; };`
    );
  }
  for (const target of targets) {
    lines.push(
      `\t\t${ID.productRef(target.name)} /* ${target.productFile} */ = {isa = PBXFileReference; explicitFileType = ${target.productFileType}; includeInIndex = 0; path = ${quote(target.productFile)}; sourceTree = BUILT_PRODUCTS_DIR; };`
    );
  }
  lines.push("/* End PBXFileReference section */");
  lines.push("");

  // PBXFrameworksBuildPhase
  lines.push("/* Begin PBXFrameworksBuildPhase section */");
  for (const target of targets) {
    lines.push(`\t\t${ID.phase(target.name, "frameworks")} /* Frameworks */ = {`);
    lines.push("\t\t\tisa = PBXFrameworksBuildPhase;");
    lines.push("\t\t\tbuildActionMask = 2147483647;");
    lines.push("\t\t\tfiles = (");
    lines.push("\t\t\t);");
    lines.push("\t\t\trunOnlyForDeploymentPostprocessing = 0;");
    lines.push("\t\t};");
  }
  lines.push("/* End PBXFrameworksBuildPhase section */");
  lines.push("");

  // PBXGroup
  lines.push("/* Begin PBXGroup section */");

  const groups = new Map(); // dir rel path ("" = main) -> { dirs: Set, files: [] }
  function ensureGroup(dir) {
    if (!groups.has(dir)) groups.set(dir, { dirs: new Set(), files: [] });
    if (dir !== "") {
      const parent = path.posix.dirname(dir);
      const parentDir = parent === "." ? "" : parent;
      ensureGroup(parentDir).dirs.add(dir);
    }
    return groups.get(dir);
  }
  ensureGroup("");
  for (const rel of allSourceFiles) {
    const dir = path.posix.dirname(rel);
    ensureGroup(dir).files.push(rel);
  }

  lines.push(`\t\t${ID.mainGroup} = {`);
  lines.push("\t\t\tisa = PBXGroup;");
  const mainChildren = [...groups.get("").dirs].sort().map((dir) => `${ID.group(dir)} /* ${path.basename(dir)} */`);
  mainChildren.push(`${ID.productsGroup} /* Products */`);
  lines.push("\t\t\tchildren = (");
  for (const child of mainChildren) lines.push(`\t\t\t\t${child},`);
  lines.push("\t\t\t);");
  lines.push("\t\t\tsourceTree = \"<group>\";");
  lines.push("\t\t};");

  lines.push(`\t\t${ID.productsGroup} /* Products */ = {`);
  lines.push("\t\t\tisa = PBXGroup;");
  lines.push("\t\t\tchildren = (");
  for (const target of targets) {
    lines.push(`\t\t\t\t${ID.productRef(target.name)} /* ${target.productFile} */,`);
  }
  lines.push("\t\t\t);");
  lines.push("\t\t\tname = Products;");
  lines.push("\t\t\tsourceTree = \"<group>\";");
  lines.push("\t\t};");

  for (const dir of [...groups.keys()].filter((key) => key !== "").sort()) {
    const group = groups.get(dir);
    lines.push(`\t\t${ID.group(dir)} /* ${path.basename(dir)} */ = {`);
    lines.push("\t\t\tisa = PBXGroup;");
    lines.push("\t\t\tchildren = (");
    for (const childDir of [...group.dirs].sort()) {
      lines.push(`\t\t\t\t${ID.group(childDir)} /* ${path.basename(childDir)} */,`);
    }
    for (const rel of [...group.files].sort()) {
      lines.push(`\t\t\t\t${ID.fileRef(rel)} /* ${path.basename(rel)} */,`);
    }
    lines.push("\t\t\t);");
    lines.push(`\t\t\tpath = ${quote(path.basename(dir))};`);
    lines.push("\t\t\tsourceTree = \"<group>\";");
    lines.push("\t\t};");
  }
  lines.push("/* End PBXGroup section */");
  lines.push("");

  // PBXNativeTarget
  lines.push("/* Begin PBXNativeTarget section */");
  for (const target of targets) {
    lines.push(`\t\t${ID.target(target.name)} /* ${target.name} */ = {`);
    lines.push("\t\t\tisa = PBXNativeTarget;");
    lines.push(`\t\t\tbuildConfigurationList = ${ID.configList(target.name)} /* Build configuration list for PBXNativeTarget "${target.name}" */;`);
    lines.push("\t\t\tbuildPhases = (");
    lines.push(`\t\t\t\t${ID.phase(target.name, "sources")} /* Sources */,`);
    lines.push(`\t\t\t\t${ID.phase(target.name, "frameworks")} /* Frameworks */,`);
    lines.push(`\t\t\t\t${ID.phase(target.name, "resources")} /* Resources */,`);
    lines.push("\t\t\t);");
    lines.push("\t\t\tbuildRules = (");
    lines.push("\t\t\t);");
    lines.push("\t\t\tdependencies = (");
    if (target.dependency) {
      lines.push(`\t\t\t\t${ID.dependency(target.name)} /* PBXTargetDependency */,`);
    }
    lines.push("\t\t\t);");
    lines.push(`\t\t\tname = ${quote(target.name)};`);
    lines.push(`\t\t\tproductName = ${quote(target.productName)};`);
    lines.push(`\t\t\tproductReference = ${ID.productRef(target.name)} /* ${target.productFile} */;`);
    lines.push(`\t\t\tproductType = ${quote(target.productType)};`);
    lines.push("\t\t};");
  }
  lines.push("/* End PBXNativeTarget section */");
  lines.push("");

  // PBXProject
  lines.push("/* Begin PBXProject section */");
  lines.push(`\t\t${ID.project} /* Project object */ = {`);
  lines.push("\t\t\tisa = PBXProject;");
  lines.push("\t\t\tattributes = {");
  lines.push("\t\t\t\tBuildIndependentTargetsInParallel = 1;");
  lines.push("\t\t\t\tLastSwiftUpdateCheck = 1500;");
  lines.push("\t\t\t\tLastUpgradeCheck = 1500;");
  lines.push("\t\t\t\tTargetAttributes = {");
  for (const target of targets) {
    lines.push(`\t\t\t\t\t${ID.target(target.name)} = {`);
    lines.push("\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;");
    if (target.dependency) {
      lines.push(`\t\t\t\t\t\tTestTargetID = ${ID.target(target.dependency)};`);
    }
    lines.push("\t\t\t\t\t};");
  }
  lines.push("\t\t\t\t};");
  lines.push("\t\t\t};");
  lines.push(`\t\t\tbuildConfigurationList = ${ID.configList("project")} /* Build configuration list for PBXProject "${PROJECT_NAME}" */;`);
  lines.push("\t\t\tcompatibilityVersion = \"Xcode 14.0\";");
  lines.push("\t\t\tdevelopmentRegion = en;");
  lines.push("\t\t\thasScannedForEncodings = 0;");
  lines.push("\t\t\tknownRegions = (");
  lines.push("\t\t\t\ten,");
  lines.push("\t\t\t\tBase,");
  lines.push("\t\t\t);");
  lines.push(`\t\t\tmainGroup = ${ID.mainGroup};`);
  lines.push(`\t\t\tproductRefGroup = ${ID.productsGroup} /* Products */;`);
  lines.push("\t\t\tprojectDirPath = \"\";");
  lines.push("\t\t\tprojectRoot = \"\";");
  lines.push("\t\t\ttargets = (");
  for (const target of targets) {
    lines.push(`\t\t\t\t${ID.target(target.name)} /* ${target.name} */,`);
  }
  lines.push("\t\t\t);");
  lines.push("\t\t};");
  lines.push("/* End PBXProject section */");
  lines.push("");

  // PBXResourcesBuildPhase
  lines.push("/* Begin PBXResourcesBuildPhase section */");
  for (const target of targets) {
    lines.push(`\t\t${ID.phase(target.name, "resources")} /* Resources */ = {`);
    lines.push("\t\t\tisa = PBXResourcesBuildPhase;");
    lines.push("\t\t\tbuildActionMask = 2147483647;");
    lines.push("\t\t\tfiles = (");
    for (const rel of target.resources) {
      lines.push(`\t\t\t\t${ID.buildFile(target.name, rel)} /* ${path.basename(rel)} in Resources */,`);
    }
    lines.push("\t\t\t);");
    lines.push("\t\t\trunOnlyForDeploymentPostprocessing = 0;");
    lines.push("\t\t};");
  }
  lines.push("/* End PBXResourcesBuildPhase section */");
  lines.push("");

  // PBXSourcesBuildPhase
  lines.push("/* Begin PBXSourcesBuildPhase section */");
  for (const target of targets) {
    lines.push(`\t\t${ID.phase(target.name, "sources")} /* Sources */ = {`);
    lines.push("\t\t\tisa = PBXSourcesBuildPhase;");
    lines.push("\t\t\tbuildActionMask = 2147483647;");
    lines.push("\t\t\tfiles = (");
    for (const rel of target.sources) {
      lines.push(`\t\t\t\t${ID.buildFile(target.name, rel)} /* ${path.basename(rel)} in Sources */,`);
    }
    lines.push("\t\t\t);");
    lines.push("\t\t\trunOnlyForDeploymentPostprocessing = 0;");
    lines.push("\t\t};");
  }
  lines.push("/* End PBXSourcesBuildPhase section */");
  lines.push("");

  // PBXTargetDependency
  lines.push("/* Begin PBXTargetDependency section */");
  for (const target of targets.filter((item) => item.dependency)) {
    lines.push(`\t\t${ID.dependency(target.name)} /* PBXTargetDependency */ = {`);
    lines.push("\t\t\tisa = PBXTargetDependency;");
    lines.push(`\t\t\ttarget = ${ID.target(target.dependency)} /* ${target.dependency} */;`);
    lines.push(`\t\t\ttargetProxy = ${ID.proxy(target.name)} /* PBXContainerItemProxy */;`);
    lines.push("\t\t};");
  }
  lines.push("/* End PBXTargetDependency section */");
  lines.push("");

  // XCBuildConfiguration
  lines.push("/* Begin XCBuildConfiguration section */");
  for (const [name, settings] of [["Debug", projectDebug], ["Release", projectRelease]]) {
    lines.push(`\t\t${ID.config("project", name)} /* ${name} */ = {`);
    lines.push("\t\t\tisa = XCBuildConfiguration;");
    lines.push("\t\t\tbuildSettings = {");
    lines.push(...renderSettings(settings, 4));
    lines.push("\t\t\t};");
    lines.push(`\t\t\tname = ${name};`);
    lines.push("\t\t};");
  }
  for (const target of targets) {
    for (const name of ["Debug", "Release"]) {
      lines.push(`\t\t${ID.config(target.name, name)} /* ${name} */ = {`);
      lines.push("\t\t\tisa = XCBuildConfiguration;");
      lines.push("\t\t\tbuildSettings = {");
      lines.push(...renderSettings(target.settings, 4));
      lines.push("\t\t\t};");
      lines.push(`\t\t\tname = ${name};`);
      lines.push("\t\t};");
    }
  }
  lines.push("/* End XCBuildConfiguration section */");
  lines.push("");

  // XCConfigurationList
  lines.push("/* Begin XCConfigurationList section */");
  const configLists = [
    { scope: "project", label: `PBXProject "${PROJECT_NAME}"` },
    ...targets.map((target) => ({
      scope: target.name,
      label: `PBXNativeTarget "${target.name}"`,
    })),
  ];
  for (const list of configLists) {
    lines.push(`\t\t${ID.configList(list.scope)} /* Build configuration list for ${list.label} */ = {`);
    lines.push("\t\t\tisa = XCConfigurationList;");
    lines.push("\t\t\tbuildConfigurations = (");
    lines.push(`\t\t\t\t${ID.config(list.scope, "Debug")} /* Debug */,`);
    lines.push(`\t\t\t\t${ID.config(list.scope, "Release")} /* Release */,`);
    lines.push("\t\t\t);");
    lines.push("\t\t\tdefaultConfigurationIsVisible = 0;");
    lines.push("\t\t\tdefaultConfigurationName = Release;");
    lines.push("\t\t};");
  }
  lines.push("/* End XCConfigurationList section */");
  lines.push("");

  lines.push("\t};");
  lines.push(`\trootObject = ${ID.project} /* Project object */;`);
  lines.push("}");
  return lines.join("\n") + "\n";
}

// MARK: - Scheme and workspace

function buildScheme(scheme) {
  const ref = (name, indent) => {
    const target = targets.find((item) => item.name === name);
    const pad = " ".repeat(indent);
    return [
      `${pad}BuildableIdentifier = "primary"`,
      `${pad}BlueprintIdentifier = "${ID.target(target.name)}"`,
      `${pad}BuildableName = "${target.productFile}"`,
      `${pad}BlueprintName = "${target.name}"`,
      `${pad}ReferencedContainer = "container:${PROJECT_NAME}.xcodeproj">`,
    ];
  };
  return `<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1500"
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
${ref(scheme.app, 15).join("\n")}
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
${ref(scheme.test, 15).join("\n")}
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
${ref(scheme.app, 12).join("\n")}
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
${ref(scheme.app, 12).join("\n")}
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
`;
}

const workspaceData = `<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
`;

// MARK: - Write / check

const outputs = new Map();
outputs.set(path.join(projectDir, "project.pbxproj"), buildPbxproj());
outputs.set(
  path.join(projectDir, "project.xcworkspace", "contents.xcworkspacedata"),
  workspaceData
);
for (const scheme of schemes) {
  outputs.set(
    path.join(projectDir, "xcshareddata", "xcschemes", `${scheme.app}.xcscheme`),
    buildScheme(scheme)
  );
}

let drift = 0;
for (const [file, content] of outputs) {
  const current = fs.existsSync(file) ? fs.readFileSync(file, "utf8") : null;
  if (current === content) continue;
  if (checkOnly) {
    console.error(`Out of date: ${path.relative(appleDir, file)}`);
    drift += 1;
  } else {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, content, "utf8");
    console.log(`Wrote ${path.relative(appleDir, file)}`);
  }
}

if (checkOnly) {
  if (drift > 0) {
    console.error("Run `node Apple/scripts/generate_xcodeproj.mjs` and commit the result.");
    process.exit(1);
  }
  console.log("Xcode project is up to date.");
} else {
  const fileCount = appSwift.length + testSwift.length;
  console.log(
    `Generated ${path.relative(appleDir, projectDir)} with ${targets.length} targets and ${fileCount} Swift files.`
  );
}
