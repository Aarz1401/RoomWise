# RoomWise Validation Record

## Current Verified Baseline

### 1. Automated Tests Passed
- **Kotlin Multiplatform Shared Tests (`:shared:jvmTest`)**: 9 tests passing.
  - Dimension parsing and units validation
  - Rotated extents and bounding calculations
  - Full-footprint boundary containment
  - Rotated overlap and collision checks
  - Concave boundary intrusion detection
  - Incomplete scan boundary handling and scan quality classification (`COMPLETE`, `PARTIAL`, `UNUSABLE`)
  - Room round-trip encoding and decoding
  - RoomPlan transform/yaw calculations
  - Budget checks, missing prices, package vs assembled dimensions
- **Desktop Shopping Tests (`:desktop:test`)**: 8 tests passing.
  - Deterministic product fact extraction
  - Package dimension rejection
  - Conflicting price/size handling
  - Unknown comfort status
  - Retailer URL domain constraints
  - Per-store failure isolation
  - Search cancellation
  - Koog agent tool registry and bounded execution
- **Desktop UI Smoke Tests (`:desktop:test`)**: 2 tests passing.
  - Offscreen Compose rendering and snapshot test (`desktop/build/ui-smoke.png`)
- **iOS Unit Tests (`FitCheckTests` target via XCTest on iOS Simulator)**: 13 tests passing.
  - Case-insensitive chair matching (`chair`, `Chair`, `OFFICE CHAIR`, Arabic `كرسي`, non-chair rejection)
  - Retailer domain constraints and exact product URL retention
  - Sample homepage behavior (homepage URLs never accepted as product listings)
  - Persisted fixture and live product provenance (`FIXTURE`, `LIVE`, `SAVED_LIVE`)
  - Zero-result live search surviving relaunch without demo resurrection
  - Missing credentials validation and actionable error messages
  - Stale request callback isolation
  - Production scan cancellation and lifecycle guards
  - Scan quality classification (two-wall scan classified as `PARTIAL` with boundary fit withheld; closed scan classified as `COMPLETE`)
  - New room recenter behavior (resets chair pose from stale/outside position into valid bounds)
  - Corrupt persisted room/product recovery
  - CredentialStore Keychain operations (save, load, clear)
  - Secret leakage regression (fake keys never leaked into serialized room, products, or session JSON)
- **Unsigned iPhone Device Target**: Compiled cleanly against iOS SDK for `iphoneos`.

### 2. Physical Device Status (Aadil's iPhone 16 Pro)
- RoomPlan scan lifecycle was executed on hardware and produced a scan.
- The captured scan contains 2 walls, 0 openings, 3 detected objects, and `boundaryComplete = false`.
- The scan quality engine correctly classifies this as `PARTIAL` and withholds boundary fit.
- The chair pose is automatically recentered to prevent off-canvas disappearance.
- Local Keychain credential storage (`CredentialStore`) is configured using `dev.fitcheck.prototype.credentials`.

### 3. Live Provider Status (Unverified - Requires User Credentials)
- Natural language agent and Tavily retailer retrieval require private user credentials.
- No live application credentials are hardcoded or tracked in the repository.
- A deterministic fallback parser is provided on iOS when OpenAI is unconfigured or unavailable, allowing live Tavily retailer queries to proceed.
