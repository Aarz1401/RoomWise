# Demo (about three minutes)

1. **Phone, live:** “This is the actual room.” Start RoomPlan capture on the LiDAR iPhone, scan the walls and furniture, finish, and review the plan/counts.
2. **Transfer:** Export the JSON through the iOS share sheet, AirDrop to the Mac, and import on desktop. Show the existing furniture and nonrectangular geometry if present. If the boundary is incomplete, say so.
3. **Request:** Turn saved mode off and enter: “Find a comfortable black office chair with armrests under AED 400 for this room.” Click Find chairs. Show actual activity events and separate Amazon/Noon/Temu outcomes.
4. **Comparison:** Open Sources. Point out observed prices and retrieval times. Explain unknown comfort, unavailable prices, and missing dimensions honestly. These are alternatives, not assumed identical models.
5. **Fit:** Select a chair with published assembled size; otherwise enter explicit assembled measurements and show the user-provided label. Drag it into the desk, rotate it, and move it outside the boundary. Show width/depth on plan and height in details. “This is a dimension preview, not the chair's exact visual appearance.”
6. **Recovery:** If a retailer or provider fails, keep partial live results. If needed click **Load saved demo** and explicitly announce “This is synthetic saved-data mode.” Repeat selection/rotation and demonstrate the missing-dimension flow with Fixture C. Never imply those fixtures were just retrieved from the stores.

# Manual connection checklist (user runs live checks)

- [ ] Start the desktop with no keys: saved demo succeeds without network/AI usage.
- [ ] Open Connections and enter keys privately. Set provider `anthropic` and a valid model ID from your account. Do not share screenshots while entering keys.
- [ ] Import a real phone room; confirm geometry orientation by comparing a known wall/object.
- [ ] Turn saved mode off; run the demo request. Confirm “Started Koog shopping agent”, validated preferences, searches and extractions in activity. Confirm the request preferences match the sentence.
- [ ] Check your provider account for the expected small number of application requests; confirm no source code or development content was sent.
- [ ] Confirm Amazon UAE, Noon UAE and Temu each show an outcome. Blocked/empty stores should say no verified results or retrieval error, without fake filler.
- [ ] Open each displayed listing yourself. Compare the selected variant, AED price, assembled dimensions and source excerpt. Retrieval does not guarantee today's stock or delivery.
- [ ] Verify missing price shows unknown; conflicting prices/sizes are withheld. Confirm package-only sizes cannot preview until manual dimensions are entered.
- [ ] Set an invalid model ID or search key temporarily; ensure the UI shows a credential-safe error and existing completed store results remain visible. Keys/errors must not be printed.
- [ ] Cancel a slow search; confirm UI remains responsive and completed results remain. Start another search successfully.
- [ ] Inspect live geometry: rotate and drag into an existing object and outside a concave boundary; incomplete scans must not get a confirmed fit.
- [ ] Clear runtime keys and close the app after the demo.

# Device checks

- [ ] Team selected, unique bundle ID, device trusted, Developer Mode enabled, app signed and launched.
- [ ] Camera denied: actionable Settings guidance; camera granted: live RoomPlan view.
- [ ] Non-LiDAR device: clear availability message without a fake scan.
- [ ] Finish scan → processed room → review → valid shared JSON → iOS share sheet → desktop import.
- [ ] Scan interruption/backgrounding and repeat scan work on the physical device.
