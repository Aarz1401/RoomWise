# RoomWise

An interior planning and chair fit-checking product: scan a room with native Apple RoomPlan on a LiDAR iPhone, inspect the captured room in 3D, place a dimensionally scaled chair in real AR, compare candidates on iPhone or Compose Desktop, and verify fit against detected walls and furniture.

## Architecture

RoomWise is built as a Kotlin Multiplatform project paired with native platform frontends:

- **Shared Kotlin Module (`shared`)**:
  - Room geometry, tolerant boundary reconstruction, and collision detection.
  - Scan quality classification (`COMPLETE`, `PARTIAL`, `UNUSABLE`).
  - Initial and recenter placement calculations.
  - Retailer URL domain constraints and validation (`Retailer.accepts(url:)`).
  - Conservative, deterministic product fact extraction.
  - Product provenance tracking (`FIXTURE`, `LIVE`, `SAVED_LIVE`).
- **iPhone App (`iosApp`)**:
  - Native Apple RoomPlan LiDAR scanning with lifecycle safeguards and quality evaluation.
  - Dimensionally scaled 3D room view plus real ARKit horizontal-plane placement for a chair on supported physical iPhones. The Simulator provides an explicitly labelled 3D rehearsal because it has no camera/LiDAR world tracking.
  - Native Swift shopping orchestration with deterministic fallback if OpenAI is unavailable.
  - On-device secure Keychain credential storage (`CredentialStore`) using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
  - AirDrop / Files export of validated room JSON.
- **Desktop App (`desktop`)**:
  - Compose Multiplatform 3D room projection and comparison tables.
  - Room JSON import.
  - Koog AI shopping agent loop with natural language tool execution.

## Start here

### Desktop App
```sh
sh scripts/run-desktop.sh
```

### Verification Scripts
```sh
sh scripts/check.sh       # Shared JVM tests, desktop shopping tests, Koog registry, UI smoke tests
sh scripts/check-ios.sh   # Unsigned iPhone device target build + 13 XCTest suite on simulator
```

## Physical iPhone: Scan → Review → Shop & Fit

1. Open `iosApp/FitCheck.xcodeproj` in Xcode. Simulator builds use `dev.fitcheck.app`; physical-device builds use the existing `dev.fitcheck.prototype` identifier. If necessary, select the Apple Team that owns `dev.fitcheck.prototype` once in **Signing & Capabilities**.
2. Connect a LiDAR-equipped iPhone (e.g. iPhone 16 Pro), trust the Mac, and enable Developer Mode.
3. Build and run on the connected device.
4. Grant camera access. Tap **Start room scan**, scan all walls, openings, and furniture, then tap **Finish scan**.
5. **Quality Review**: Complete rooms with closed boundaries allow full fit verification. Partial scans (e.g. 2 walls) show a clear warning and allow partial visualization without claiming boundary fit.
6. **Shopping & Placement**: Search for chairs directly on the phone or use saved fixtures. Use the 3D room view for geometry, then tap **AR Preview**, move the phone until it finds the floor, and tap to place the dimensionally scaled chair. Provenance badges clearly indicate `SAMPLE DATA`, `LIVE RESULTS`, or `SAVED LIVE RESULTS`.
7. **Connections**: In an exact Debug build, a complete credential pair from the repository's `config.local.properties` is authoritative, so a fresh clone can run with no key entry and stale device Keychain values cannot break the demo. Release and other non-Debug builds generate a nil-only repository fallback and use device Keychain credentials. Keys are never written to exported rooms or logs.

## Verification Status

- **Automated Tests**:
  - Shared Kotlin JVM tests: 9 passed
  - Desktop shopping tests: 8 passed
  - Desktop UI smoke tests: 2 passed
  - iOS XCTest suite: 16 passed (`FitCheckTests` target on simulator)
  - Unsigned iPhone device target: build succeeded
- **Physical Device**:
  - RoomPlan scanning and export verified on Aadil's iPhone 16 Pro.
  - Two-wall incomplete scan verified as `PARTIAL` with boundary fit withheld.
  - Selected chair recentering verified to prevent off-canvas disappearance.
- **Live Provider Status**:
  - This hackathon checkout intentionally tracks shared OpenAI and Tavily demo credentials in `config.local.properties`. Anyone with repository access can recover and use them. Rotate/remove them before making the repository public or after the demo.
