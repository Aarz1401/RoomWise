# Validation record

Development used no application keys and made no paid/live LLM or retailer-search calls.

Completed:

- JVM shared module and Compose desktop compilation at shell, fixture-preview, and real-connection milestones.
- Compose desktop process launched successfully on macOS/JBR 25.
- Native Swift/RoomPlan app compiled as an unsigned iPhone ARM64 target against iOS 26.0 SDK.
- Shared Kotlin/Native framework compiled and linked into the iPhone app; Swift export calls shared room validation.
- Nine shared tests: units and malformed dimensions, rotated extents, full-footprint boundary checks, rotated overlap/touching, concave intrusion, incomplete scans, room round-trip/reconstruction, RoomPlan transform/yaw validation, budgets/missing prices, package/missing sizes.
- Eight initial shopping tests: explicit source extraction, package rejection, conflicts, unknown comfort, URL validation, per-store failure isolation, cancellation, actual Koog registry and bounded tool execution.

Not run / remaining:

- Physical signing, installation, launch, RoomPlan scan quality, camera permission flows, interruption recovery, share-sheet transfer and a real captured JSON import need a physical LiDAR device. The installed Xcode initially reported its iOS device platform component missing. No simulator runtime was installed.
- User-run live Anthropic model compatibility, Tavily API authorization, retailer crawl access and real listing extraction; these depend on runtime credentials and retailer availability.
- Extraction intentionally handles explicitly labelled, unambiguous source facts. It is not a universal Amazon/Noon/Temu scraper. Many listings may require manually supplied assembled dimensions. Product-specific image URLs are retained when returned; image thumbnails are not rendered in this prototype.
- Footprints approximate furniture as oriented boxes. No realistic 3D asset, vertical clearance, movement space, door swing, route planning, automatic rearrangement or multiple-room model is implemented.
- The saved recovery data is synthetic, not a saved real retail crawl or a real scan. Fixture URLs lead to retailer homepages and are not offered as purchasable listings.
- iPhone app has no custom icon; no release packaging, signing automation or deployment infrastructure.
- Only macOS desktop was exercised. Other desktop OS packaging and Intel iOS simulators were not tested.

Use the manual checklist in `DEMO.md` before presenting live claims. Generated test reports are under each module's `build/reports/tests` directory; they are not committed.
