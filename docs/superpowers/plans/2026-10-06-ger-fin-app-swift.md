# GerFin Swift App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `ger_fin_app_swift`, a native SwiftUI iOS app matching the Flutter `ger_fin_app` (auth + dashboard), backed by the real Go `ger_fin_api`.

**Architecture:** Plain Xcode project with file-system synchronized folders (no generators, no dependencies). Pure logic (validators, formatters, JSON coding) is unit-tested first; a protocol-based `APIClient` (live URLSession + stub) feeds `@Observable @MainActor` view models; SwiftUI views stay thin. `RootView` swaps Auth/Dashboard on `SessionStore.isAuthenticated`.

**Tech Stack:** Swift 6, SwiftUI, Observation, Synchronization (`Mutex`), URLSession, Security (Keychain), Swift Testing, XCTest (UI only). Xcode 26.2+, iOS 26.0+.

**Spec:** `docs/superpowers/specs/2026-10-06-ger-fin-app-swift-design.md`

## Global Constraints

- Deployment target `IPHONEOS_DEPLOYMENT_TARGET = 26.0`; iPhone only (`TARGETED_DEVICE_FAMILY = 1`); `SWIFT_VERSION = 6.0`.
- No third-party dependencies.
- Bundle id `com.gerfin.app.swift`; tests `com.gerfin.app.swift.tests`; UI tests `com.gerfin.app.swift.uitests`.
- Keychain service `com.gerfin.app.swift`, account `access_token`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- Dev base URL `http://localhost:3000/api/v1`; written in xcconfig as `http:/$()/localhost:3000/api/v1`.
- Every user-facing string comes from `GerFin/Resources/Localizable.xcstrings` (keys `common.*`, `auth.*`, `dashboard.*`, `errors.*`, `validation.*`). Server error messages are shown verbatim.
- Currency: `₫` prefix for VND, 0 decimals; other codes `"<CODE> "` prefix, 2 decimals; `,` grouping; minus sign is `−` (U+2212). Dates `dd/MM/yyyy`.
- Primary colour `#4CAF50`; income `#4CAF50`, expense `#F44336`, savings `#2196F3`, budget `#FF9800`.
- Git: Conventional Commits `type(scope): subject`, imperative, ≤ 72 chars. Every commit message ends with:
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01GyqMSiAfMr5vR79QeJjuRR
  ```
  (Commit snippets below abbreviate this trailer as `<trailer>` — always expand it.)
- Never read `ger_fin_app/.env*` files.

### Shell conventions used in every task

All commands run from `ger_fin/ger_fin_app_swift`. `$DEST` is set once in Task 1 Step 1 and reused:

```bash
export DEST='platform=iOS Simulator,name=iPhone 17,OS=27.0'   # replace with the iOS 26+ simulator found in Task 1
```

Run one suite: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/<SuiteName> -quiet`
Run all unit tests: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests -quiet`
Build only: `xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet`

A "FAIL" expectation for a missing type means a **compile error** naming that type — that counts as the red step.

## Review Focus

1. Email typed with leading/trailing spaces (autofill, paste) → accepted and sent trimmed (Task 2 `acceptsWellFormedEmail` includes `"  test@example.com  "`; Task 8 checks trimmed body).
2. Go timestamps with 6–9 fractional digits or a `+07:00` offset → parsed correctly, never a decoding failure (Task 4 `parsesGoTimestamps`).
3. Expense rows whose `amount` is negative in the API → still rendered `−₫450,000`, never `−−` or `+` (Task 3 `signedCurrencyUsesAbsoluteValue`).
4. Non-JSON error body (proxy 502 HTML) → readable `HTTP` status text, not "unexpected error" or a crash (Task 6 `nonJSONErrorBodyFallsBackToStatusText`).
5. Base URL configured with a trailing slash → no `//` in request paths (Task 6 `toleratesTrailingSlashInBaseURL`).

---

## File map

```
ger_fin_app_swift/
├── GerFin.xcodeproj/project.pbxproj                         Task 1
├── GerFin.xcodeproj/xcshareddata/xcschemes/GerFin.xcscheme  Task 1
├── Config/{Dev,Prod}.xcconfig, Info.plist, Info-Dev.plist   Task 1
├── GerFin/
│   ├── App/GerFinApp.swift                                  Task 1 (placeholder) → Task 12
│   ├── App/AppEnvironment.swift                             Task 7
│   ├── App/RootView.swift                                   Task 12
│   ├── Core/Utils/{FieldError,Validators,PersonName}.swift  Task 2
│   ├── Core/Utils/{Formatters,CategoryIcon}.swift           Task 3
│   ├── Core/Network/{APIError,JSONCoding,ErrorBody,Endpoint,Endpoints}.swift  Task 4
│   ├── Core/Network/{APIClient,LiveAPIClient}.swift         Task 6
│   ├── Core/Network/StubAPIClient.swift                     Task 7
│   ├── Core/Storage/{TokenStore,KeychainTokenStore,InMemoryTokenStore}.swift  Task 5
│   ├── Core/Theme/{AppColors,CardStyle,PrimaryButtonStyle}.swift  Task 9
│   ├── Shared/Models/{AuthModels,ReportModels,BudgetModels,TransactionModels}.swift  Task 4
│   ├── Shared/Session/SessionStore.swift                    Task 5
│   ├── Shared/Views/{FormField,SubmitButton,ErrorBanner}.swift  Task 9
│   ├── Shared/Views/InlineErrorView.swift                   Task 11
│   ├── Features/Auth/AuthViewModel.swift                    Task 8
│   ├── Features/Auth/{AuthView,LoginForm,SignUpForm}.swift  Task 9
│   ├── Features/Dashboard/{LoadState,DashboardViewModel}.swift  Task 10
│   ├── Features/Dashboard/{DashboardView,BalanceCard,MonthSummaryCard,QuickActionsCard,RecentTransactionsCard,TransactionRow}.swift  Task 11
│   └── Resources/{Localizable.xcstrings,Assets.xcassets}    Task 1
├── GerFinTests/…                                            per task
├── GerFinUITests/{LaunchTests,LoginFlowTests}.swift         Task 1, Task 12
├── CLAUDE.md, README.md                                     Task 12
```

---

### Task 1: Xcode project scaffold, config, resources

**Files:**
- Create: `GerFin.xcodeproj/project.pbxproj`, `GerFin.xcodeproj/xcshareddata/xcschemes/GerFin.xcscheme`
- Create: `Config/Dev.xcconfig`, `Config/Prod.xcconfig`, `Config/Info.plist`, `Config/Info-Dev.plist`
- Create: `GerFin/App/GerFinApp.swift` (placeholder)
- Create: `GerFin/Resources/Localizable.xcstrings`, `GerFin/Resources/Assets.xcassets/Contents.json`, `GerFin/Resources/Assets.xcassets/AppIcon.appiconset/{Contents.json,AppIcon.png}`
- Test: `GerFinTests/InfoPlistTests.swift`, `GerFinUITests/LaunchTests.swift`

**Interfaces:**
- Produces: targets `GerFin`, `GerFinTests` (hosted in app, Swift Testing), `GerFinUITests`; shared scheme `GerFin`; Info.plist key `APIBaseURL`; all localization keys used by later tasks.

- [ ] **Step 1: Pick a simulator**

Run: `xcrun simctl list devices available | grep -A20 -E -- '-- iOS 2[6-9]' | grep iPhone`
Pick an iPhone from an iOS 26-or-newer runtime (the installed toolchain is Xcode 27 with the iOS 27 simulator) and `export DEST='platform=iOS Simulator,name=<that name>,OS=<that version>'`. If no iOS 26+ runtime is listed, stop and report it — do not download runtimes yourself.

- [ ] **Step 2: Write `Config/Dev.xcconfig`**

```
// Debug configuration
API_BASE_URL = http:/$()/localhost:3000/api/v1
INFOPLIST_FILE = Config/Info-Dev.plist
```

- [ ] **Step 3: Write `Config/Prod.xcconfig`**

```
// Release configuration — replace the host before shipping
API_BASE_URL = https:/$()/CHANGE-ME.invalid/api/v1
INFOPLIST_FILE = Config/Info.plist
```

- [ ] **Step 4: Write `Config/Info.plist`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>APIBaseURL</key>
	<string>$(API_BASE_URL)</string>
</dict>
</plist>
```

- [ ] **Step 5: Write `Config/Info-Dev.plist`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>APIBaseURL</key>
	<string>$(API_BASE_URL)</string>
	<key>NSAppTransportSecurity</key>
	<dict>
		<key>NSAllowsLocalNetworking</key>
		<true/>
	</dict>
</dict>
</plist>
```

- [ ] **Step 6: Write `GerFin.xcodeproj/project.pbxproj`**

```
// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 77;
	objects = {

/* Begin PBXContainerItemProxy section */
		0A0000000000000000000050 = {
			isa = PBXContainerItemProxy;
			containerPortal = 0A0000000000000000000001;
			proxyType = 1;
			remoteGlobalIDString = 0A0000000000000000000030;
			remoteInfo = GerFin;
		};
		0A0000000000000000000051 = {
			isa = PBXContainerItemProxy;
			containerPortal = 0A0000000000000000000001;
			proxyType = 1;
			remoteGlobalIDString = 0A0000000000000000000030;
			remoteInfo = GerFin;
		};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
		0A0000000000000000000010 = {isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = Dev.xcconfig; sourceTree = "<group>"; };
		0A0000000000000000000011 = {isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = Prod.xcconfig; sourceTree = "<group>"; };
		0A0000000000000000000012 = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };
		0A0000000000000000000013 = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Info-Dev.plist"; sourceTree = "<group>"; };
		0A0000000000000000000020 = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = GerFin.app; sourceTree = BUILT_PRODUCTS_DIR; };
		0A0000000000000000000021 = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = GerFinTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };
		0A0000000000000000000022 = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = GerFinUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		0A0000000000000000000005 = {isa = PBXFileSystemSynchronizedRootGroup; path = GerFin; sourceTree = "<group>"; };
		0A0000000000000000000006 = {isa = PBXFileSystemSynchronizedRootGroup; path = GerFinTests; sourceTree = "<group>"; };
		0A0000000000000000000007 = {isa = PBXFileSystemSynchronizedRootGroup; path = GerFinUITests; sourceTree = "<group>"; };
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		0A0000000000000000000041 = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000044 = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000047 = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		0A0000000000000000000002 = {
			isa = PBXGroup;
			children = (
				0A0000000000000000000004,
				0A0000000000000000000005,
				0A0000000000000000000006,
				0A0000000000000000000007,
				0A0000000000000000000003,
			);
			sourceTree = "<group>";
		};
		0A0000000000000000000003 = {
			isa = PBXGroup;
			children = (
				0A0000000000000000000020,
				0A0000000000000000000021,
				0A0000000000000000000022,
			);
			name = Products;
			sourceTree = "<group>";
		};
		0A0000000000000000000004 = {
			isa = PBXGroup;
			children = (
				0A0000000000000000000010,
				0A0000000000000000000011,
				0A0000000000000000000012,
				0A0000000000000000000013,
			);
			path = Config;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		0A0000000000000000000030 = {
			isa = PBXNativeTarget;
			buildConfigurationList = 0A0000000000000000000061;
			buildPhases = (
				0A0000000000000000000040,
				0A0000000000000000000041,
				0A0000000000000000000042,
			);
			buildRules = ();
			dependencies = ();
			fileSystemSynchronizedGroups = (
				0A0000000000000000000005,
			);
			name = GerFin;
			packageProductDependencies = ();
			productName = GerFin;
			productReference = 0A0000000000000000000020;
			productType = "com.apple.product-type.application";
		};
		0A0000000000000000000031 = {
			isa = PBXNativeTarget;
			buildConfigurationList = 0A0000000000000000000062;
			buildPhases = (
				0A0000000000000000000043,
				0A0000000000000000000044,
				0A0000000000000000000045,
			);
			buildRules = ();
			dependencies = (
				0A0000000000000000000052,
			);
			fileSystemSynchronizedGroups = (
				0A0000000000000000000006,
			);
			name = GerFinTests;
			packageProductDependencies = ();
			productName = GerFinTests;
			productReference = 0A0000000000000000000021;
			productType = "com.apple.product-type.bundle.unit-test";
		};
		0A0000000000000000000032 = {
			isa = PBXNativeTarget;
			buildConfigurationList = 0A0000000000000000000063;
			buildPhases = (
				0A0000000000000000000046,
				0A0000000000000000000047,
				0A0000000000000000000048,
			);
			buildRules = ();
			dependencies = (
				0A0000000000000000000053,
			);
			fileSystemSynchronizedGroups = (
				0A0000000000000000000007,
			);
			name = GerFinUITests;
			packageProductDependencies = ();
			productName = GerFinUITests;
			productReference = 0A0000000000000000000022;
			productType = "com.apple.product-type.bundle.ui-testing";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		0A0000000000000000000001 = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2620;
				LastUpgradeCheck = 2620;
				TargetAttributes = {
					0A0000000000000000000030 = {
						CreatedOnToolsVersion = 26.2;
					};
					0A0000000000000000000031 = {
						CreatedOnToolsVersion = 26.2;
						TestTargetID = 0A0000000000000000000030;
					};
					0A0000000000000000000032 = {
						CreatedOnToolsVersion = 26.2;
						TestTargetID = 0A0000000000000000000030;
					};
				};
			};
			buildConfigurationList = 0A0000000000000000000060;
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = 0A0000000000000000000002;
			minimizedProjectReferenceProxies = 1;
			preferredProjectObjectVersion = 77;
			productRefGroup = 0A0000000000000000000003;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				0A0000000000000000000030,
				0A0000000000000000000031,
				0A0000000000000000000032,
			);
		};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		0A0000000000000000000042 = {isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000045 = {isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000048 = {isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		0A0000000000000000000040 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000043 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
		0A0000000000000000000046 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		0A0000000000000000000052 = {
			isa = PBXTargetDependency;
			target = 0A0000000000000000000030;
			targetProxy = 0A0000000000000000000050;
		};
		0A0000000000000000000053 = {
			isa = PBXTargetDependency;
			target = 0A0000000000000000000030;
			targetProxy = 0A0000000000000000000051;
		};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		0A0000000000000000000070 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				IPHONEOS_DEPLOYMENT_TARGET = 26.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
			};
			name = Debug;
		};
		0A0000000000000000000071 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 26.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = NO;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				VALIDATE_PRODUCT = YES;
			};
			name = Release;
		};
		0A0000000000000000000072 = {
			isa = XCBuildConfiguration;
			baseConfigurationReference = 0A0000000000000000000010;
			buildSettings = {
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = GerFin;
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
			};
			name = Debug;
		};
		0A0000000000000000000073 = {
			isa = XCBuildConfiguration;
			baseConfigurationReference = 0A0000000000000000000011;
			buildSettings = {
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = GerFin;
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
			};
			name = Release;
		};
		0A0000000000000000000074 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/GerFin.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/GerFin";
			};
			name = Debug;
		};
		0A0000000000000000000075 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/GerFin.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/GerFin";
			};
			name = Release;
		};
		0A0000000000000000000076 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift.uitests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_TARGET_NAME = GerFin;
			};
			name = Debug;
		};
		0A0000000000000000000077 = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.gerfin.app.swift.uitests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_TARGET_NAME = GerFin;
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		0A0000000000000000000060 = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0A0000000000000000000070,
				0A0000000000000000000071,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		0A0000000000000000000061 = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0A0000000000000000000072,
				0A0000000000000000000073,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		0A0000000000000000000062 = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0A0000000000000000000074,
				0A0000000000000000000075,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		0A0000000000000000000063 = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0A0000000000000000000076,
				0A0000000000000000000077,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */
	};
	rootObject = 0A0000000000000000000001;
}
```

