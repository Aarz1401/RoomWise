# RoomWise

A self-contained furniture fit-checking project with native iPhone and Compose Desktop frontends, shared Kotlin geometry, and free-tier Groq + Tavily integrations. Clone it, run the sample without accounts, then add your own free API keys for automatic shopping. No dependency on the author’s phone, credentials, server, or Apple Intelligence.

RoomWise captures/imports a room, previews a dimensionally scaled chair, and checks its floor footprint against walls and recognized furniture. Product facts come from explicit listing evidence or user-entered measurements; the LLM never invents sizes, prices, or fit results.

<img src="docs/screenshots/iphone-sample-preview.png" width="300" alt="RoomWise sample room, chair placement controls, and furniture search" />

Hosted iPhone render using labelled sample geometry and chairs.

## Quick start

### iPhone frontend / Simulator

Requires macOS, Xcode with an iOS Simulator runtime, JDK 21, and Python 3. The app supports iOS 17+.

1. Open `iosApp/FitCheck.xcodeproj`.
2. Select the shared **FitCheck** scheme and an iPhone Simulator, then Run. The build phase builds the Kotlin framework automatically.
3. Use the sample room and chairs immediately. No API key, App Store enrollment, or physical device is required for the sample workflow.

RoomPlan scanning needs a LiDAR-capable physical iPhone. Real camera AR needs an ARKit-capable iPhone; Simulator provides labelled 3D rehearsal. These hardware capabilities are optional inputs, not requirements for cloning, building, or testing the repository. Device installation needs your own Xcode signing configuration.

### Desktop frontend

Requires JDK 21 and Python 3. Uses the checked-in Gradle wrapper.

```sh
sh scripts/run-desktop.sh
```

The launcher defaults to offline sample mode. Optional live mode accepts your own Groq and Tavily credentials without putting them in Gradle arguments or bundled artifacts.

## Free LLM and automatic product search

1. Create a **Groq Free** account and generate your own [API key](https://console.groq.com/keys). The current default model is `openai/gpt-oss-20b`, hosted at Groq’s endpoint. It does not call the paid OpenAI API. Groq’s free plan returns rate-limit errors rather than charging; do not upgrade to a paid plan if you want a zero-cost setup. [Official free-plan policy](https://community.groq.com/t/do-i-get-charged-for-anything-on-the-groq-free-plan/832), [current model limits](https://console.groq.com/docs/rate-limits).
2. Create a **Tavily Researcher / Free** account and copy its key. It currently includes **1,000 credits per month with no credit card**. Keep the free plan and avoid adding billing. [Official pricing](https://www.tavily.com/pricing).
3. In the iPhone app, open **Room actions → Connections**, enter your personal keys, and save. Turn off **Sample mode**, enter a chair request, and allow the clearly disclosed provider sharing. Each clone/user supplies their own keys; the repository embeds none.

Groq interprets the chair request; without a key or on an error, an explicitly labelled offline parser takes over. Tavily searches indexed product pages on Amazon UAE, Noon UAE, and Temu. This is web search over retailer listings, not an exhaustive Amazon catalog feed or an Amazon affiliate integration.

The iPhone free pipeline makes at most one Groq request and **three Tavily basic searches per search**, with no retries, advanced-search escalation, remote page extraction, or paid-provider fallback. A local per-install cap reserves up to 300 Tavily requests per UTC month. Account quotas shared with other apps/devices may be reached earlier; local counters cannot determine a provider account’s billing plan. On quota/key failures, use the retailer search links and **Add chair** to enter a listing or your own dimensions. All fit checks continue locally.

## Use the app

- **Room actions:** scan, load a sample, import/export validated room JSON, open Connections, or read Help & Privacy.
- **Place a chair:** select it, drag or move it in 10 cm steps, rotate, and recenter. **Edit** changes assembled dimensions. **Add chair** accepts your own measurements and optional pasted listing text, processed locally.
- **Evidence labels:** samples, live search evidence, saved live evidence, and user-entered chairs remain distinct after relaunch. Verify the seller’s selected variant, current offer, and assembled dimensions before buying.
- **Privacy:** provider requests contain chair requirements, not camera images or room geometry. Keys stay in device Keychain. Help & Privacy revokes sharing and deletes saved room/search data; Connections clears keys. Exported files and provider-held data are managed separately. Support: `info.roomwise@gmail.com`.

A fit result compares floor footprints against captured geometry. Partial scans cannot confirm wall-boundary fit. Hidden objects, movement, overhead clearance, door swing, and delivery routes are not checked. AR uses a simplified chair at the entered dimensions, not the seller’s exact model.

## Verify a clone

```sh
sh scripts/check.sh          # Kotlin geometry, shopping, and desktop UI regression tests
sh scripts/check-ios.sh      # unsigned device compile + simulator XCTest and render checks
sh scripts/release-check.sh  # source configuration, resources, privacy, credential scan

# Optional local Release archive; no upload or enrollment required.
sh scripts/archive-ios.sh --unsigned
```

Scripts use `/Applications/Xcode.app/Contents/Developer` unless `DEVELOPER_DIR` is set, and discover Homebrew JDK 21 if `JAVA_HOME` is unset. The committed GitHub Actions workflow is prepared to verify public clones without secrets. It skips private repositories to avoid consuming billed private macOS runner minutes.

See [verified results and limits](docs/VALIDATION.md), [demo walkthrough](docs/DEMO.md), [room JSON contract](docs/ROOM_FORMAT.md), and [privacy policy](docs/PRIVACY.md). [Future App Store materials](docs/APP_STORE.md) and `docs/store-site/` are prepared locally; nothing has been hosted, uploaded, or submitted.

## Configuration and repository hygiene

`config.example.properties` contains names only. Personal values go in the ignored `config.local.properties`, environment variables for desktop, or the iPhone Connections screen. The iPhone build never embeds local configuration keys in any build configuration.

Older repository commits contained hackathon demo keys. They are removed from the current tracked source and preserved only in the author’s ignored local file. Their owner should revoke/rotate those historical keys before sharing old history. Current-source scanning does not purge Git history or revoke credentials.

Source: `iosApp/` (SwiftUI/RoomPlan/ARKit), `shared/` (Kotlin geometry and evidence contracts), `desktop/` (Compose/Koog), `scripts/` (build, test, archive). Gradle downloads dependencies on first build; live provider access and internet are optional for the sample and local geometry workflow.
