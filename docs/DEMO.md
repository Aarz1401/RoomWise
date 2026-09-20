# RoomWise Demo (about three minutes)

1. **iPhone, Scan & Quality Check:**
   - “This is the actual room.” Open RoomWise on the LiDAR iPhone.
   - Start RoomPlan capture, scan walls, openings, and furniture, and tap **Finish scan**.
   - Review the room: complete rooms with closed boundaries show `COMPLETE`. Partial scans (e.g. 2 walls) show `PARTIAL` with a clear warning that boundary fit cannot be confirmed.
   - Tap **Accept scan** (or **Use partial scan**). The selected chair pose immediately recenters to the valid region so it never disappears off-canvas.

2. **iPhone, In-App Shopping & Fit:**
   - In saved mode, the UI clearly displays `SAMPLE DATA` badges and fixture links are labelled `Retailer home · sample`.
   - Turn off saved mode. Search for: *“Black office chair with armrests under AED 400”*.
   - When live retrieval completes, products display `LIVE RESULTS` badges and verified listing URLs with `Open product`.
   - Show the complete scan in the 3D room view. Tap **AR Preview**, move the physical iPhone until ARKit finds a horizontal floor, then tap once to place the true-scale chair. In Simulator, identify the view honestly as **AR rehearsal mode** because camera tracking is unavailable there.

3. **Mac Desktop Transfer & Koog Comparison (Alternative / Side-by-Side):**
   - Tap **Export room JSON** on the iPhone, AirDrop or save the file, and import it into the RoomWise Desktop app.
   - Show the same captured room in the Mac 3D view, then natural-language agent shopping via Koog with verified tool execution, activity events, and side-by-side comparison tables.

# Manual connection checklist (user runs live checks)

- [ ] Start the iPhone or Desktop app with no keys: saved demo succeeds without network/AI usage, clearly marked `SAMPLE DATA`.
- [ ] Open Connections and save keys securely to device Keychain.
- [ ] Verify non-secret status indicates `OpenAI key saved` and `Tavily key saved`.
- [ ] Turn saved mode off and run a search.
- [ ] Verify explicit retailer outcomes for Amazon UAE, Noon UAE, and Temu.
- [ ] Verify that live product cards retain exact product listing URLs and show `Open product`.
- [ ] Verify that relaunching the app keeps saved live products as `SAVED LIVE RESULTS`, never resurrecting synthetic demo fixtures.
- [ ] Verify that zero-result live searches remain `NO LIVE RESULTS` after relaunch.
- [ ] Test the **Clear saved keys** action to ensure keys are purged from Keychain and memory.
