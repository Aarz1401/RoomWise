# FitCheck

A hackathon prototype: scan a real room with native Apple RoomPlan, share a versioned JSON file, then compare chairs and preview their dimensions in a Compose desktop floor plan.

## Start here

```sh
sh scripts/run-desktop.sh
```

Click **Load saved demo** for an immediately usable, visibly labelled synthetic room and three synthetic product listings. Drag the teal chair, rotate it, move it onto the desk or outside the L-shaped boundary, and select **Enter size** on the Temu fixture. Nothing in saved mode calls an external provider.

The project started from an empty repository. No existing application was replaced.

## Requirements and builds

- macOS; JDK 17+ for desktop. The scripts default to the JBR 25 runtime found in this machine's IntelliJ installation. Set `JAVA_HOME` for another installation. Gradle 9.3 supports the installed Java 25 runtime.
- Pinned, compiled stack: Kotlin 2.3.21, Compose Multiplatform 1.11.1, Koog 1.2.0, serialization 1.10.0, coroutines 1.10.2, Gradle wrapper 9.3.0. Kotlin 2.3.21 matches the installed Xcode 26.0 series; upgrading Kotlin further may also require upgrading Xcode.
- Native SwiftUI/RoomPlan iPhone app, iOS 17+. The Kotlin `shared` module builds JVM and iOS ARM64 frameworks. Swift calls its room validation before export.

```sh
sh scripts/check.sh       # offline fixtures, geometry, shopping, Koog registry, desktop UI
sh scripts/check-ios.sh   # unsigned iPhone target build, including shared Kotlin framework
```

First builds download Gradle/Maven/Kotlin-Native dependencies. These are dependency downloads, not AI calls. Tests do not read runtime credentials or contact LLM/search services. The UI test writes a rendered app-only screenshot to `desktop/build/ui-smoke.png`.

## Physical iPhone: Scan → Review → Export

1. Open `iosApp/FitCheck.xcodeproj` in Xcode. Do not regenerate the project after adding your signing settings; the generator is only for reproducing the initial project. `check-ios.sh` intentionally does not alter signing settings.
2. In **Xcode → Settings → Components**, install the iOS platform/device support component if Xcode says **iOS 26.0 is not installed**. That was the state observed on this machine despite the presence of SDK files. No simulator runtime was installed. An unsigned direct target build works, but this is not proof of physical deployment.
3. Add your Apple ID in Xcode settings. In the FitCheck target's **Signing & Capabilities**, select your development team, keep automatic signing enabled, and change the bundle identifier if necessary. No team or provisioning profile is hardcoded.
4. Connect a LiDAR-equipped iPhone (Pro model with LiDAR), trust the Mac, enable Developer Mode if requested, and select it as the run destination. A normal non-LiDAR iPhone or Simulator cannot scan. Capture availability is checked in the app.
5. Run. Grant camera access. Tap **Start room scan**, slowly scan all walls, openings and furniture, and tap **Finish scan**. Review the scaled scan and counts.
6. Tap **Export room JSON**. Use AirDrop or Save to Files and transfer the file yourself. On desktop, use **Import room**. There is no backend or automatic sync.

Build scripts use `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` without changing `xcode-select` globally. Xcode's framework build phase uses `JAVA_HOME` or this machine's IntelliJ JBR fallback. Set the fallback in `scripts/framework-for-xcode.sh` if moving the project to another Mac.

## Live shopping and private keys

Open desktop **Connections**. Enter your Tavily application key privately. For Koog natural-language orchestration, enter provider `anthropic`, an exact model ID supported by your account, and your application LLM key. Provider and model are runtime configuration, not hardcoded model choices. `config.example.properties` documents the placeholders; it is intentionally not loaded as a secret file.

Turn **Saved-data mode** off and click **Find chairs**. Tavily is queried separately for Amazon UAE, Noon UAE and Temu with UAE context, a maximum of four search hits per retailer and two accepted listing pages per retailer. Pages must have a retailer product URL. Search category pages are rejected. No result is invented for a blocked or empty retailer.

Provider `fixture` makes no LLM calls. With a Tavily key and saved mode off, it can use a deliberately limited local parser with live retrieval; the activity panel labels that fallback. With saved mode on, both keys are ignored. `ShoppingAgentProvider` and `RetailerProvider` are replaceable boundaries.

Keys stay only in the desktop process's memory and password-masked fields. They are not read automatically from environment variables or files, stored on disk, included in mobile builds, printed in errors, or provided to development tools. Close the app or use **Clear keys** to remove runtime references. Do not paste keys into this repository, chat, AIR configuration, command lines, screenshots or build files. Application agents have no filesystem, shell, development, coding or embedding tools. Do not enable SDK HTTP/prompt tracing with live credentials.

## Data and trust

- The desktop displays source links, timestamps, observed AED prices, variant/model and seller when explicit, source snippets, missing/conflicting facts, and feature statuses. Listings are compared as alternatives. Lowest-price wording is scoped to these results; unknown prices never become zero.
- Extraction is deliberately conservative and deterministic. Explicit labelled assembled width/depth/height are accepted; package dimensions, unlabeled dimension order, conflicting prices/sizes, subjective comfort and ambiguous variants stay unknown. Users can enter measured or pasted assembled dimensions, explicitly labelled **user-provided**.
- Koog interprets preferences and calls the registered room, search, extraction, placement and preview tools. Application code owns all product state and applies the same geometry checks to model-selected and manually selected previews. Text from pages is untrusted data. Unvalidated model prose is not used as product facts or displayed as placement certification.
- A maximum of 16 agent iterations and a 120-second agent deadline are followed by cached deterministic completion of unattempted retailers. Each retailer is searched once and each accepted listing extracted once. HTTP connect/request deadlines, per-tool deadlines, cancellation and partial result retention are implemented. Retailer failures are independent.
- See `docs/ROOM_FORMAT.md` for coordinate conventions and conservative geometry checks, and `docs/DEMO.md` for the demo and live connection checklist.

## Validation and remaining work

See `docs/VALIDATION.md` for checks run and limitations. Physical-device capture, camera permission denial on hardware, signing, actual AirDrop and paid/live AI/search checks require your manual run. No live application credentials were accessed during development.

There is no checkout, account system, cloud backend, photorealistic model, Blender dependency or deployment infrastructure.

## Official references

- [Kotlin compatibility](https://kotlinlang.org/docs/multiplatform/multiplatform-compatibility-guide.html)
- [Compose compatibility](https://kotlinlang.org/docs/multiplatform/compose-compatibility-and-versioning.html)
- [Koog quickstart](https://docs.koog.ai/quickstart/) and [annotation tools](https://docs.koog.ai/tools/annotation-based-tools/)
- [Tavily search](https://docs.tavily.com/documentation/api-reference/endpoint/search) and [extract](https://docs.tavily.com/documentation/api-reference/endpoint/extract)
- [Apple RoomPlan](https://developer.apple.com/documentation/roomplan)
