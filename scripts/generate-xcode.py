"""Generate a minimal, reviewable Xcode project; no third-party generator needed."""
from pathlib import Path
p = Path(__file__).resolve().parents[1] / 'iosApp/FitCheck.xcodeproj/project.pbxproj'
p.write_text('''// !$*UTF8*$!
{
 archiveVersion = 1; classes = {}; objectVersion = 56;
 objects = {
 A00000000000000000000001 = {isa = PBXProject; buildConfigurationList = A00000000000000000000002; compatibilityVersion = "Xcode 14.0"; mainGroup = A00000000000000000000003; productRefGroup = A00000000000000000000004; projectDirPath = ""; projectRoot = ""; targets = (A00000000000000000000005,); };
 A00000000000000000000002 = {isa = XCConfigurationList; buildConfigurations = (A00000000000000000000006,A00000000000000000000007,); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };
 A00000000000000000000003 = {isa = PBXGroup; children = (A00000000000000000000008,A00000000000000000000020,A00000000000000000000022,A00000000000000000000024,A00000000000000000000026,A00000000000000000000028,A00000000000000000000004,); sourceTree = "<group>"; };
 A00000000000000000000004 = {isa = PBXGroup; children = (A00000000000000000000009,); name = Products; sourceTree = "<group>"; };
 A00000000000000000000005 = {isa = PBXNativeTarget; buildConfigurationList = A00000000000000000000010; buildPhases = (A00000000000000000000011,); buildRules = (); dependencies = (); name = FitCheck; productName = FitCheck; productReference = A00000000000000000000009; productType = "com.apple.product-type.application"; };
 A00000000000000000000006 = {isa = XCBuildConfiguration; buildSettings = {SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0;}; name = Debug; };
 A00000000000000000000007 = {isa = XCBuildConfiguration; buildSettings = {SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0;}; name = Release; };
 A00000000000000000000008 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = FitCheckApp.swift; sourceTree = "<group>"; };
 A00000000000000000000020 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = RoomCaptureController.swift; sourceTree = "<group>"; };
 A00000000000000000000022 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = RoomPersistence.swift; sourceTree = "<group>"; };
 A00000000000000000000024 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = RetailerService.swift; sourceTree = "<group>"; };
 A00000000000000000000026 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ShoppingAgent.swift; sourceTree = "<group>"; };
 A00000000000000000000028 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = FloorPlanCanvas.swift; sourceTree = "<group>"; };
 A00000000000000000000009 = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FitCheck.app; sourceTree = BUILT_PRODUCTS_DIR; };
 A00000000000000000000010 = {isa = XCConfigurationList; buildConfigurations = (A00000000000000000000012,A00000000000000000000013,); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };
 A00000000000000000000011 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A00000000000000000000014,A00000000000000000000021,A00000000000000000000023,A00000000000000000000025,A00000000000000000000027,A00000000000000000000029,); runOnlyForDeploymentPostprocessing = 0; };
 A00000000000000000000014 = {isa = PBXBuildFile; fileRef = A00000000000000000000008; };
 A00000000000000000000021 = {isa = PBXBuildFile; fileRef = A00000000000000000000020; };
 A00000000000000000000023 = {isa = PBXBuildFile; fileRef = A00000000000000000000022; };
 A00000000000000000000025 = {isa = PBXBuildFile; fileRef = A00000000000000000000024; };
 A00000000000000000000027 = {isa = PBXBuildFile; fileRef = A00000000000000000000026; };
 A00000000000000000000029 = {isa = PBXBuildFile; fileRef = A00000000000000000000028; };
 A00000000000000000000012 = {isa = XCBuildConfiguration; buildSettings = {PRODUCT_BUNDLE_IDENTIFIER = dev.fitcheck.prototype; PRODUCT_NAME = "$(TARGET_NAME)"; INFOPLIST_KEY_CFBundleDisplayName = "RoomWise"; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_NSCameraUsageDescription = "RoomWise uses the camera and LiDAR to scan your room for furniture dimension previews."; INFOPLIST_KEY_UILaunchScreen_Generation = YES; INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES; CODE_SIGN_STYLE = Automatic; TARGETED_DEVICE_FAMILY = "1,2"; SWIFT_OPTIMIZATION_LEVEL = "-Onone";}; name = Debug; };
 A00000000000000000000013 = {isa = XCBuildConfiguration; buildSettings = {PRODUCT_BUNDLE_IDENTIFIER = dev.fitcheck.prototype; PRODUCT_NAME = "$(TARGET_NAME)"; INFOPLIST_KEY_CFBundleDisplayName = "RoomWise"; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_NSCameraUsageDescription = "RoomWise uses the camera and LiDAR to scan your room for furniture dimension previews."; INFOPLIST_KEY_UILaunchScreen_Generation = YES; INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES; CODE_SIGN_STYLE = Automatic; TARGETED_DEVICE_FAMILY = "1,2";}; name = Release; };
 }; rootObject = A00000000000000000000001;
}
''')
text = p.read_text()
text = text.replace('buildPhases = (A00000000000000000000011,);', 'buildPhases = (A00000000000000000000015,A00000000000000000000011,);')
text = text.replace('PRODUCT_BUNDLE_IDENTIFIER =', 'ALWAYS_SEARCH_USER_PATHS = NO; ENABLE_USER_SCRIPT_SANDBOXING = NO; KOTLIN_TARGET = iosArm64; "KOTLIN_TARGET[sdk=iphonesimulator*]" = iosSimulatorArm64; FRAMEWORK_SEARCH_PATHS = "$(SRCROOT)/../shared/build/bin/$(KOTLIN_TARGET)/$(CONFIGURATION:lower)Framework"; OTHER_LDFLAGS = ("$(inherited)", "-framework", FitCheckShared, "-lsqlite3"); INFOPLIST_KEY_UIRequiresFullScreen = YES; PRODUCT_BUNDLE_IDENTIFIER =')
text = text.replace(' }; rootObject =', ''' A00000000000000000000015 = {isa = PBXShellScriptBuildPhase; buildActionMask = 2147483647; files = (); inputPaths = (); outputPaths = (); runOnlyForDeploymentPostprocessing = 0; shellPath = /bin/sh; shellScript = "sh \\"$SRCROOT/../scripts/framework-for-xcode.sh\\""; alwaysOutOfDate = 1; };
 }; rootObject =''')
p.write_text(text)