- [ ] **Step 7: Write `GerFin.xcodeproj/xcshareddata/xcschemes/GerFin.xcscheme`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2620"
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
               BlueprintIdentifier = "0A0000000000000000000030"
               BuildableName = "GerFin.app"
               BlueprintName = "GerFin"
               ReferencedContainer = "container:GerFin.xcodeproj">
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
            skipped = "NO"
            parallelizable = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "0A0000000000000000000031"
               BuildableName = "GerFinTests.xctest"
               BlueprintName = "GerFinTests"
               ReferencedContainer = "container:GerFin.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO"
            parallelizable = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "0A0000000000000000000032"
               BuildableName = "GerFinUITests.xctest"
               BlueprintName = "GerFinUITests"
               ReferencedContainer = "container:GerFin.xcodeproj">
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
            BlueprintIdentifier = "0A0000000000000000000030"
            BuildableName = "GerFin.app"
            BlueprintName = "GerFin"
            ReferencedContainer = "container:GerFin.xcodeproj">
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
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "0A0000000000000000000030"
            BuildableName = "GerFin.app"
            BlueprintName = "GerFin"
            ReferencedContainer = "container:GerFin.xcodeproj">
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
```

- [ ] **Step 8: Write the asset catalog**

`GerFin/Resources/Assets.xcassets/Contents.json`:
```json
{ "info" : { "author" : "xcode", "version" : 1 } }
```

`GerFin/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json`:
```json
{
  "images" : [
    { "filename" : "AppIcon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
```

Copy the Flutter icon:
```bash
cp ../ger_fin_app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png GerFin/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

- [ ] **Step 9: Write `GerFin/Resources/Localizable.xcstrings`** (every key used by the app)

```json
{
  "sourceLanguage" : "en",
  "version" : "1.0",
  "strings" : {
    "common.appTitle" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "GerFin" } } } },
    "common.subtitle" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Personal Finance Management" } } } },
    "common.email" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Email" } } } },
    "common.password" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Password" } } } },
    "common.retry" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Retry" } } } },
    "common.dismiss" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Dismiss" } } } },
    "auth.mode" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Mode" } } } },
    "auth.login" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Login" } } } },
    "auth.signUp" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Sign Up" } } } },
    "auth.logout" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Logout" } } } },
    "auth.fullName" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Full Name" } } } },
    "auth.confirmPassword" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Confirm Password" } } } },
    "auth.forgotPassword" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Forgot Password?" } } } },
    "auth.showPassword" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Show password" } } } },
    "auth.hidePassword" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Hide password" } } } },
    "validation.emailRequired" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Please enter your email" } } } },
    "validation.emailInvalid" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Please enter a valid email" } } } },
    "validation.passwordRequired" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Please enter your password" } } } },
    "validation.passwordTooShort" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Password must be at least 6 characters" } } } },
    "validation.confirmPasswordRequired" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Please confirm your password" } } } },
    "validation.passwordsDoNotMatch" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Passwords do not match" } } } },
    "validation.fullNameRequired" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Please enter your full name" } } } },
    "errors.invalidCredentials" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Invalid email or password" } } } },
    "errors.timeout" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Connection timeout. Please check your internet connection." } } } },
    "errors.connection" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Connection error. Please check your internet connection." } } } },
    "errors.unexpected" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "An unexpected error occurred" } } } },
    "dashboard.title" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Dashboard" } } } },
    "dashboard.welcome" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Welcome back!" } } } },
    "dashboard.overview" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Here's your financial overview" } } } },
    "dashboard.totalBalance" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Total Balance" } } } },
    "dashboard.thisMonthChange %@" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "This month: %@" } } } },
    "dashboard.thisMonth" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "This Month" } } } },
    "dashboard.income" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Income" } } } },
    "dashboard.expenses" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Expenses" } } } },
    "dashboard.savings" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Savings" } } } },
    "dashboard.budgetLeft" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Budget Left" } } } },
    "dashboard.quickActions" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Quick Actions" } } } },
    "dashboard.addIncome" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Add Income" } } } },
    "dashboard.addExpense" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Add Expense" } } } },
    "dashboard.transfer" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Transfer" } } } },
    "dashboard.viewReports" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "View Reports" } } } },
    "dashboard.recentTransactions" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Recent Transactions" } } } },
    "dashboard.viewAll" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "View All" } } } },
    "dashboard.noTransactions" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "No transactions this month" } } } },
    "dashboard.notifications" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Notifications" } } } },
    "dashboard.account" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Account" } } } },
    "dashboard.add" : { "extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "state" : "translated", "value" : "Add" } } } }
  }
}
```

- [ ] **Step 10: Write placeholder `GerFin/App/GerFinApp.swift`**

```swift
import SwiftUI

@main
struct GerFinApp: App {
    var body: some Scene {
        WindowGroup {
            Text("common.appTitle")
        }
    }
}
```

- [ ] **Step 11: Write the failing tests**

`GerFinTests/InfoPlistTests.swift`:
```swift
import Foundation
import Testing

struct InfoPlistTests {
    @Test func debugBuildPointsAtLocalAPI() {
        let value = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        #expect(value == "http://localhost:3000/api/v1")
    }

    @Test func debugBuildAllowsLocalNetworkingOnly() {
        let ats = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        #expect(ats?["NSAllowsLocalNetworking"] as? Bool == true)
        #expect(ats?["NSAllowsArbitraryLoads"] == nil)
    }

    @Test func appTitleIsLocalized() {
        #expect(String(localized: "common.appTitle") == "GerFin")
    }
}
```

`GerFinUITests/LaunchTests.swift`:
```swift
import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunchesAndShowsTitle() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI"]
        app.launch()
        XCTAssertTrue(app.staticTexts["GerFin"].waitForExistence(timeout: 10))
    }
}
```

- [ ] **Step 12: Run all tests**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet`
Expected: `** TEST SUCCEEDED **`; 3 Swift Testing tests + 1 UI test pass. If `debugBuildPointsAtLocalAPI` shows `http:` only, the `$()` trick in `Dev.xcconfig` was lost — fix it. If the project fails to open, run `plutil -lint GerFin.xcodeproj/project.pbxproj` and fix the syntax.

- [ ] **Step 13: Commit**

```bash
git add -A
git commit -m "build: scaffold Xcode project with config and resources" -m "<trailer>"
```

---

### Task 2: Validators and name splitting

**Files:**
- Create: `GerFin/Core/Utils/FieldError.swift`, `GerFin/Core/Utils/Validators.swift`, `GerFin/Core/Utils/PersonName.swift`
- Test: `GerFinTests/ValidatorsTests.swift`, `GerFinTests/PersonNameTests.swift`

**Interfaces:**
- Produces:
  - `enum FieldError: Equatable, Sendable, CaseIterable { case emailRequired, emailInvalid, passwordRequired, passwordTooShort, confirmPasswordRequired, passwordsDoNotMatch, fullNameRequired; var message: LocalizedStringResource }`
  - `enum Validators { static let minPasswordLength: Int; static func email(_:) -> FieldError?; static func loginPassword(_:) -> FieldError?; static func newPassword(_:) -> FieldError?; static func confirmPassword(_ confirmation: String, matching password: String) -> FieldError?; static func fullName(_:) -> FieldError? }`
  - `struct PersonName: Equatable, Sendable { let firstName: String; let lastName: String?; init(fullName: String) }`

- [ ] **Step 1: Write the failing tests**

`GerFinTests/ValidatorsTests.swift`:
```swift
import Testing
@testable import GerFin

struct ValidatorsTests {
    @Test(arguments: ["", "   "])
    func requiresEmail(_ email: String) {
        #expect(Validators.email(email) == .emailRequired)
    }

    @Test(arguments: ["invalid-email", "invalid@", "@invalid.com", "invalid..email@test.com", "invalid email@test.com"])
    func rejectsMalformedEmail(_ email: String) {
        #expect(Validators.email(email) == .emailInvalid)
    }

    @Test(arguments: ["test@example.com", "user.name@domain.co.uk", "test123@gmail.com", "user+tag@test-domain.org", "  test@example.com  "])
    func acceptsWellFormedEmail(_ email: String) {
        #expect(Validators.email(email) == nil)
    }

    @Test func loginPasswordOnlyRequiresSomething() {
        #expect(Validators.loginPassword("") == .passwordRequired)
        #expect(Validators.loginPassword("1") == nil)
    }

    @Test func newPasswordNeedsSixCharacters() {
        #expect(Validators.newPassword("") == .passwordRequired)
        #expect(Validators.newPassword("12345") == .passwordTooShort)
        #expect(Validators.newPassword("123456") == nil)
    }

    @Test func confirmPasswordMustMatch() {
        #expect(Validators.confirmPassword("", matching: "password") == .confirmPasswordRequired)
        #expect(Validators.confirmPassword("password2", matching: "password1") == .passwordsDoNotMatch)
        #expect(Validators.confirmPassword("password", matching: "password") == nil)
    }

    @Test(arguments: ["", "   "])
    func requiresFullName(_ name: String) {
        #expect(Validators.fullName(name) == .fullNameRequired)
    }

    @Test func acceptsFullName() {
        #expect(Validators.fullName("Nguyen Van A") == nil)
    }

    @Test(arguments: FieldError.allCases)
    func everyErrorHasALocalizedMessage(_ error: FieldError) {
        #expect(String(localized: error.message) != error.message.key)
    }
}
```

`GerFinTests/PersonNameTests.swift`:
```swift
import Testing
@testable import GerFin

struct PersonNameTests {
    @Test func singleWordHasNoLastName() {
        #expect(PersonName(fullName: "Hoai") == PersonName(firstName: "Hoai", lastName: nil))
    }

    @Test func splitsOnFirstSpace() {
        #expect(PersonName(fullName: "Nguyen Van A") == PersonName(firstName: "Nguyen", lastName: "Van A"))
    }

    @Test func trimsOuterAndGapWhitespace() {
        #expect(PersonName(fullName: "  Nguyen   Van  A  ") == PersonName(firstName: "Nguyen", lastName: "Van  A"))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/ValidatorsTests -only-testing:GerFinTests/PersonNameTests -quiet`
Expected: FAIL — compile errors `cannot find 'Validators' in scope`, `cannot find 'PersonName' in scope`.

- [ ] **Step 3: Implement `GerFin/Core/Utils/FieldError.swift`**

```swift
import Foundation

enum FieldError: Equatable, Sendable, CaseIterable {
    case emailRequired
    case emailInvalid
    case passwordRequired
    case passwordTooShort
    case confirmPasswordRequired
    case passwordsDoNotMatch
    case fullNameRequired

    var message: LocalizedStringResource {
        switch self {
        case .emailRequired: "validation.emailRequired"
        case .emailInvalid: "validation.emailInvalid"
        case .passwordRequired: "validation.passwordRequired"
        case .passwordTooShort: "validation.passwordTooShort"
        case .confirmPasswordRequired: "validation.confirmPasswordRequired"
        case .passwordsDoNotMatch: "validation.passwordsDoNotMatch"
        case .fullNameRequired: "validation.fullNameRequired"
        }
    }
}
```

- [ ] **Step 4: Implement `GerFin/Core/Utils/Validators.swift`**

```swift
import Foundation

enum Validators {
    static let minPasswordLength = 6

    static func email(_ value: String) -> FieldError? {
        let email = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if email.isEmpty { return .emailRequired }
        if email.contains("..") { return .emailInvalid }
        let pattern = /[a-zA-Z0-9._+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/
        return email.wholeMatch(of: pattern) == nil ? .emailInvalid : nil
    }

    static func loginPassword(_ value: String) -> FieldError? {
        value.isEmpty ? .passwordRequired : nil
    }

    static func newPassword(_ value: String) -> FieldError? {
        if value.isEmpty { return .passwordRequired }
        return value.count < minPasswordLength ? .passwordTooShort : nil
    }

    static func confirmPassword(_ confirmation: String, matching password: String) -> FieldError? {
        if confirmation.isEmpty { return .confirmPasswordRequired }
        return confirmation == password ? nil : .passwordsDoNotMatch
    }

    static func fullName(_ value: String) -> FieldError? {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .fullNameRequired : nil
    }
}
```

- [ ] **Step 5: Implement `GerFin/Core/Utils/PersonName.swift`**

```swift
import Foundation

struct PersonName: Equatable, Sendable {
    let firstName: String
    let lastName: String?

    init(firstName: String, lastName: String?) {
        self.firstName = firstName
        self.lastName = lastName
    }

    /// Splits on the first whitespace run: "Nguyen Van A" → ("Nguyen", "Van A").
    init(fullName: String) {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let gap = trimmed.firstIndex(where: \.isWhitespace) else {
            self.init(firstName: trimmed, lastName: nil)
            return
        }
        let rest = trimmed[gap...].trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(firstName: String(trimmed[..<gap]), lastName: rest.isEmpty ? nil : rest)
    }
}
```

- [ ] **Step 6: Run tests to verify they pass**

Run: same command as Step 2. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(auth): add form validators and full-name splitting" -m "<trailer>"
```

---

### Task 3: Currency/date formatting and category icons

**Files:**
- Create: `GerFin/Core/Utils/Formatters.swift`, `GerFin/Core/Utils/CategoryIcon.swift`
- Test: `GerFinTests/FormattersTests.swift`, `GerFinTests/CategoryIconTests.swift`

**Interfaces:**
- Produces:
  - `enum Formatters { static func currency(_ amount: Double, code: String) -> String; static func signedCurrency(_ amount: Double, code: String, positive: Bool) -> String; static func date(_ date: Date, timeZone: TimeZone = .current) -> String }`
  - `enum CategoryIcon { static let fallback: String; static func symbol(for categoryName: String?) -> String }`

- [ ] **Step 1: Write the failing tests**

`GerFinTests/FormattersTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct FormattersTests {
    @Test func formatsVND() {
        #expect(Formatters.currency(25_430_000, code: "VND") == "₫25,430,000")
        #expect(Formatters.currency(0, code: "VND") == "₫0")
        #expect(Formatters.currency(1_234.6, code: "vnd") == "₫1,235")
    }

    @Test func formatsOtherCurrenciesWithCodeAndDecimals() {
        #expect(Formatters.currency(1_200.5, code: "USD") == "USD 1,200.50")
    }

    @Test func negativeAmountsUseMinusSign() {
        #expect(Formatters.currency(-500_000, code: "VND") == "\u{2212}₫500,000")
    }

    @Test func signedCurrencyUsesAbsoluteValue() {
        #expect(Formatters.signedCurrency(450_000, code: "VND", positive: false) == "\u{2212}₫450,000")
        #expect(Formatters.signedCurrency(-450_000, code: "VND", positive: false) == "\u{2212}₫450,000")
        #expect(Formatters.signedCurrency(-8_500_000, code: "VND", positive: true) == "+₫8,500,000")
    }

    @Test func formatsDateInGivenTimeZone() throws {
        let date = Date(timeIntervalSince1970: 1_705_276_800) // 2024-01-15T00:00:00Z
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "UTC"))) == "15/01/2024")
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "Asia/Ho_Chi_Minh"))) == "15/01/2024")
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "America/New_York"))) == "14/01/2024")
    }
}
```

`GerFinTests/CategoryIconTests.swift`:
```swift
import Testing
@testable import GerFin

struct CategoryIconTests {
    @Test(arguments: [
        ("Salary", "briefcase.fill"),
        ("Freelance Project", "laptopcomputer"),
        ("Coffee Shop", "cup.and.saucer.fill"),
        ("Food & Dining", "cart.fill"),
        ("Utilities", "bolt.fill"),
        ("Transport", "car.fill"),
        ("Rent", "house.fill"),
        ("Healthcare", "cross.case.fill"),
        ("Shopping", "bag.fill"),
        ("Entertainment", "film.fill"),
    ])
    func matchesKeywords(name: String, symbol: String) {
        #expect(CategoryIcon.symbol(for: name) == symbol)
    }

    @Test func fallsBackForUnknownOrMissing() {
        #expect(CategoryIcon.symbol(for: "Misc") == CategoryIcon.fallback)
        #expect(CategoryIcon.symbol(for: nil) == CategoryIcon.fallback)
        #expect(CategoryIcon.symbol(for: "") == CategoryIcon.fallback)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/FormattersTests -only-testing:GerFinTests/CategoryIconTests -quiet`
Expected: FAIL — `cannot find 'Formatters' in scope`, `cannot find 'CategoryIcon' in scope`.

- [ ] **Step 3: Implement `GerFin/Core/Utils/Formatters.swift`**

```swift
import Foundation

enum Formatters {
    private static let minus = "\u{2212}"
    private static let locale = Locale(identifier: "en_US")

    static func currency(_ amount: Double, code: String) -> String {
        (amount < 0 ? minus : "") + unsignedCurrency(abs(amount), code: code)
    }

    /// Formats `abs(amount)` with an explicit `+` or `−`, so the sign always comes from `positive`.
    static func signedCurrency(_ amount: Double, code: String, positive: Bool) -> String {
        (positive ? "+" : minus) + unsignedCurrency(abs(amount), code: code)
    }

    static func date(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        return String(format: "%02d/%02d/%04d", parts.day ?? 0, parts.month ?? 0, parts.year ?? 0)
    }

    private static func unsignedCurrency(_ amount: Double, code: String) -> String {
        let upper = code.uppercased()
        let isVND = upper == "VND"
        let number = amount.formatted(
            .number.locale(locale).grouping(.automatic).precision(.fractionLength(isVND ? 0 : 2))
        )
        return isVND ? "₫" + number : "\(upper) \(number)"
    }
}
```

- [ ] **Step 4: Implement `GerFin/Core/Utils/CategoryIcon.swift`**

```swift
import Foundation

enum CategoryIcon {
    static let fallback = "creditcard.fill"

    // Order matters: the first rule whose keyword appears in the name wins.
    private static let rules: [(keywords: [String], symbol: String)] = [
        (["salary", "wage", "bonus", "work"], "briefcase.fill"),
        (["freelance"], "laptopcomputer"),
        (["coffee", "cafe"], "cup.and.saucer.fill"),
        (["food", "dining", "grocer", "restaurant"], "cart.fill"),
        (["electric", "utilit", "water", "internet", "bill"], "bolt.fill"),
        (["transport", "fuel", "taxi", "car"], "car.fill"),
        (["rent", "home", "house"], "house.fill"),
        (["health", "medical", "pharma"], "cross.case.fill"),
        (["shop", "cloth"], "bag.fill"),
        (["entertain", "movie", "game"], "film.fill"),
    ]

    static func symbol(for categoryName: String?) -> String {
        guard let name = categoryName?.lowercased(), !name.isEmpty else { return fallback }
        return rules.first { rule in rule.keywords.contains { name.contains($0) } }?.symbol ?? fallback
    }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(dashboard): add currency/date formatters and category icons" -m "<trailer>"
```

---

### Task 4: API models, endpoints, errors and JSON coding

**Files:**
- Create: `GerFin/Core/Network/APIError.swift`, `GerFin/Core/Network/JSONCoding.swift`, `GerFin/Core/Network/ErrorBody.swift`, `GerFin/Core/Network/Endpoint.swift`, `GerFin/Core/Network/Endpoints.swift`
- Create: `GerFin/Shared/Models/AuthModels.swift`, `ReportModels.swift`, `BudgetModels.swift`, `TransactionModels.swift`
- Test: `GerFinTests/JSONCodingTests.swift`, `GerFinTests/ModelDecodingTests.swift`, `GerFinTests/EndpointsTests.swift`, `GerFinTests/APIErrorTests.swift`

**Interfaces:**
- Consumes: `PersonName` (Task 2).
- Produces:
  - `enum APIError: Error, Equatable, Sendable { case unauthorized; case server(status: Int, message: String); case network(URLError.Code); case decoding(String); case invalidResponse; var userMessage: String }`
  - `enum JSONCoding { static func makeDecoder() -> JSONDecoder; static func makeEncoder() -> JSONEncoder; static func parseDate(_:) -> Date? }`
  - `struct ErrorBody: Decodable, Sendable { let message: String }`
  - `enum HTTPMethod: String, Sendable { case get = "GET", post = "POST" }`
  - `struct Endpoint<Response: Decodable & Sendable>: Sendable { let method: HTTPMethod; let path: String; var queryItems: [URLQueryItem] = []; var body: Data? = nil; var requiresAuth = true }`
  - `enum Endpoints { login(email:password:) -> Endpoint<LoginResponse>; register(email:password:name:) -> Endpoint<RegisteredUser>; netWorth() -> Endpoint<NetWorth>; cashFlow() -> Endpoint<CashFlow>; budgets() -> Endpoint<[Budget]>; budget(id:) -> Endpoint<BudgetDetail>; monthTransactions() -> Endpoint<[Transaction]> }`
  - Models: `LoginRequest`, `LoginResponse { accessToken }`, `RegisterRequest`, `RegisteredUser { id, email }`, `NetWorth { total, baseCurrency }`, `CashFlowSummary { income, expense, net }`, `CashFlow { actual }`, `Budget { id, categoryId, periodType, isActive; isOverallMonthly }`, `BudgetProgress { remaining }`, `BudgetDetail { currency, progress }`, `TransactionType { income, expense }`, `Transaction { id, type, amount, description, transactionDate, category: Category?, account: Account?, baseCurrency; currency; isIncome }` with nested `Transaction.Category { name }`, `Transaction.Account { currency }`. All `Equatable, Sendable`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/JSONCodingTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct JSONCodingTests {
    private static let tenThirtyUTC: TimeInterval = 1_705_314_600 // 2024-01-15T10:30:00Z

    @Test(arguments: [
        ("2024-01-15T10:30:00Z", 0.0),
        ("2024-01-15T17:30:00+07:00", 0.0),
        ("2024-01-15T10:30:00.5Z", 0.5),
        ("2024-01-15T10:30:00.123456Z", 0.123456),
        ("2024-01-15T17:30:00.123456789+07:00", 0.123456789),
    ])
    func parsesGoTimestamps(string: String, fraction: Double) throws {
        let date = try #require(JSONCoding.parseDate(string))
        #expect(abs(date.timeIntervalSince1970 - (Self.tenThirtyUTC + fraction)) < 0.001)
    }

    @Test func parsesDateOnlyAsUTCMidnight() throws {
        let date = try #require(JSONCoding.parseDate("2026-10-01"))
        #expect(date.timeIntervalSince1970 == 1_790_812_800)
    }

    @Test func rejectsGarbage() {
        #expect(JSONCoding.parseDate("not a date") == nil)
    }

    @Test func errorBodyAcceptsStringMessage() throws {
        let json = #"{"statusCode":409,"message":"email already exists","error":"Conflict"}"#
        #expect(try JSONDecoder().decode(ErrorBody.self, from: Data(json.utf8)).message == "email already exists")
    }

    @Test func errorBodyJoinsArrayMessage() throws {
        let json = #"{"statusCode":400,"message":["email must be an email","password should not be empty"],"error":"Bad Request"}"#
        #expect(try JSONDecoder().decode(ErrorBody.self, from: Data(json.utf8)).message == "email must be an email\npassword should not be empty")
    }
}
```

`GerFinTests/ModelDecodingTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct ModelDecodingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.makeDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func decodesLoginResponse() throws {
        #expect(try decode(LoginResponse.self, #"{"access_token":"abc"}"#) == LoginResponse(accessToken: "abc"))
    }

    @Test func decodesNetWorthIgnoringAccounts() throws {
        let json = #"{"total":25430000,"baseCurrency":"VND","accounts":[{"accountId":"a1","name":"Cash","currency":"VND","balance":1}]}"#
        #expect(try decode(NetWorth.self, json) == NetWorth(total: 25_430_000, baseCurrency: "VND"))
    }

    @Test func decodesCashFlowActual() throws {
        let json = #"{"period":{"from":"2026-10-01","to":"2026-10-06"},"actual":{"income":8500000,"expense":6200000,"net":2300000},"projected":{"income":0,"expense":0,"net":0},"recurring":{"income":0,"expense":0}}"#
        #expect(try decode(CashFlow.self, json).actual == CashFlowSummary(income: 8_500_000, expense: 6_200_000, net: 2_300_000))
    }

    @Test func identifiesOverallMonthlyBudget() throws {
        let json = #"""
        [{"id":"b1","seriesId":"s","categoryId":"c1","userId":"u","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true},
         {"id":"b2","seriesId":"s","categoryId":null,"userId":"u","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true},
         {"id":"b3","seriesId":"s","categoryId":null,"userId":"u","periodType":"yearly","periodStart":"2026-01-01T00:00:00Z","periodEnd":"2026-12-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true}]
        """#
        let budgets = try decode([Budget].self, json)
        #expect(budgets.map(\.isOverallMonthly) == [false, true, false])
    }

    @Test func decodesBudgetDetail() throws {
        let json = #"{"id":"b2","categoryId":null,"periodType":"monthly","currency":"VND","isActive":true,"progress":{"effectiveCap":5000000,"spent":3200000,"remaining":1800000,"percentUsed":64,"isOverBudget":false}}"#
        #expect(try decode(BudgetDetail.self, json) == BudgetDetail(currency: "VND", progress: BudgetProgress(remaining: 1_800_000)))
    }

    @Test func decodesTransactionWithNestedCategoryAndAccount() throws {
        let json = #"""
        [{"id":"t1","type":"expense","amount":450000,"description":"Grocery Shopping","categoryId":"c1",
          "category":{"id":"c1","name":"Food & Dining","type":"expense","isDefault":true,"userId":null,"parentId":null},
          "userId":"u1","accountId":"a1",
          "account":{"id":"a1","name":"Wallet","currency":"USD","balance":10,"isActive":true,"userId":"u1"},
          "transactionDate":"2024-01-14T09:00:00.123456Z","createdAt":"2024-01-14T09:00:00Z","updatedAt":"2024-01-14T09:00:00Z",
          "baseCurrency":"VND"}]
        """#
        let tx = try #require(try decode([Transaction].self, json).first)
        #expect(tx.type == .expense)
        #expect(tx.isIncome == false)
        #expect(tx.category?.name == "Food & Dining")
        #expect(tx.currency == "USD")
    }

    @Test func transactionCurrencyFallsBackToBase() throws {
        let json = #"{"id":"t2","type":"income","amount":1,"description":"x","transactionDate":"2024-01-14T09:00:00Z","baseCurrency":"VND"}"#
        let tx = try decode(Transaction.self, json)
        #expect(tx.currency == "VND")
        #expect(tx.isIncome)
    }
}
```

`GerFinTests/EndpointsTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct EndpointsTests {
    private func jsonBody(_ data: Data?) throws -> [String: String] {
        let object = try JSONSerialization.jsonObject(with: try #require(data))
        return try #require(object as? [String: String])
    }

    @Test func loginIsUnauthenticatedPost() throws {
        let endpoint = Endpoints.login(email: "a@b.co", password: "secret")
        #expect(endpoint.method == .post)
        #expect(endpoint.path == "auth/login")
        #expect(endpoint.requiresAuth == false)
        #expect(try jsonBody(endpoint.body) == ["email": "a@b.co", "password": "secret"])
    }

    @Test func registerSendsSplitName() throws {
        let endpoint = Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "Nguyen Van A"))
        #expect(endpoint.path == "auth/register")
        #expect(endpoint.requiresAuth == false)
        #expect(try jsonBody(endpoint.body) == ["email": "a@b.co", "password": "secret", "firstName": "Nguyen", "lastName": "Van A"])
    }

    @Test func registerOmitsMissingLastName() throws {
        let endpoint = Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "Hoai"))
        #expect(try jsonBody(endpoint.body).keys.contains("lastName") == false)
    }

    @Test func dashboardEndpointsAreAuthenticatedGets() {
        #expect(Endpoints.netWorth().path == "reports/net-worth")
        #expect(Endpoints.cashFlow().path == "reports/cash-flow")
        #expect(Endpoints.budgets().path == "budgets")
        #expect(Endpoints.budget(id: "b1").path == "budgets/b1")
        let transactions = Endpoints.monthTransactions()
        #expect(transactions.path == "transactions")
        #expect(transactions.queryItems == [URLQueryItem(name: "period", value: "month")])
        #expect([Endpoints.netWorth().requiresAuth, transactions.requiresAuth, Endpoints.budget(id: "x").requiresAuth] == [true, true, true])
        #expect(transactions.method == .get)
    }
}
```

`GerFinTests/APIErrorTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct APIErrorTests {
    @Test func mapsErrorsToUserMessages() {
        #expect(APIError.unauthorized.userMessage == "Invalid email or password")
        #expect(APIError.server(status: 409, message: "email already exists").userMessage == "email already exists")
        #expect(APIError.network(.timedOut).userMessage == "Connection timeout. Please check your internet connection.")
        #expect(APIError.network(.notConnectedToInternet).userMessage == "Connection error. Please check your internet connection.")
        #expect(APIError.decoding("x").userMessage == "An unexpected error occurred")
        #expect(APIError.invalidResponse.userMessage == "An unexpected error occurred")
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/JSONCodingTests -only-testing:GerFinTests/ModelDecodingTests -only-testing:GerFinTests/EndpointsTests -only-testing:GerFinTests/APIErrorTests -quiet`
Expected: FAIL — `cannot find 'JSONCoding' in scope` (and similar).

- [ ] **Step 3: Implement `GerFin/Core/Network/APIError.swift`**

```swift
import Foundation

enum APIError: Error, Equatable, Sendable {
    case unauthorized
    case server(status: Int, message: String)
    case network(URLError.Code)
    case decoding(String)
    case invalidResponse

    /// Text shown to the user. `.unauthorized` only surfaces on login; elsewhere the session is cleared.
    var userMessage: String {
        switch self {
        case .unauthorized: String(localized: "errors.invalidCredentials")
        case .server(_, let message): message
        case .network(.timedOut): String(localized: "errors.timeout")
        case .network: String(localized: "errors.connection")
        case .decoding, .invalidResponse: String(localized: "errors.unexpected")
        }
    }
}
```

- [ ] **Step 4: Implement `GerFin/Core/Network/JSONCoding.swift`**

```swift
import Foundation

enum JSONCoding {
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognised date: \(string)")
            }
            return date
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// Accepts Go `time.Time` JSON (RFC 3339, 0–9 fractional digits, `Z` or `±hh:mm`) and `yyyy-MM-dd`.
    static func parseDate(_ string: String) -> Date? {
        if let range = string.range(of: #"\.\d+"#, options: .regularExpression) {
            guard let fraction = Double("0" + string[range]) else { return nil }
            var whole = string
            whole.removeSubrange(range)
            return parseDate(whole)?.addingTimeInterval(fraction)
        }
        let styles = [Date.ISO8601FormatStyle(), Date.ISO8601FormatStyle(timeZoneSeparator: .colon)]
        for style in styles {
            if let date = try? style.parse(string) { return date }
        }
        return try? Date.ISO8601FormatStyle().year().month().day().parse(string)
    }
}
```

- [ ] **Step 5: Implement `GerFin/Core/Network/ErrorBody.swift`**

```swift
import Foundation

/// Error payload from ger_fin_api: `{statusCode, message: String | [String], error}`.
struct ErrorBody: Decodable, Sendable {
    let message: String

    private enum CodingKeys: String, CodingKey { case message }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let single = try? container.decode(String.self, forKey: .message) {
            message = single
        } else {
            message = try container.decode([String].self, forKey: .message).joined(separator: "\n")
        }
    }
}
```

- [ ] **Step 6: Implement `GerFin/Core/Network/Endpoint.swift`**

```swift
import Foundation

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
}

/// A request description; `path` is relative to the API base URL (which already contains `/api/v1`).
struct Endpoint<Response: Decodable & Sendable>: Sendable {
    let method: HTTPMethod
    let path: String
    var queryItems: [URLQueryItem] = []
    var body: Data? = nil
    var requiresAuth = true
}
```

- [ ] **Step 7: Implement the models**

`GerFin/Shared/Models/AuthModels.swift`:
```swift
import Foundation

struct LoginRequest: Encodable, Sendable {
    let email: String
    let password: String
}

struct LoginResponse: Decodable, Equatable, Sendable {
    let accessToken: String

    private enum CodingKeys: String, CodingKey { case accessToken = "access_token" }
}

struct RegisterRequest: Encodable, Sendable {
    let email: String
    let password: String
    let firstName: String
    let lastName: String?
}

struct RegisteredUser: Decodable, Equatable, Sendable {
    let id: String
    let email: String
}
```

`GerFin/Shared/Models/ReportModels.swift`:
```swift
import Foundation

struct NetWorth: Decodable, Equatable, Sendable {
    let total: Double
    let baseCurrency: String
}

struct CashFlowSummary: Decodable, Equatable, Sendable {
    let income: Double
    let expense: Double
    let net: Double
}

struct CashFlow: Decodable, Equatable, Sendable {
    let actual: CashFlowSummary
}
```

`GerFin/Shared/Models/BudgetModels.swift`:
```swift
import Foundation

struct Budget: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let categoryId: String?
    let periodType: String
    let isActive: Bool

    /// The total-expense cap for the month (no category).
    var isOverallMonthly: Bool { categoryId == nil && periodType == "monthly" && isActive }
}

struct BudgetProgress: Decodable, Equatable, Sendable {
    let remaining: Double
}

struct BudgetDetail: Decodable, Equatable, Sendable {
    let currency: String
    let progress: BudgetProgress
}
```

`GerFin/Shared/Models/TransactionModels.swift`:
```swift
import Foundation

enum TransactionType: String, Decodable, Sendable {
    case income
    case expense
}

struct Transaction: Decodable, Equatable, Sendable, Identifiable {
    struct Category: Decodable, Equatable, Sendable {
        let name: String
    }

    struct Account: Decodable, Equatable, Sendable {
        let currency: String
    }

    let id: String
    let type: TransactionType
    let amount: Double
    let description: String
    let transactionDate: Date
    let category: Category?
    let account: Account?
    let baseCurrency: String

    /// `amount` is in the account's currency.
    var currency: String { account?.currency ?? baseCurrency }
    var isIncome: Bool { type == .income }
}
```

- [ ] **Step 8: Implement `GerFin/Core/Network/Endpoints.swift`**

```swift
import Foundation

enum Endpoints {
    static func login(email: String, password: String) -> Endpoint<LoginResponse> {
        Endpoint(method: .post, path: "auth/login",
                 body: encode(LoginRequest(email: email, password: password)), requiresAuth: false)
    }

    static func register(email: String, password: String, name: PersonName) -> Endpoint<RegisteredUser> {
        let request = RegisterRequest(email: email, password: password,
                                      firstName: name.firstName, lastName: name.lastName)
        return Endpoint(method: .post, path: "auth/register", body: encode(request), requiresAuth: false)
    }

    static func netWorth() -> Endpoint<NetWorth> {
        Endpoint(method: .get, path: "reports/net-worth")
    }

    /// Server defaults the range to the 1st of the current month → today.
    static func cashFlow() -> Endpoint<CashFlow> {
        Endpoint(method: .get, path: "reports/cash-flow")
    }

    /// Server defaults to the current month/year instances.
    static func budgets() -> Endpoint<[Budget]> {
        Endpoint(method: .get, path: "budgets")
    }

    static func budget(id: String) -> Endpoint<BudgetDetail> {
        Endpoint(method: .get, path: "budgets/\(id)")
    }

    /// Ordered newest first by the server.
    static func monthTransactions() -> Endpoint<[Transaction]> {
        Endpoint(method: .get, path: "transactions", queryItems: [URLQueryItem(name: "period", value: "month")])
    }

    private static func encode(_ value: some Encodable) -> Data? {
        try? JSONCoding.makeEncoder().encode(value)
    }
}
```

- [ ] **Step 9: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`. If `parsesGoTimestamps` fails only for `+07:00`, swap the order of `styles` or add `Date.ISO8601FormatStyle(timeZoneSeparator: .omitted)`; do not loosen the test.

- [ ] **Step 10: Commit**

```bash
git add -A
git commit -m "feat(network): add API models, endpoints and JSON coding" -m "<trailer>"
```

---

### Task 5: Token storage and session

**Files:**
- Create: `GerFin/Core/Storage/TokenStore.swift`, `GerFin/Core/Storage/KeychainTokenStore.swift`, `GerFin/Core/Storage/InMemoryTokenStore.swift`, `GerFin/Shared/Session/SessionStore.swift`
- Test: `GerFinTests/SessionStoreTests.swift`, `GerFinTests/KeychainTokenStoreTests.swift`

**Interfaces:**
- Produces:
  - `protocol TokenStore: Sendable { func read() -> String?; func save(_ token: String) throws; func delete() }`
  - `struct KeychainTokenStore: TokenStore { init(service: String = "com.gerfin.app.swift", account: String = "access_token") }`, `struct KeychainError: Error, Equatable { let status: OSStatus }`
  - `final class InMemoryTokenStore: TokenStore { init(token: String? = nil) }`
  - `@MainActor @Observable final class SessionStore { private(set) var isAuthenticated: Bool; init(tokenStore: any TokenStore); func login(token: String) throws; func logout() }`

- [ ] **Step 1: Write the failing tests**

`GerFinTests/SessionStoreTests.swift`:
```swift
import Testing
@testable import GerFin

@MainActor
struct SessionStoreTests {
    @Test func startsSignedOutWithoutToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore()).isAuthenticated == false)
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "")).isAuthenticated == false)
    }

    @Test func startsSignedInWithStoredToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "abc")).isAuthenticated)
    }

    @Test func loginStoresTokenAndLogoutClearsIt() throws {
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)

        try session.login(token: "abc")
        #expect(session.isAuthenticated)
        #expect(store.read() == "abc")

        session.logout()
        #expect(session.isAuthenticated == false)
        #expect(store.read() == nil)
    }
}
```

`GerFinTests/KeychainTokenStoreTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct KeychainTokenStoreTests {
    @Test func roundTripsAndOverwrites() throws {
        let store = KeychainTokenStore(service: "com.gerfin.app.swift.tests.\(UUID().uuidString)")
        defer { store.delete() }

        #expect(store.read() == nil)
        try store.save("first")
        #expect(store.read() == "first")
        try store.save("second")
        #expect(store.read() == "second")
        store.delete()
        #expect(store.read() == nil)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/SessionStoreTests -only-testing:GerFinTests/KeychainTokenStoreTests -quiet`
Expected: FAIL — `cannot find 'SessionStore' in scope`.

- [ ] **Step 3: Implement storage**

`GerFin/Core/Storage/TokenStore.swift`:
```swift
import Foundation

protocol TokenStore: Sendable {
    func read() -> String?
    func save(_ token: String) throws
    func delete()
}
```

`GerFin/Core/Storage/KeychainTokenStore.swift`:
```swift
import Foundation
import Security

struct KeychainError: Error, Equatable {
    let status: OSStatus
}

struct KeychainTokenStore: TokenStore {
    let service: String
    let account: String

    init(service: String = "com.gerfin.app.swift", account: String = "access_token") {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    func save(_ token: String) throws {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() {
        _ = SecItemDelete(baseQuery as CFDictionary)
    }
}
```

`GerFin/Core/Storage/InMemoryTokenStore.swift`:
```swift
import Foundation
import Synchronization

/// Used by UI tests (`-uiTestStubAPI`), previews and unit tests.
final class InMemoryTokenStore: TokenStore {
    private let token: Mutex<String?>

    init(token: String? = nil) {
        self.token = Mutex(token)
    }

    func read() -> String? { token.withLock { $0 } }
    func save(_ token: String) throws { self.token.withLock { $0 = token } }
    func delete() { token.withLock { $0 = nil } }
}
```

- [ ] **Step 4: Implement `GerFin/Shared/Session/SessionStore.swift`**

```swift
import Foundation
import Observation

@MainActor
@Observable
final class SessionStore {
    private(set) var isAuthenticated: Bool
    @ObservationIgnored private let tokenStore: any TokenStore

    init(tokenStore: any TokenStore) {
        self.tokenStore = tokenStore
        isAuthenticated = !(tokenStore.read() ?? "").isEmpty
    }

    func login(token: String) throws {
        try tokenStore.save(token)
        isAuthenticated = true
    }

    func logout() {
        tokenStore.delete()
        isAuthenticated = false
    }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`. If only `KeychainTokenStoreTests` fails with `KeychainError(status: -34018)` (missing entitlement in the simulator test host), report it to the user rather than deleting the test.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(auth): add keychain token store and session store" -m "<trailer>"
```

---

### Task 6: Live API client

**Files:**
- Create: `GerFin/Core/Network/APIClient.swift`, `GerFin/Core/Network/LiveAPIClient.swift`
- Test: `GerFinTests/Support/StubURLProtocol.swift`, `GerFinTests/LiveAPIClientTests.swift`

**Interfaces:**
- Consumes: `Endpoint`, `Endpoints`, `APIError`, `ErrorBody`, `JSONCoding` (Task 4); `TokenStore`, `InMemoryTokenStore`, `SessionStore` (Task 5).
- Produces:
  - `protocol APIClient: Sendable { func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response }` — every thrown error is an `APIError`.
  - `final class LiveAPIClient: APIClient { init(baseURL: URL, tokenStore: any TokenStore, session: URLSession = .shared, onUnauthorized: @escaping @Sendable () async -> Void); func makeRequest<Response>(for: Endpoint<Response>) -> URLRequest }`

- [ ] **Step 1: Write the test support `GerFinTests/Support/StubURLProtocol.swift`**

```swift
import Foundation
import Synchronization

/// Intercepts URLSession traffic in tests. Suites using it must be `.serialized`.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    static let handler = Mutex<Handler?>(nil)
    static let lastRequest = Mutex<URLRequest?>(nil)

    static func respond(status: Int, body: String) {
        handler.withLock {
            $0 = { request in
                (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
        }
    }

    static func fail(with error: URLError) {
        handler.withLock { $0 = { _ in throw error } }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest.withLock { $0 = request }
        guard let handler = Self.handler.withLock({ $0 }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
```

- [ ] **Step 2: Write the failing tests `GerFinTests/LiveAPIClientTests.swift`**

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
@Suite(.serialized)
struct LiveAPIClientTests {
    private let netWorthJSON = #"{"total":25430000,"baseCurrency":"VND","accounts":[]}"#

    private func makeClient(token: String? = "tok", base: String = "http://localhost:3000/api/v1") -> (LiveAPIClient, SessionStore) {
        let store = InMemoryTokenStore(token: token)
        let session = SessionStore(tokenStore: store)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = LiveAPIClient(
            baseURL: URL(string: base)!,
            tokenStore: store,
            session: URLSession(configuration: configuration),
            onUnauthorized: { await session.logout() }
        )
        return (client, session)
    }

    private var lastRequest: URLRequest? { StubURLProtocol.lastRequest.withLock { $0 } }

    @Test func sendsBearerTokenOnAuthenticatedEndpoint() async throws {
        StubURLProtocol.respond(status: 200, body: netWorthJSON)
        let (client, _) = makeClient()

        let result = try await client.send(Endpoints.netWorth())

        #expect(result == NetWorth(total: 25_430_000, baseCurrency: "VND"))
        #expect(lastRequest?.url?.absoluteString == "http://localhost:3000/api/v1/reports/net-worth")
        #expect(lastRequest?.httpMethod == "GET")
        #expect(lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(lastRequest?.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func omitsTokenOnLoginAndSendsJSON() async throws {
        StubURLProtocol.respond(status: 200, body: #"{"access_token":"new"}"#)
        let (client, _) = makeClient()

        let result = try await client.send(Endpoints.login(email: "a@b.co", password: "pw"))

        #expect(result.accessToken == "new")
        #expect(lastRequest?.httpMethod == "POST")
        #expect(lastRequest?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(lastRequest?.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func appendsQueryItems() async throws {
        StubURLProtocol.respond(status: 200, body: "[]")
        let (client, _) = makeClient()

        _ = try await client.send(Endpoints.monthTransactions())

        #expect(lastRequest?.url?.absoluteString == "http://localhost:3000/api/v1/transactions?period=month")
    }

    @Test func toleratesTrailingSlashInBaseURL() {
        let (client, _) = makeClient(base: "http://localhost:3000/api/v1/")
        let request = client.makeRequest(for: Endpoints.budget(id: "b1"))
        #expect(request.url?.absoluteString == "http://localhost:3000/api/v1/budgets/b1")
    }

    @Test func unauthorizedOnAuthenticatedEndpointLogsOut() async {
        StubURLProtocol.respond(status: 401, body: #"{"statusCode":401,"message":"Unauthorized","error":"Unauthorized"}"#)
        let (client, session) = makeClient()
        #expect(session.isAuthenticated)

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.netWorth()) }
        #expect(session.isAuthenticated == false)
    }

    @Test func unauthorizedOnLoginKeepsSession() async {
        StubURLProtocol.respond(status: 401, body: #"{"statusCode":401,"message":"invalid credentials","error":"Unauthorized"}"#)
        let (client, session) = makeClient()

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.login(email: "a@b.co", password: "x")) }
        #expect(session.isAuthenticated)
    }

    @Test func serverErrorCarriesMessage() async {
        StubURLProtocol.respond(status: 409, body: #"{"statusCode":409,"message":"email already exists","error":"Conflict"}"#)
        let (client, _) = makeClient()

        await #expect(throws: APIError.server(status: 409, message: "email already exists")) {
            try await client.send(Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "A")))
        }
    }

    @Test func arrayMessagesAreJoined() async {
        StubURLProtocol.respond(status: 400, body: #"{"statusCode":400,"message":["a","b"],"error":"Bad Request"}"#)
        let (client, _) = makeClient()

        await #expect(throws: APIError.server(status: 400, message: "a\nb")) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func nonJSONErrorBodyFallsBackToStatusText() async {
        StubURLProtocol.respond(status: 502, body: "<html>Bad Gateway</html>")
        let (client, _) = makeClient()

        let expected = APIError.server(status: 502, message: HTTPURLResponse.localizedString(forStatusCode: 502))
        await #expect(throws: expected) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func timeoutMapsToNetworkError() async {
        StubURLProtocol.fail(with: URLError(.timedOut))
        let (client, _) = makeClient()

        await #expect(throws: APIError.network(.timedOut)) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func malformedSuccessBodyIsDecodingError() async {
        StubURLProtocol.respond(status: 200, body: #"{"unexpected":true}"#)
        let (client, _) = makeClient()

        do {
            _ = try await client.send(Endpoints.netWorth())
            Issue.record("Expected a decoding error")
        } catch let error as APIError {
            guard case .decoding = error else {
                Issue.record("Expected .decoding, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected APIError, got \(error)")
        }
    }
}
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/LiveAPIClientTests -quiet`
Expected: FAIL — `cannot find 'LiveAPIClient' in scope`.

- [ ] **Step 4: Implement `GerFin/Core/Network/APIClient.swift`**

```swift
import Foundation

/// Sends an endpoint and decodes its response. Every error thrown is an `APIError`.
protocol APIClient: Sendable {
    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response
}
```

- [ ] **Step 5: Implement `GerFin/Core/Network/LiveAPIClient.swift`**

```swift
import Foundation

final class LiveAPIClient: APIClient {
    private let baseURL: URL
    private let tokenStore: any TokenStore
    private let session: URLSession
    private let onUnauthorized: @Sendable () async -> Void

    init(
        baseURL: URL,
        tokenStore: any TokenStore,
        session: URLSession = .shared,
        onUnauthorized: @escaping @Sendable () async -> Void
    ) {
        self.baseURL = baseURL
        self.tokenStore = tokenStore
        self.session = session
        self.onUnauthorized = onUnauthorized
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: makeRequest(for: endpoint))
        } catch let error as URLError {
            throw APIError.network(error.code)
        } catch {
            throw APIError.network(.unknown)
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        switch http.statusCode {
        case 200..<300:
            do {
                return try JSONCoding.makeDecoder().decode(Response.self, from: data)
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case 401:
            if endpoint.requiresAuth { await onUnauthorized() }
            throw APIError.unauthorized
        default:
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw APIError.server(status: http.statusCode, message: message)
        }
    }

    func makeRequest<Response>(for endpoint: Endpoint<Response>) -> URLRequest {
        var url = baseURL.appending(path: endpoint.path)
        if !endpoint.queryItems.isEmpty {
            url.append(queryItems: endpoint.queryItems)
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = endpoint.body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if endpoint.body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if endpoint.requiresAuth, let token = tokenStore.read(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }
}
```

- [ ] **Step 6: Run tests to verify they pass**

Run: same as Step 3. Expected: `** TEST SUCCEEDED **`. If `toleratesTrailingSlashInBaseURL` shows `//budgets`, normalise in `init`: `let raw = baseURL.absoluteString; self.baseURL = raw.hasSuffix("/") ? URL(string: String(raw.dropLast()))! : baseURL`.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(network): add URLSession-based API client" -m "<trailer>"
```

---

### Task 7: Stub API client and app environment

**Files:**
- Create: `GerFin/Core/Network/StubAPIClient.swift`, `GerFin/App/AppEnvironment.swift`
- Test: `GerFinTests/StubAPIClientTests.swift`, `GerFinTests/AppEnvironmentTests.swift`

**Interfaces:**
- Consumes: `APIClient`, `Endpoint`, `Endpoints`, `JSONCoding`, `APIError`, models (Tasks 4, 6); `SessionStore`, `InMemoryTokenStore`, `KeychainTokenStore` (Task 5); `LiveAPIClient` (Task 6).
- Produces:
  - `final class StubAPIClient: APIClient { enum Reply: Sendable { case json(String), failure(APIError) }; struct Request: Equatable, Sendable { let path: String; let body: Data? }; init(replies: [String: Reply] = StubAPIClient.demoReplies); static let demoReplies: [String: Reply]; var requests: [Request]; func setReply(_:for:) }` — replies keyed by `Endpoint.path`.
  - `@MainActor struct AppEnvironment { static let stubLaunchArgument = "-uiTestStubAPI"; let session: SessionStore; let api: any APIClient; static func make(arguments: [String] = ProcessInfo.processInfo.arguments, info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> AppEnvironment; static func apiBaseURL(from info: [String: Any]) -> URL }`
  - Demo data (used by UI tests in Task 12): net worth `25,430,000 VND`; cash flow income `8,500,000`, expense `6,200,000`, net `2,300,000`; overall budget `b1` remaining `1,800,000`; 5 transactions, newest first, including `"Grocery Shopping"`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/StubAPIClientTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

struct StubAPIClientTests {
    @Test func demoRepliesDecodeForEveryEndpoint() async throws {
        let api = StubAPIClient()
        #expect(try await api.send(Endpoints.login(email: "a@b.co", password: "x")).accessToken == "demo-token")
        #expect(try await api.send(Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "A"))).id == "u1")
        #expect(try await api.send(Endpoints.netWorth()) == NetWorth(total: 25_430_000, baseCurrency: "VND"))
        #expect(try await api.send(Endpoints.cashFlow()).actual.net == 2_300_000)
        #expect(try await api.send(Endpoints.budgets()).first?.isOverallMonthly == true)
        #expect(try await api.send(Endpoints.budget(id: "b1")).progress.remaining == 1_800_000)
        let transactions = try await api.send(Endpoints.monthTransactions())
        #expect(transactions.count == 5)
        #expect(transactions.contains { $0.description == "Grocery Shopping" })
    }

    @Test func recordsRequestsInOrder() async throws {
        let api = StubAPIClient()
        _ = try await api.send(Endpoints.netWorth())
        _ = try await api.send(Endpoints.budgets())
        #expect(api.requests.map(\.path) == ["reports/net-worth", "budgets"])
    }

    @Test func failureReplyThrows() async {
        let api = StubAPIClient()
        api.setReply(.failure(.network(.timedOut)), for: "reports/net-worth")
        await #expect(throws: APIError.network(.timedOut)) { try await api.send(Endpoints.netWorth()) }
    }

    @Test func missingStubIs404() async {
        let api = StubAPIClient(replies: [:])
        await #expect(throws: APIError.server(status: 404, message: "No stub for budgets")) { try await api.send(Endpoints.budgets()) }
    }
}
```

`GerFinTests/AppEnvironmentTests.swift`:
```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct AppEnvironmentTests {
    @Test func stubArgumentSelectsStubClientAndFreshSession() {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
        #expect(environment.api is StubAPIClient)
        #expect(environment.session.isAuthenticated == false)
    }

    @Test func defaultSelectsLiveClient() {
        let environment = AppEnvironment.make(arguments: [], info: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(environment.api is LiveAPIClient)
    }

    @Test func readsBaseURLFromInfoDictionary() {
        let url = AppEnvironment.apiBaseURL(from: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(url.absoluteString == "http://localhost:3000/api/v1")
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/StubAPIClientTests -only-testing:GerFinTests/AppEnvironmentTests -quiet`
Expected: FAIL — `cannot find 'StubAPIClient' in scope`.

- [ ] **Step 3: Implement `GerFin/Core/Network/StubAPIClient.swift`**

```swift
import Foundation
import Synchronization

/// Canned API used by previews, UI tests (`-uiTestStubAPI`) and view-model tests.
final class StubAPIClient: APIClient {
    enum Reply: Sendable {
        case json(String)
        case failure(APIError)
    }

    struct Request: Equatable, Sendable {
        let path: String
        let body: Data?
    }

    private let replies: Mutex<[String: Reply]>
    private let log = Mutex<[Request]>([])

    init(replies: [String: Reply] = StubAPIClient.demoReplies) {
        self.replies = Mutex(replies)
    }

    var requests: [Request] { log.withLock { $0 } }

    func setReply(_ reply: Reply, for path: String) {
        replies.withLock { $0[path] = reply }
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        log.withLock { $0.append(Request(path: endpoint.path, body: endpoint.body)) }
        switch replies.withLock({ $0[endpoint.path] }) {
        case .failure(let error):
            throw error
        case .json(let json):
            do {
                return try JSONCoding.makeDecoder().decode(Response.self, from: Data(json.utf8))
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case nil:
            throw APIError.server(status: 404, message: "No stub for \(endpoint.path)")
        }
    }
}

extension StubAPIClient {
    static let demoReplies: [String: Reply] = [
        "auth/login": .json(#"{"access_token":"demo-token"}"#),
        "auth/register": .json(#"{"id":"u1","email":"demo@gerfin.app"}"#),
        "reports/net-worth": .json(#"{"total":25430000,"baseCurrency":"VND","accounts":[]}"#),
        "reports/cash-flow": .json(#"{"period":{"from":"2026-10-01","to":"2026-10-06"},"actual":{"income":8500000,"expense":6200000,"net":2300000},"projected":{"income":0,"expense":0,"net":0},"recurring":{"income":0,"expense":0}}"#),
        "budgets": .json(#"[{"id":"b1","categoryId":null,"periodType":"monthly","isActive":true}]"#),
        "budgets/b1": .json(#"{"currency":"VND","progress":{"remaining":1800000}}"#),
        "transactions": .json(#"""
        [
          {"id":"t1","type":"income","amount":8500000,"description":"Salary Payment","category":{"name":"Salary"},"transactionDate":"2026-10-05T09:00:00Z","baseCurrency":"VND"},
          {"id":"t2","type":"expense","amount":450000,"description":"Grocery Shopping","category":{"name":"Food & Dining"},"transactionDate":"2026-10-04T09:00:00Z","baseCurrency":"VND"},
          {"id":"t3","type":"expense","amount":850000,"description":"Electric Bill","category":{"name":"Utilities"},"transactionDate":"2026-10-03T09:00:00Z","baseCurrency":"VND"},
          {"id":"t4","type":"expense","amount":75000,"description":"Coffee Shop","category":{"name":"Coffee"},"transactionDate":"2026-10-03T08:00:00Z","baseCurrency":"VND"},
          {"id":"t5","type":"income","amount":1200000,"description":"Freelance Project","category":{"name":"Freelance"},"transactionDate":"2026-10-02T09:00:00Z","baseCurrency":"VND"}
        ]
        """#),
    ]
}
```

- [ ] **Step 4: Implement `GerFin/App/AppEnvironment.swift`**

```swift
import Foundation

/// Composition root: decides which token store and API client the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"

    let session: SessionStore
    let api: any APIClient

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            return AppEnvironment(session: SessionStore(tokenStore: InMemoryTokenStore()), api: StubAPIClient())
        }
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let api = LiveAPIClient(
            baseURL: apiBaseURL(from: info),
            tokenStore: tokenStore,
            onUnauthorized: { await session.logout() }
        )
        return AppEnvironment(session: session, api: api)
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(app): add stub API client and app environment" -m "<trailer>"
```

---

### Task 8: Auth view model

**Files:**
- Create: `GerFin/Features/Auth/AuthViewModel.swift`
- Test: `GerFinTests/AuthViewModelTests.swift`

**Interfaces:**
- Consumes: `APIClient`, `Endpoints`, `APIError` (Tasks 4, 6); `StubAPIClient` (Task 7); `SessionStore`, `InMemoryTokenStore` (Task 5); `Validators`, `FieldError`, `PersonName` (Task 2).
- Produces:
  ```swift
  @MainActor @Observable final class AuthViewModel {
      enum Mode: Hashable { case login, signUp }
      enum Field: Hashable { case loginEmail, loginPassword, fullName, signUpEmail, signUpPassword, confirmPassword }
      var mode: Mode
      var loginEmail, loginPassword, fullName, signUpEmail, signUpPassword, confirmPassword: String
      private(set) var fieldErrors: [Field: FieldError]
      var bannerMessage: String?
      private(set) var isLoading: Bool
      init(api: any APIClient, session: SessionStore)
      func clearError(for field: Field)
      func submitLogin() async
      func submitSignUp() async
  }
  ```

- [ ] **Step 1: Write the failing tests `GerFinTests/AuthViewModelTests.swift`**

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct AuthViewModelTests {
    private let api: StubAPIClient
    private let store: InMemoryTokenStore
    private let session: SessionStore
    private let model: AuthViewModel

    init() {
        let api = StubAPIClient()
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)
        self.api = api
        self.store = store
        self.session = session
        self.model = AuthViewModel(api: api, session: session)
    }

    private func body(of request: StubAPIClient.Request) throws -> [String: String] {
        let object = try JSONSerialization.jsonObject(with: try #require(request.body))
        return try #require(object as? [String: String])
    }

    @Test func loginValidationBlocksRequest() async {
        await model.submitLogin()
        #expect(model.fieldErrors == [.loginEmail: .emailRequired, .loginPassword: .passwordRequired])
        #expect(api.requests.isEmpty)
    }

    @Test func loginSuccessAuthenticatesWithTrimmedEmail() async throws {
        model.loginEmail = "  demo@gerfin.app "
        model.loginPassword = "secret"

        await model.submitLogin()

        #expect(session.isAuthenticated)
        #expect(store.read() == "demo-token")
        #expect(model.isLoading == false)
        #expect(model.bannerMessage == nil)
        #expect(try body(of: try #require(api.requests.first)) == ["email": "demo@gerfin.app", "password": "secret"])
    }

    @Test func loginUnauthorizedShowsInvalidCredentials() async {
        api.setReply(.failure(.unauthorized), for: "auth/login")
        model.loginEmail = "demo@gerfin.app"
        model.loginPassword = "wrong"

        await model.submitLogin()

        #expect(model.bannerMessage == "Invalid email or password")
        #expect(session.isAuthenticated == false)
        #expect(model.isLoading == false)
    }

    @Test func loginTimeoutShowsConnectionMessage() async {
        api.setReply(.failure(.network(.timedOut)), for: "auth/login")
        model.loginEmail = "demo@gerfin.app"
        model.loginPassword = "pw"

        await model.submitLogin()

        #expect(model.bannerMessage == "Connection timeout. Please check your internet connection.")
    }

    @Test func signUpValidationReportsEveryField() async {
        model.signUpEmail = "bad"
        model.signUpPassword = "12345"
        model.confirmPassword = "1234"

        await model.submitSignUp()

        #expect(model.fieldErrors == [
            .fullName: .fullNameRequired,
            .signUpEmail: .emailInvalid,
            .signUpPassword: .passwordTooShort,
            .confirmPassword: .passwordsDoNotMatch,
        ])
        #expect(api.requests.isEmpty)
    }

    @Test func signUpRegistersThenLogsIn() async throws {
        model.fullName = "Nguyen Van A"
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret1"
        model.confirmPassword = "secret1"

        await model.submitSignUp()

        #expect(api.requests.map(\.path) == ["auth/register", "auth/login"])
        #expect(try body(of: api.requests[0]) == ["email": "a@gerfin.app", "password": "secret1", "firstName": "Nguyen", "lastName": "Van A"])
        #expect(try body(of: api.requests[1]) == ["email": "a@gerfin.app", "password": "secret1"])
        #expect(session.isAuthenticated)
    }

    @Test func signUpConflictShowsServerMessageAndSkipsLogin() async {
        api.setReply(.failure(.server(status: 409, message: "email already exists")), for: "auth/register")
        model.fullName = "A"
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret1"
        model.confirmPassword = "secret1"

        await model.submitSignUp()

        #expect(model.bannerMessage == "email already exists")
        #expect(api.requests.map(\.path) == ["auth/register"])
        #expect(session.isAuthenticated == false)
    }

    @Test func switchingModeClearsErrorsAndBanner() async {
        await model.submitLogin()
        model.bannerMessage = "x"

        model.mode = .signUp

        #expect(model.fieldErrors.isEmpty)
        #expect(model.bannerMessage == nil)
    }

    @Test func clearErrorRemovesOnlyThatField() async {
        await model.submitLogin()
        model.clearError(for: .loginEmail)
        #expect(model.fieldErrors == [.loginPassword: .passwordRequired])
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/AuthViewModelTests -quiet`
Expected: FAIL — `cannot find 'AuthViewModel' in scope`.

- [ ] **Step 3: Implement `GerFin/Features/Auth/AuthViewModel.swift`**

```swift
import Foundation
import Observation

@MainActor
@Observable
final class AuthViewModel {
    enum Mode: Hashable {
        case login
        case signUp
    }

    enum Field: Hashable {
        case loginEmail, loginPassword
        case fullName, signUpEmail, signUpPassword, confirmPassword
    }

    var mode: Mode = .login {
        didSet {
            guard mode != oldValue else { return }
            fieldErrors = [:]
            bannerMessage = nil
        }
    }

    var loginEmail = ""
    var loginPassword = ""
    var fullName = ""
    var signUpEmail = ""
    var signUpPassword = ""
    var confirmPassword = ""

    private(set) var fieldErrors: [Field: FieldError] = [:]
    var bannerMessage: String?
    private(set) var isLoading = false

    @ObservationIgnored private let api: any APIClient
    @ObservationIgnored private let session: SessionStore

    init(api: any APIClient, session: SessionStore) {
        self.api = api
        self.session = session
    }

    func clearError(for field: Field) {
        fieldErrors[field] = nil
    }

    func submitLogin() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([
            .loginEmail: Validators.email(loginEmail),
            .loginPassword: Validators.loginPassword(loginPassword),
        ])
        guard fieldErrors.isEmpty else { return }

        let email = Self.trimmed(loginEmail)
        let password = loginPassword
        await perform {
            try await self.logIn(email: email, password: password)
        }
    }

    func submitSignUp() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([
            .fullName: Validators.fullName(fullName),
            .signUpEmail: Validators.email(signUpEmail),
            .signUpPassword: Validators.newPassword(signUpPassword),
            .confirmPassword: Validators.confirmPassword(confirmPassword, matching: signUpPassword),
        ])
        guard fieldErrors.isEmpty else { return }

        let email = Self.trimmed(signUpEmail)
        let password = signUpPassword
        let name = PersonName(fullName: fullName)
        await perform {
            _ = try await self.api.send(Endpoints.register(email: email, password: password, name: name))
            try await self.logIn(email: email, password: password)
        }
    }

    private func logIn(email: String, password: String) async throws {
        let response = try await api.send(Endpoints.login(email: email, password: password))
        try session.login(token: response.accessToken)
    }

    private func perform(_ work: () async throws -> Void) async {
        isLoading = true
        bannerMessage = nil
        defer { isLoading = false }
        do {
            try await work()
        } catch let error as APIError {
            bannerMessage = error.userMessage
        } catch {
            bannerMessage = String(localized: "errors.unexpected")
        }
    }

    private static func collect(_ results: [Field: FieldError?]) -> [Field: FieldError] {
        results.compactMapValues { $0 }
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(auth): add login and sign-up view model" -m "<trailer>"
```

---

### Task 9: Theme, shared form views and auth screen

**Files:**
- Create: `GerFin/Core/Theme/AppColors.swift`, `GerFin/Core/Theme/CardStyle.swift`, `GerFin/Core/Theme/PrimaryButtonStyle.swift`
- Create: `GerFin/Shared/Views/FormField.swift`, `GerFin/Shared/Views/SubmitButton.swift`, `GerFin/Shared/Views/ErrorBanner.swift`
- Create: `GerFin/Features/Auth/AuthView.swift`, `GerFin/Features/Auth/LoginForm.swift`, `GerFin/Features/Auth/SignUpForm.swift`

**Interfaces:**
- Consumes: `AuthViewModel` (Task 8), `FieldError` (Task 2), `StubAPIClient` (Task 7), `SessionStore`, `InMemoryTokenStore` (Task 5).
- Produces:
  - `enum AppColors { static let primary, darkGreen, lightGreen, accent, income, expense, savings, budget, background, card, fieldFill: Color }`; `Color(hex:)`, `Color(light:dark:)`
  - `extension View { func cardStyle() -> some View }`; `struct PrimaryButtonStyle: ButtonStyle`
  - `struct FormField: View { init(_ title: LocalizedStringKey, systemImage: String, text: Binding<String>, error: FieldError?, identifier: String, isSecure: Bool = false, contentType: UITextContentType? = nil, keyboard: UIKeyboardType = .default) }`
  - `struct SubmitButton: View { let title: LocalizedStringKey; let isLoading: Bool; let identifier: String; let action: () -> Void }`
  - `struct ErrorBanner: View { let message: String; let onDismiss: () -> Void }`
  - `struct AuthView: View { init(model: AuthViewModel) }`
  - Accessibility identifiers (used by UI tests): `login.email`, `login.password`, `login.submit`, `signUp.fullName`, `signUp.email`, `signUp.password`, `signUp.confirmPassword`, `signUp.submit`, `auth.errorBanner`.

Views have no unit tests; verification is a clean build, the full unit suite staying green, and the preview rendering.

- [ ] **Step 1: Implement `GerFin/Core/Theme/AppColors.swift`**

```swift
import SwiftUI
import UIKit

enum AppColors {
    static let primary = Color(hex: 0x4CAF50)
    static let darkGreen = Color(hex: 0x2E7D32)
    static let lightGreen = Color(hex: 0x81C784)
    static let accent = Color(hex: 0x66BB6A)

    static let income = Color(hex: 0x4CAF50)
    static let expense = Color(hex: 0xF44336)
    static let savings = Color(hex: 0x2196F3)
    static let budget = Color(hex: 0xFF9800)

    static let background = Color(light: 0xFFFFFF, dark: 0x1A1A1A)
    static let card = Color(light: 0xFFFFFF, dark: 0x2A2A2A)
    static let fieldFill = Color(light: 0xF5F5F5, dark: 0x2A2A2A)
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
```

- [ ] **Step 2: Implement `GerFin/Core/Theme/CardStyle.swift` and `PrimaryButtonStyle.swift`**

```swift
import SwiftUI

struct CardStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColors.card, in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.08), radius: 4, y: 2)
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardStyle())
    }
}
```

```swift
import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                AppColors.primary.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.6),
                in: RoundedRectangle(cornerRadius: 8)
            )
    }
}
```

- [ ] **Step 3: Implement `GerFin/Shared/Views/FormField.swift`**

```swift
import SwiftUI
import UIKit

/// Filled text field with leading icon, optional reveal toggle and an error line.
struct FormField: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    @Binding private var text: String
    private let error: FieldError?
    private let identifier: String
    private let isSecure: Bool
    private let contentType: UITextContentType?
    private let keyboard: UIKeyboardType

    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    init(
        _ title: LocalizedStringKey,
        systemImage: String,
        text: Binding<String>,
        error: FieldError?,
        identifier: String,
        isSecure: Bool = false,
        contentType: UITextContentType? = nil,
        keyboard: UIKeyboardType = .default
    ) {
        self.title = title
        self.systemImage = systemImage
        _text = text
        self.error = error
        self.identifier = identifier
        self.isSecure = isSecure
        self.contentType = contentType
        self.keyboard = keyboard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                input
                    .textContentType(contentType)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(isSecure || keyboard == .emailAddress ? .never : .words)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .accessibilityIdentifier(identifier)
                if isSecure {
                    Button { isRevealed.toggle() } label: {
                        Image(systemName: isRevealed ? "eye" : "eye.slash")
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(isRevealed ? Text("auth.hidePassword") : Text("auth.showPassword"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppColors.fieldFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(error == nil ? AppColors.primary : AppColors.expense,
                            lineWidth: isFocused || error != nil ? 2 : 0)
            }

            if let error {
                Text(error.message)
                    .font(.caption)
                    .foregroundStyle(AppColors.expense)
            }
        }
    }

    @ViewBuilder
    private var input: some View {
        if isSecure && !isRevealed {
            SecureField(title, text: $text)
        } else {
            TextField(title, text: $text)
        }
    }
}
```

- [ ] **Step 4: Implement `SubmitButton.swift` and `ErrorBanner.swift`**

```swift
import SwiftUI

struct SubmitButton: View {
    let title: LocalizedStringKey
    let isLoading: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(isLoading ? 0 : 1)
                if isLoading {
                    ProgressView().tint(.white)
                }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(isLoading)
        .accessibilityIdentifier(identifier)
    }
}
```

```swift
import SwiftUI

struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(message)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(Text("common.dismiss"))
        }
        .font(.subheadline)
        .foregroundStyle(.white)
        .padding(12)
        .background(AppColors.expense, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("auth.errorBanner")
    }
}
```

- [ ] **Step 5: Implement `LoginForm.swift` and `SignUpForm.swift`**

```swift
import SwiftUI

struct LoginForm: View {
    @Bindable var model: AuthViewModel

    var body: some View {
        VStack(spacing: 16) {
            FormField("common.email", systemImage: "envelope", text: $model.loginEmail,
                      error: model.fieldErrors[.loginEmail], identifier: "login.email",
                      contentType: .username, keyboard: .emailAddress)
                .onChange(of: model.loginEmail) { model.clearError(for: .loginEmail) }

            FormField("common.password", systemImage: "lock", text: $model.loginPassword,
                      error: model.fieldErrors[.loginPassword], identifier: "login.password",
                      isSecure: true, contentType: .password)
                .onChange(of: model.loginPassword) { model.clearError(for: .loginPassword) }

            SubmitButton(title: "auth.login", isLoading: model.isLoading, identifier: "login.submit") {
                Task { await model.submitLogin() }
            }
            .padding(.top, 8)

            Button("auth.forgotPassword") {}
                .foregroundStyle(AppColors.primary)
        }
    }
}
```

```swift
import SwiftUI

struct SignUpForm: View {
    @Bindable var model: AuthViewModel

    var body: some View {
        VStack(spacing: 16) {
            FormField("auth.fullName", systemImage: "person", text: $model.fullName,
                      error: model.fieldErrors[.fullName], identifier: "signUp.fullName",
                      contentType: .name)
                .onChange(of: model.fullName) { model.clearError(for: .fullName) }

            FormField("common.email", systemImage: "envelope", text: $model.signUpEmail,
                      error: model.fieldErrors[.signUpEmail], identifier: "signUp.email",
                      contentType: .username, keyboard: .emailAddress)
                .onChange(of: model.signUpEmail) { model.clearError(for: .signUpEmail) }

            FormField("common.password", systemImage: "lock", text: $model.signUpPassword,
                      error: model.fieldErrors[.signUpPassword], identifier: "signUp.password",
                      isSecure: true, contentType: .newPassword)
                .onChange(of: model.signUpPassword) { model.clearError(for: .signUpPassword) }

            FormField("auth.confirmPassword", systemImage: "lock", text: $model.confirmPassword,
                      error: model.fieldErrors[.confirmPassword], identifier: "signUp.confirmPassword",
                      isSecure: true, contentType: .newPassword)
                .onChange(of: model.confirmPassword) { model.clearError(for: .confirmPassword) }

            SubmitButton(title: "auth.signUp", isLoading: model.isLoading, identifier: "signUp.submit") {
                Task { await model.submitSignUp() }
            }
            .padding(.top, 8)
        }
    }
}
```

- [ ] **Step 6: Implement `GerFin/Features/Auth/AuthView.swift`**

```swift
import SwiftUI

struct AuthView: View {
    @State private var model: AuthViewModel

    init(model: AuthViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("common.appTitle")
                        .font(.largeTitle.bold())
                        .foregroundStyle(AppColors.primary)
                    Text("common.subtitle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                Picker("auth.mode", selection: $model.mode) {
                    Text("auth.login").tag(AuthViewModel.Mode.login)
                    Text("auth.signUp").tag(AuthViewModel.Mode.signUp)
                }
                .pickerStyle(.segmented)

                if let message = model.bannerMessage {
                    ErrorBanner(message: message) { model.bannerMessage = nil }
                }

                switch model.mode {
                case .login: LoginForm(model: model)
                case .signUp: SignUpForm(model: model)
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppColors.background)
    }
}

#Preview {
    AuthView(model: AuthViewModel(api: StubAPIClient(), session: SessionStore(tokenStore: InMemoryTokenStore())))
}
```

- [ ] **Step 7: Build and run the unit suite**

Run: `xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet`
Expected: `** BUILD SUCCEEDED **` with no Swift 6 concurrency errors.
Then: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests -quiet`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(auth): add theme, form components and auth screen" -m "<trailer>"
```

---

### Task 10: Dashboard view model

**Files:**
- Create: `GerFin/Features/Dashboard/LoadState.swift`, `GerFin/Features/Dashboard/DashboardViewModel.swift`
- Test: `GerFinTests/DashboardViewModelTests.swift`

**Interfaces:**
- Consumes: `APIClient`, `Endpoints`, `APIError`, models (Task 4); `StubAPIClient` (Task 7); `SessionStore`, `InMemoryTokenStore` (Task 5).
- Produces:
  - `enum LoadState<Value: Sendable>: Sendable { case idle, loading, loaded(Value), failed(String); var value: Value?; var isPlaceholder: Bool; var errorMessage: String? }` (+ `Equatable` when `Value: Equatable`)
  - `struct BudgetLeft: Equatable, Sendable { let amount: Double; let currency: String }`
  - ```swift
    @MainActor @Observable final class DashboardViewModel {
        static let recentLimit = 5
        private(set) var netWorth: LoadState<NetWorth>
        private(set) var cashFlow: LoadState<CashFlow>
        private(set) var budgetLeft: LoadState<BudgetLeft?>   // .loaded(nil) = no overall monthly budget
        private(set) var recentTransactions: LoadState<[Transaction]>
        var baseCurrency: String
        init(api: any APIClient, session: SessionStore)
        func load() async
        func loadNetWorth() async; func loadCashFlow() async; func loadBudgetLeft() async; func loadRecentTransactions() async
        func logout()
    }
    ```

- [ ] **Step 1: Write the failing tests `GerFinTests/DashboardViewModelTests.swift`**

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct DashboardViewModelTests {
    private let api: StubAPIClient
    private let session: SessionStore
    private let model: DashboardViewModel

    init() {
        let api = StubAPIClient()
        let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
        self.api = api
        self.session = session
        self.model = DashboardViewModel(api: api, session: session)
    }

    private func requestCount(_ path: String) -> Int {
        api.requests.filter { $0.path == path }.count
    }

    @Test func startsIdleWithVNDDefault() {
        #expect(model.netWorth == .idle)
        #expect(model.recentTransactions.isPlaceholder)
        #expect(model.baseCurrency == "VND")
    }

    @Test func loadsEveryCard() async {
        await model.load()

        #expect(model.netWorth == .loaded(NetWorth(total: 25_430_000, baseCurrency: "VND")))
        #expect(model.cashFlow.value?.actual == CashFlowSummary(income: 8_500_000, expense: 6_200_000, net: 2_300_000))
        #expect(model.budgetLeft == .loaded(BudgetLeft(amount: 1_800_000, currency: "VND")))
        #expect(model.recentTransactions.value?.map(\.id) == ["t1", "t2", "t3", "t4", "t5"])
    }

    @Test func baseCurrencyComesFromNetWorth() async {
        api.setReply(.json(#"{"total":10,"baseCurrency":"USD","accounts":[]}"#), for: "reports/net-worth")
        await model.loadNetWorth()
        #expect(model.baseCurrency == "USD")
    }

    @Test func keepsOnlyFiveNewestTransactions() async {
        let rows = (1...7).map {
            #"{"id":"n\#($0)","type":"expense","amount":1,"description":"x","transactionDate":"2026-10-0\#($0)T00:00:00Z","baseCurrency":"VND"}"#
        }
        api.setReply(.json("[" + rows.joined(separator: ",") + "]"), for: "transactions")

        await model.loadRecentTransactions()

        #expect(model.recentTransactions.value?.map(\.id) == ["n1", "n2", "n3", "n4", "n5"])
    }

    @Test func oneFailingCardDoesNotAffectOthers() async {
        api.setReply(.failure(.server(status: 500, message: "boom")), for: "reports/net-worth")

        await model.load()

        #expect(model.netWorth == .failed("boom"))
        #expect(model.cashFlow.value != nil)
        #expect(model.budgetLeft.value != nil)
        #expect(model.recentTransactions.value != nil)
    }

    @Test func noOverallBudgetLoadsNilWithoutDetailRequest() async {
        api.setReply(.json(#"[{"id":"b9","categoryId":"c1","periodType":"monthly","isActive":true}]"#), for: "budgets")

        await model.loadBudgetLeft()

        #expect(model.budgetLeft == .loaded(nil))
        #expect(requestCount("budgets/b9") == 0)
    }

    @Test func budgetDetailFailureFailsBudgetCard() async {
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "budgets/b1")

        await model.loadBudgetLeft()

        #expect(model.budgetLeft == .failed("Connection error. Please check your internet connection."))
    }

    @Test func retryReloadsOnlyThatCard() async {
        api.setReply(.failure(.server(status: 500, message: "boom")), for: "reports/net-worth")
        await model.load()
        api.setReply(.json(#"{"total":1,"baseCurrency":"VND","accounts":[]}"#), for: "reports/net-worth")

        await model.loadNetWorth()

        #expect(model.netWorth == .loaded(NetWorth(total: 1, baseCurrency: "VND")))
        #expect(requestCount("reports/net-worth") == 2)
        #expect(requestCount("reports/cash-flow") == 1)
        #expect(requestCount("transactions") == 1)
    }

    @Test func refreshKeepsLoadedValueVisibleUntilReplaced() async {
        await model.load()
        await model.load()
        #expect(model.netWorth.isPlaceholder == false)
        #expect(model.netWorth.value != nil)
    }

    @Test func logoutClearsSession() {
        model.logout()
        #expect(session.isAuthenticated == false)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/DashboardViewModelTests -quiet`
Expected: FAIL — `cannot find 'DashboardViewModel' in scope`.

- [ ] **Step 3: Implement `GerFin/Features/Dashboard/LoadState.swift`**

```swift
import Foundation

enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Value)
    case failed(String)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    /// True before the first value arrives (show a redacted skeleton).
    var isPlaceholder: Bool {
        switch self {
        case .idle, .loading: true
        case .loaded, .failed: false
        }
    }

    var errorMessage: String? {
        if case .failed(let message) = self { message } else { nil }
    }
}

extension LoadState: Equatable where Value: Equatable {}

struct BudgetLeft: Equatable, Sendable {
    let amount: Double
    let currency: String
}
```

- [ ] **Step 4: Implement `GerFin/Features/Dashboard/DashboardViewModel.swift`**

```swift
import Foundation
import Observation

@MainActor
@Observable
final class DashboardViewModel {
    static let recentLimit = 5

    private(set) var netWorth: LoadState<NetWorth> = .idle
    private(set) var cashFlow: LoadState<CashFlow> = .idle
    private(set) var budgetLeft: LoadState<BudgetLeft?> = .idle
    private(set) var recentTransactions: LoadState<[Transaction]> = .idle

    @ObservationIgnored private let api: any APIClient
    @ObservationIgnored private let session: SessionStore

    init(api: any APIClient, session: SessionStore) {
        self.api = api
        self.session = session
    }

    /// Cash flow has no currency field, so amounts use the net-worth base currency.
    var baseCurrency: String { netWorth.value?.baseCurrency ?? "VND" }

    func load() async {
        async let netWorthLoad: Void = loadNetWorth()
        async let cashFlowLoad: Void = loadCashFlow()
        async let budgetLoad: Void = loadBudgetLeft()
        async let transactionsLoad: Void = loadRecentTransactions()
        _ = await (netWorthLoad, cashFlowLoad, budgetLoad, transactionsLoad)
    }

    func loadNetWorth() async {
        await fetch(\.netWorth) { [api] in try await api.send(Endpoints.netWorth()) }
    }

    func loadCashFlow() async {
        await fetch(\.cashFlow) { [api] in try await api.send(Endpoints.cashFlow()) }
    }

    func loadBudgetLeft() async {
        await fetch(\.budgetLeft) { [api] in
            let budgets = try await api.send(Endpoints.budgets())
            guard let overall = budgets.first(where: \.isOverallMonthly) else { return nil as BudgetLeft? }
            let detail = try await api.send(Endpoints.budget(id: overall.id))
            return BudgetLeft(amount: detail.progress.remaining, currency: detail.currency)
        }
    }

    func loadRecentTransactions() async {
        await fetch(\.recentTransactions) { [api] in
            Array(try await api.send(Endpoints.monthTransactions()).prefix(Self.recentLimit))
        }
    }

    func logout() {
        session.logout()
    }

    private func fetch<Value: Sendable>(
        _ keyPath: ReferenceWritableKeyPath<DashboardViewModel, LoadState<Value>>,
        _ operation: () async throws -> Value
    ) async {
        if self[keyPath: keyPath].value == nil {
            self[keyPath: keyPath] = .loading
        }
        do {
            self[keyPath: keyPath] = .loaded(try await operation())
        } catch let error as APIError {
            self[keyPath: keyPath] = .failed(error.userMessage)
        } catch {
            self[keyPath: keyPath] = .failed(String(localized: "errors.unexpected"))
        }
    }
}
```

Note: for `budgetLeft`, `value` is `BudgetLeft??`; `.loaded(nil)` gives `.some(nil)`, so a refresh does not flash back to the skeleton.

- [ ] **Step 5: Run tests to verify they pass**

Run: same as Step 2. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(dashboard): add dashboard view model with per-card loading" -m "<trailer>"
```

---

### Task 11: Dashboard screen

**Files:**
- Create: `GerFin/Shared/Views/InlineErrorView.swift`
- Create: `GerFin/Features/Dashboard/BalanceCard.swift`, `MonthSummaryCard.swift`, `QuickActionsCard.swift`, `TransactionRow.swift`, `RecentTransactionsCard.swift`, `DashboardView.swift`

**Interfaces:**
- Consumes: `DashboardViewModel`, `LoadState`, `BudgetLeft` (Task 10); `Formatters`, `CategoryIcon` (Task 3); `AppColors`, `cardStyle()` (Task 9); models (Task 4); `StubAPIClient` (Task 7).
- Produces: `struct DashboardView: View { init(model: DashboardViewModel) }`. Accessibility: nav title "Dashboard", menu `dashboard.accountMenu` containing "Logout".

- [ ] **Step 1: Implement `GerFin/Shared/Views/InlineErrorView.swift`**

```swift
import SwiftUI

/// Error line + retry for a single dashboard card. Colours inherit from the caller.
struct InlineErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.footnote)
            Button("common.retry", action: retry)
                .font(.footnote.bold())
        }
    }
}
```

- [ ] **Step 2: Implement `BalanceCard.swift`**

```swift
import SwiftUI

struct BalanceCard: View {
    let state: LoadState<NetWorth>
    let monthNet: Double?
    let currency: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("dashboard.totalBalance")
                .font(.headline.weight(.medium))

            if let message = state.errorMessage {
                InlineErrorView(message: message, retry: retry)
                    .tint(.white)
            } else {
                Text(Formatters.currency(state.value?.total ?? 0, code: currency))
                    .font(.system(size: 32, weight: .bold))
                    .redacted(reason: state.isPlaceholder ? .placeholder : [])

                if let monthNet {
                    Label {
                        Text("dashboard.thisMonthChange \(Formatters.signedCurrency(monthNet, code: currency, positive: monthNet >= 0))")
                    } icon: {
                        Image(systemName: monthNet >= 0 ? "arrow.up.right" : "arrow.down.right")
                    }
                    .font(.subheadline)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [AppColors.primary, AppColors.primary.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }
}
```

- [ ] **Step 3: Implement `MonthSummaryCard.swift`**

```swift
import SwiftUI

struct MonthSummaryCard: View {
    let cashFlow: LoadState<CashFlow>
    let budgetLeft: LoadState<BudgetLeft?>
    let currency: String
    let retryCashFlow: () -> Void
    let retryBudget: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.thisMonth")
                .font(.headline)

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    SummaryItem(title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                                value: amount(\.income), isPlaceholder: cashFlow.isPlaceholder)
                    SummaryItem(title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                                value: amount(\.expense), isPlaceholder: cashFlow.isPlaceholder)
                }
                GridRow {
                    SummaryItem(title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                                value: amount(\.net), isPlaceholder: cashFlow.isPlaceholder)
                    SummaryItem(title: "dashboard.budgetLeft", systemImage: "wallet.bifold", color: AppColors.budget,
                                value: budgetText, isPlaceholder: budgetLeft.isPlaceholder)
                }
            }

            if let message = cashFlow.errorMessage {
                InlineErrorView(message: message, retry: retryCashFlow)
                    .foregroundStyle(.secondary)
            }
            if let message = budgetLeft.errorMessage {
                InlineErrorView(message: message, retry: retryBudget)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private func amount(_ keyPath: KeyPath<CashFlowSummary, Double>) -> String? {
        cashFlow.value.map { Formatters.currency($0.actual[keyPath: keyPath], code: currency) }
    }

    private var budgetText: String? {
        guard let loaded = budgetLeft.value else { return nil }
        guard let budget = loaded else { return "—" }
        return Formatters.currency(budget.amount, code: budget.currency)
    }
}

private struct SummaryItem: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    let value: String?
    let isPlaceholder: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)
                .padding(12)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? (isPlaceholder ? "₫0,000,000" : "—"))
                .font(.subheadline.bold())
                .redacted(reason: isPlaceholder ? .placeholder : [])
        }
        .frame(maxWidth: .infinity)
    }
}
```

- [ ] **Step 4: Implement `QuickActionsCard.swift`**

```swift
import SwiftUI

/// Placeholder actions, matching the Flutter app (no-ops for now).
struct QuickActionsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.quickActions")
                .font(.headline)
            HStack(alignment: .top) {
                QuickAction(title: "dashboard.addIncome", systemImage: "plus", color: AppColors.income)
                QuickAction(title: "dashboard.addExpense", systemImage: "minus", color: AppColors.expense)
                QuickAction(title: "dashboard.transfer", systemImage: "arrow.left.arrow.right", color: AppColors.savings)
                QuickAction(title: "dashboard.viewReports", systemImage: "doc.text", color: AppColors.budget)
            }
        }
        .cardStyle()
    }
}

private struct QuickAction: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color

    var body: some View {
        Button {} label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 52, height: 52)
                    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                Text(title)
                    .font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
```

- [ ] **Step 5: Implement `TransactionRow.swift` and `RecentTransactionsCard.swift`**

```swift
import SwiftUI

struct TransactionRow: View {
    let transaction: Transaction

    private var color: Color { transaction.isIncome ? AppColors.income : AppColors.expense }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: CategoryIcon.symbol(for: transaction.category?.name))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.description)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(transaction.category?.name ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.signedCurrency(transaction.amount, code: transaction.currency, positive: transaction.isIncome))
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                Text(Formatters.date(transaction.transactionDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}

extension Transaction {
    static let placeholder = Transaction(
        id: "placeholder", type: .expense, amount: 100_000, description: "Placeholder transaction",
        transactionDate: .now, category: Category(name: "Category"), account: nil, baseCurrency: "VND"
    )
}
```

```swift
import SwiftUI

struct RecentTransactionsCard: View {
    let state: LoadState<[Transaction]>
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("dashboard.recentTransactions")
                    .font(.headline)
                Spacer()
                Button("dashboard.viewAll") {}
                    .font(.subheadline)
                    .foregroundStyle(AppColors.primary)
            }

            switch state {
            case .idle, .loading:
                ForEach(0..<3, id: \.self) { _ in
                    TransactionRow(transaction: .placeholder)
                }
                .redacted(reason: .placeholder)
            case .failed(let message):
                InlineErrorView(message: message, retry: retry)
                    .foregroundStyle(.secondary)
            case .loaded(let transactions) where transactions.isEmpty:
                Text("dashboard.noTransactions")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            case .loaded(let transactions):
                ForEach(Array(transactions.enumerated()), id: \.element.id) { index, transaction in
                    if index > 0 { Divider() }
                    TransactionRow(transaction: transaction)
                }
            }
        }
        .cardStyle()
    }
}
```

- [ ] **Step 6: Implement `DashboardView.swift`**

```swift
import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel

    init(model: DashboardViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("dashboard.welcome")
                            .font(.title2.bold())
                        Text("dashboard.overview")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 8)

                    BalanceCard(state: model.netWorth, monthNet: model.cashFlow.value?.actual.net,
                                currency: model.baseCurrency) {
                        Task { await model.loadNetWorth() }
                    }

                    MonthSummaryCard(cashFlow: model.cashFlow, budgetLeft: model.budgetLeft,
                                     currency: model.baseCurrency,
                                     retryCashFlow: { Task { await model.loadCashFlow() } },
                                     retryBudget: { Task { await model.loadBudgetLeft() } })

                    QuickActionsCard()

                    RecentTransactionsCard(state: model.recentTransactions) {
                        Task { await model.loadRecentTransactions() }
                    }
                }
                .padding(16)
                .padding(.bottom, 72)
            }
            .background(AppColors.background)
            .refreshable { await model.load() }
            .task { await model.load() }
            .navigationTitle("dashboard.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {} label: { Image(systemName: "bell") }
                        .accessibilityLabel(Text("dashboard.notifications"))
                    Menu {
                        Button("auth.logout", role: .destructive) { model.logout() }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                    .accessibilityLabel(Text("dashboard.account"))
                    .accessibilityIdentifier("dashboard.accountMenu")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button {} label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(AppColors.primary, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }
                .accessibilityLabel(Text("dashboard.add"))
                .padding(24)
            }
        }
    }
}

#Preview {
    DashboardView(model: DashboardViewModel(api: StubAPIClient(), session: SessionStore(tokenStore: InMemoryTokenStore(token: "t"))))
}
```

- [ ] **Step 7: Build and run the unit suite**

Run: `xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet` → `** BUILD SUCCEEDED **`.
Then: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests -quiet` → `** TEST SUCCEEDED **`.

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(dashboard): add dashboard screen and cards" -m "<trailer>"
```

---

### Task 12: App wiring, end-to-end UI test, docs

**Files:**
- Create: `GerFin/App/RootView.swift`, `GerFinUITests/LoginFlowTests.swift`, `CLAUDE.md`, `README.md`
- Modify: `GerFin/App/GerFinApp.swift` (replace placeholder)

**Interfaces:**
- Consumes: `AppEnvironment` (Task 7), `AuthView`, `AuthViewModel` (Tasks 8–9), `DashboardView`, `DashboardViewModel` (Tasks 10–11), `AppColors` (Task 9).
- Produces: the runnable app.

- [ ] **Step 1: Write the failing UI test `GerFinUITests/LoginFlowTests.swift`**

```swift
import XCTest

final class LoginFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI"]
        app.launch()
    }

    @MainActor
    func testLoginShowsDashboardAndLogout() {
        let email = app.textFields["login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("demo@gerfin.app")

        let password = app.secureTextFields["login.password"]
        password.tap()
        password.typeText("secret123")

        app.buttons["login.submit"].tap()
        dismissSavePasswordPromptIfShown()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["₫25,430,000"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Grocery Shopping"].exists)

        app.buttons["dashboard.accountMenu"].tap()
        app.buttons["Logout"].tap()

        XCTAssertTrue(app.textFields["login.email"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testInvalidEmailShowsFieldError() {
        let email = app.textFields["login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("not-an-email")

        app.buttons["login.submit"].tap()

        XCTAssertTrue(app.staticTexts["Please enter a valid email"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Please enter your password"].exists)
    }

    private func dismissSavePasswordPromptIfShown() {
        let notNow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Not Now"]
        if notNow.waitForExistence(timeout: 2) { notNow.tap() }
    }
}
```

- [ ] **Step 2: Run the UI test to verify it fails**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinUITests/LoginFlowTests -quiet`
Expected: FAIL — `login.email` never appears (the app still shows the Task 1 placeholder).

- [ ] **Step 3: Implement `GerFin/App/RootView.swift`**

```swift
import SwiftUI

/// Auth gate: replaces Flutter's AuthGuard + go_router redirect.
struct RootView: View {
    let environment: AppEnvironment

    var body: some View {
        Group {
            if environment.session.isAuthenticated {
                DashboardView(model: DashboardViewModel(api: environment.api, session: environment.session))
            } else {
                AuthView(model: AuthViewModel(api: environment.api, session: environment.session))
            }
        }
        .animation(.default, value: environment.session.isAuthenticated)
        .tint(AppColors.primary)
    }
}
```

- [ ] **Step 4: Replace `GerFin/App/GerFinApp.swift`**

```swift
import SwiftUI

@main
struct GerFinApp: App {
    private let environment: AppEnvironment

    init() {
        environment = AppEnvironment.make()
    }

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
        }
    }
}
```

- [ ] **Step 5: Run the whole suite**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet`
Expected: `** TEST SUCCEEDED **` — all unit tests, `LaunchTests`, and both `LoginFlowTests`.
If `app.buttons["Logout"]` is not found, inspect with `print(app.debugDescription)` after opening the menu and use the element type it reports (e.g. `app.menuItems["Logout"]`) — do not remove the assertion.

- [ ] **Step 6: Write `CLAUDE.md`**

````markdown
# GerFin Swift App — Claude Development Guide

Native SwiftUI rebuild of `../ger_fin_app` (Flutter), backed by the Go API in `../ger_fin_api`.
Design: `docs/superpowers/specs/2026-10-06-ger-fin-app-swift-design.md`.

## Stack
- iOS 26.0+, iPhone only, Swift 6 language mode, Xcode 26.2+
- SwiftUI + Observation; no third-party dependencies
- Swift Testing (unit), XCTest (UI)

## Structure
```
GerFin/App        entry point, RootView (auth gate), AppEnvironment (composition root)
GerFin/Core       Network (APIClient, LiveAPIClient, StubAPIClient, Endpoints), Storage, Theme, Utils
GerFin/Features   Auth/, Dashboard/ — view + @Observable @MainActor view model per feature
GerFin/Shared     Models (Codable DTOs), Session (SessionStore), Views (reusable components)
GerFin/Resources  Localizable.xcstrings, Assets.xcassets
Config/           Dev/Prod xcconfig + Info plists (API_BASE_URL)
```
The project uses file-system synchronized folders: new files under `GerFin/`, `GerFinTests/`
or `GerFinUITests/` are picked up automatically — never edit `project.pbxproj` to add files.

## Conventions
- Swift API Design Guidelines; one primary type per file, named after the type.
- All user-facing text uses keys in `Localizable.xcstrings`: `common.*`, `auth.*`,
  `dashboard.*`, `errors.*`, `validation.*`. No literal UI strings.
- Every error from `APIClient.send` is an `APIError`; show `error.userMessage`.
- View models are tested against `StubAPIClient`; network code against `StubURLProtocol`.
- TDD: write the failing test first.
- Git: Conventional Commits (`type(scope): subject`, imperative, ≤ 72 chars).

## Commands
```bash
export DEST='platform=iOS Simulator,name=iPhone 17'   # any iOS 26+ simulator
xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/<Suite> -quiet
```

## API
- Base URL from `Config/Dev.xcconfig` / `Prod.xcconfig` (`http:/$()/…` — `//` starts an xcconfig comment).
- All endpoints live under `/api/v1`; run `ger_fin_api` locally on port 3000 for live testing.
- Launch argument `-uiTestStubAPI` runs the app against canned data with an in-memory session.
````

- [ ] **Step 7: Write `README.md`**

````markdown
# GerFin (Swift)

Native iOS client for GerFin personal finance — SwiftUI port of `ger_fin_app`.

## Requirements
- Xcode 26.2+ with an iOS 26 simulator (or a device on iOS 26+)
- `ger_fin_api` running locally (`http://localhost:3000/api/v1`) for live data

## Run
1. `open GerFin.xcodeproj`
2. Select the **GerFin** scheme and a simulator, then Run.
   - To run on a device, set your team under *Signing & Capabilities*.
   - To use canned data without the API, add `-uiTestStubAPI` under *Scheme → Run → Arguments*.

## Configure
- Debug → `Config/Dev.xcconfig`, Release → `Config/Prod.xcconfig`.
- Set the production host in `Prod.xcconfig` (`API_BASE_URL = https:/$()/<host>/api/v1`).

## Test
```bash
xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17'
```
````

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(app): wire auth gate and add end-to-end UI test" -m "Add RootView switching between auth and dashboard, project docs." -m "<trailer>"
```

- [ ] **Step 9: Manual check against the live API (only if `ger_fin_api` already serves `/api/v1`)**

Start `ger_fin_api`, run the app in the simulator (Debug), sign up a new user, confirm the dashboard loads (zeros/"—"/"No transactions this month" are expected for a new user), pull to refresh, log out, relaunch and confirm the session persisted before logout. Report the result; if the API still has no `/api/v1` prefix, report that and skip this step.
