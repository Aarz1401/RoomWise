import XCTest
import Foundation
import FitCheckShared
@testable import FitCheck

private final class StubHTTPTransport: HTTPTransport {
    struct StubResponse {
        let data: Data
        let statusCode: Int
    }

    private(set) var requests: [URLRequest] = []
    private var responses: [StubResponse]

    init(responses: [StubResponse]) {
        self.responses = responses
    }

    func send(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let response = responses.removeFirst()
        let http = HTTPURLResponse(
            url: request.url!,
            statusCode: response.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (response.data, http)
    }
}

final class RoomWiseSwiftTests: XCTestCase {

    // MARK: - 1. Case-Insensitive Chair Filtering
    func testCaseInsensitiveChairMatching() {
        // Lowercase
        XCTAssertTrue(RetailerService.isChairMatch(title: "ergonomic mesh chair with lumbar support", content: ""))
        // Title Case
        XCTAssertTrue(RetailerService.isChairMatch(title: "Ergonomic Office Chair", content: ""))
        // UPPERCASE
        XCTAssertTrue(RetailerService.isChairMatch(title: "MODERN EXECUTIVE CHAIR HIGH BACK", content: ""))
        // Arabic
        XCTAssertTrue(RetailerService.isChairMatch(title: "كرسي مكتب مريح", content: ""))
        // In content only
        XCTAssertTrue(RetailerService.isChairMatch(title: "Steelcase Series 2", content: "High performance desk chair for home office"))
        // Unrelated non-chair result rejected
        XCTAssertFalse(RetailerService.isChairMatch(title: "Modern Wooden Dining Table", content: "Solid oak table seats 6"))
        XCTAssertFalse(RetailerService.isChairMatch(title: "Bookshelf with 5 Shelves", content: "Storage unit for living room"))
        // Search-result accessories must not consume the complete-chair candidate slots.
        XCTAssertFalse(RetailerService.isChairMatch(title: "Office Chair Armrest Replacement Pads", content: "Universal replacement part"))
        XCTAssertFalse(RetailerService.isChairMatch(title: "Stretchable Office Chair Covers", content: "Washable slipcover"))
    }

    // MARK: - 2. Retailer Domain Constraints & URL Retention
    func testRetailerDomainConstraintsAndUrlRetention() {
        let validAmazonUrl = "https://www.amazon.ae/dp/B000000001"
        let validNoonUrl = "https://www.noon.com/uae-en/chair/N00001/p/"
        let validTemuUrl = "https://www.temu.com/chair-g-601234567890.html"

        XCTAssertTrue(Retailer.amazon.accepts(url: validAmazonUrl), "Valid Amazon product URL accepted")
        XCTAssertFalse(Retailer.amazon.accepts(url: "https://www.amazon.ae/s?k=chairs"), "Amazon search URL rejected")
        XCTAssertFalse(Retailer.amazon.accepts(url: "https://amazon.ae.phishing.com/dp/B000000001"), "Phishing URL rejected")
        XCTAssertFalse(Retailer.amazon.accepts(url: "http://www.amazon.ae/dp/B000000001"), "Insecure HTTP rejected")

        XCTAssertTrue(Retailer.noon.accepts(url: validNoonUrl), "Valid Noon product URL accepted")
        XCTAssertFalse(Retailer.noon.accepts(url: "https://www.noon.com/uae-en/"), "Noon category URL rejected")

        XCTAssertTrue(Retailer.temu.accepts(url: validTemuUrl), "Valid Temu product URL accepted")
        XCTAssertFalse(Retailer.temu.accepts(url: "https://www.temu.com/"), "Temu home URL rejected")

        // Extraction retains exact product URL
        let listing = Listing(id: "amz-1", retailer: Retailer.amazon, title: "Executive Chair", url: validAmazonUrl, snippet: "", imageUrl: nil)
        let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: nil, requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])
        let extracted = ProductExtractionKt.extractProduct(listing: listing, text: "Price: AED 299\nWidth: 60 cm Depth: 60 cm Height: 100 cm", request: prefs, retrievedAt: "2026-09-20T00:00:00Z")

        XCTAssertEqual(extracted.url, validAmazonUrl, "Product card must retain the exact listing URL")
    }

    // MARK: - 3. Sample Store Links vs Live Product Links
    func testSampleHomepageBehavior() {
        let demoProducts = DemoKt.demoProducts()
        for fixture in demoProducts {
            XCTAssertEqual(fixture.provenance, ProductProvenance.fixture, "Demo product must have FIXTURE provenance")
            let retailer = [Retailer.amazon, Retailer.noon, Retailer.temu].first(where: { $0.label == fixture.retailer })
            XCTAssertNotNil(retailer)
            // Fixture URLs point to homepages, which must NOT be accepted as product URLs
            XCTAssertFalse(retailer!.accepts(url: fixture.url), "Homepage URL \(fixture.url) must not be accepted as a product URL")
        }
    }

    // MARK: - 4. Persisted Fixture and Live Provenance
    func testPersistedFixtureAndLiveProvenance() {
        RoomPersistence.clearSession()
        defer { RoomPersistence.clearSession() }

        let fixture = Product(
            id: "fix-1", retailer: "Amazon UAE", title: "Sample Chair", url: "https://www.amazon.ae/",
            imageUrl: nil, price: KotlinDouble(value: 299.0), currency: "AED", retrievedAt: "2026-09-20T00:00:00Z",
            variant: nil, seller: nil, dimensions: nil, features: [], delivery: nil, availability: nil,
            issues: [], source: "sample", savedDemo: true, provenance: ProductProvenance.fixture
        )
        let live = Product(
            id: "live-1", retailer: "Amazon UAE", title: "Real Chair", url: "https://www.amazon.ae/dp/B000000001",
            imageUrl: nil, price: KotlinDouble(value: 399.0), currency: "AED", retrievedAt: "2026-09-20T00:00:00Z",
            variant: nil, seller: nil, dimensions: nil, features: [], delivery: nil, availability: nil,
            issues: [], source: "tavily", savedDemo: false, provenance: ProductProvenance.live
        )

        RoomPersistence.saveSession(
            room: DemoKt.demoRoom(),
            query: "Office chair",
            products: [fixture, live],
            selectedProductId: live.id,
            chairPose: Pose(x: 2.0, z: 2.0, yaw: 0.0),
            retailerStatuses: ["Amazon UAE": "1 retrieved"],
            sampleMode: false
        )

        let loaded = RoomPersistence.loadSession()
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.products.count, 2)

        let loadedFixture = loaded?.products.first(where: { $0.id == "fix-1" })
        let loadedLive = loaded?.products.first(where: { $0.id == "live-1" })

        XCTAssertEqual(loadedFixture?.provenance, ProductProvenance.fixture, "Fixture must retain FIXTURE provenance")
        XCTAssertEqual(loadedLive?.provenance, ProductProvenance.savedLive, "Live product must be restored as SAVED_LIVE, never fixture")
    }

    // MARK: - 5. Zero-Result Live Search Surviving Relaunch
    func testZeroResultLiveSearchSurvivesRelaunchWithoutDemoResurrection() {
        RoomPersistence.clearSession()
        defer { RoomPersistence.clearSession() }

        // Save a session where live search returned 0 products
        RoomPersistence.saveSession(
            room: DemoKt.demoRoom(),
            query: "Unicorn chair impossible query",
            products: [],
            selectedProductId: nil,
            chairPose: Pose(x: 2.0, z: 2.0, yaw: 0.0),
            retailerStatuses: ["Amazon UAE": "No verified results"],
            sampleMode: false
        )

        let loaded = RoomPersistence.loadSession()
        XCTAssertNotNil(loaded, "Saved session exists")
        XCTAssertEqual(loaded?.products.count, 0, "Products list must remain empty after relaunch")
        XCTAssertFalse(loaded?.sampleMode ?? true, "Sample mode must remain false")
    }

    // MARK: - 6. Missing Credentials State
    func testMissingCredentialsState() {
        let creds = SessionCredentials(store: InMemoryCredentialStore())
        creds.apiKey = ""
        creds.tavilyKey = ""

        XCTAssertNotNil(creds.validationError)
        XCTAssertTrue(creds.validationError!.contains("OpenAI API key"))

        creds.apiKey = "fake-openai-key"
        XCTAssertNotNil(creds.validationError)
        XCTAssertTrue(creds.validationError!.contains("Tavily search key"))

        creds.tavilyKey = "fake-tavily-key"
        XCTAssertNil(creds.validationError)

        creds.provider = "anthropic"
        XCTAssertNotNil(creds.validationError)
        XCTAssertTrue(creds.validationError!.contains("Only OpenAI is supported"))
    }

    // MARK: - 7. Stale Request Callback Isolation
    func testStaleRequestCallbackIsolation() {
        let requestA = UUID()
        let requestB = UUID()
        var activeRequestId = requestA

        var receivedUpdates = [UUID: [String]]()
        let onStoreUpdate: (UUID, String, [String]) -> Void = { reqId, store, prods in
            guard reqId == activeRequestId else { return }
            receivedUpdates[reqId] = prods
        }

        // Request A emits update
        onStoreUpdate(requestA, "Amazon UAE", ["Chair A1"])
        XCTAssertEqual(receivedUpdates[requestA]?.count, 1)

        // Request B supersedes Request A
        activeRequestId = requestB
        onStoreUpdate(requestB, "Amazon UAE", ["Chair B1", "Chair B2"])
        XCTAssertEqual(receivedUpdates[requestB]?.count, 2)

        // Late update from Request A arrives
        onStoreUpdate(requestA, "Amazon UAE", ["Chair A2 (late)"])
        XCTAssertEqual(receivedUpdates[requestB]?.count, 2, "Active request remains Request B")
        XCTAssertEqual(receivedUpdates[requestA]?.count, 1, "Late update was discarded")
    }

    // MARK: - 8. Cancellation Using Production Code
    func testCancellationUsingProductionCode() async {
        let controller = RoomCaptureController()
        XCTAssertEqual(controller.phase, CapturePhase.idle)

        let session = ScanSession(controller: controller)
        controller.setActiveSessionForTesting(session)
        XCTAssertEqual(controller.activeSessionId, session.id)

        controller.cancelScan()
        XCTAssertEqual(controller.phase, CapturePhase.idle)
        XCTAssertNil(controller.activeSessionId)
        XCTAssertTrue(session.isCancelled)

        // Late callback from cancelled session must be rejected
        XCTAssertFalse(session.shouldAcceptCallback, "Cancelled session must not accept callbacks")
    }

    // MARK: - 9. Scan Quality: 2-Wall Partial vs Closed Room
    func testScanQualityClassificationAndFitCheck() {
        // Physical scan from Aadil's phone: 2 walls, no boundary points, boundaryComplete = false
        let twoWallJson = """
        {
            "schemaVersion": 1,
            "units": "m",
            "coordinates": "right-handed:Y-up:floor-XZ:yaw-X-toward-Z",
            "name": "Physical Scan",
            "capturedAt": "2026-09-20T12:59:17Z",
            "walls": [
                {"id": "w1", "kind": "wall", "pose": {"x": 0.0, "z": 0.0, "yaw": 0.0}, "dimensions": {"width": 3.0, "depth": 0.1, "height": 2.5}},
                {"id": "w2", "kind": "wall", "pose": {"x": 1.5, "z": 2.0, "yaw": 1.5708}, "dimensions": {"width": 4.0, "depth": 0.1, "height": 2.5}}
            ],
            "openings": [],
            "objects": [],
            "boundary": [],
            "boundaryComplete": false,
            "savedDemo": false
        }
        """

        let partialRoom = RoomPersistence.safeDecodeRoom(json: twoWallJson)
        XCTAssertNotNil(partialRoom)
        let quality = partialRoom!.scanQuality()
        XCTAssertEqual(quality, ScanQuality.partial, "Two-wall scan must be classified as PARTIAL")

        let chairDims = Dimensions(width: 0.62, depth: 0.64, height: 1.12)
        let pose = Pose(x: 1.0, z: 1.0, yaw: 0.0)
        let placement = GeometryKt.checkPlacement(room: partialRoom!, d: chairDims, p: pose)
        XCTAssertFalse(placement.fits, "Two-wall room must never receive a positive fit result")
        XCTAssertTrue(placement.boundary.contains("incomplete") || placement.boundary.contains("partial"), "Boundary must indicate incomplete/partial")

        // Closed demo room
        let closedRoom = DemoKt.demoRoom()
        let closedQuality = closedRoom.scanQuality()
        XCTAssertEqual(closedQuality, ScanQuality.complete, "Closed room must be classified as COMPLETE")
        let fitResult = GeometryKt.checkPlacement(room: closedRoom, d: chairDims, p: Pose(x: 2.5, z: 2.0, yaw: 0.0))
        XCTAssertTrue(fitResult.fits, "Closed room can produce a positive fit result")
    }

    // MARK: - 10. New Room Recenter Behavior
    func testNewRoomRecenterBehavior() {
        let room = DemoKt.demoRoom()
        let chairDims = Dimensions(width: 0.62, depth: 0.64, height: 1.12)

        // Prior pose far outside useful scan region (e.g. phone's stale pose at z = 6.74)
        let stalePose = Pose(x: 2.1833, z: 6.7361, yaw: 6.28)
        let priorCheck = GeometryKt.checkPlacement(room: room, d: chairDims, p: stalePose)
        XCTAssertFalse(priorCheck.fits, "Stale pose must be outside room")

        // Recenter
        let recentered = GeometryKt.initialPlacement(room: room, d: chairDims)
        let recenterCheck = GeometryKt.checkPlacement(room: room, d: chairDims, p: recentered)
        XCTAssertTrue(recenterCheck.fits, "Recentered pose must fit inside the room boundary")
    }

    // MARK: - 11. Corrupt Persisted Data Recovery
    func testCorruptPersistedDataRecovery() {
        XCTAssertNil(RoomPersistence.safeDecodeRoom(json: ""))
        XCTAssertNil(RoomPersistence.safeDecodeRoom(json: "   "))
        XCTAssertNil(RoomPersistence.safeDecodeRoom(json: "{ invalid json !!!"))
        XCTAssertNil(RoomPersistence.safeDecodeRoom(json: "{\"schemaVersion\": 99}"))
    }

    // MARK: - 12. CredentialStore: Load, Update, Clear
    func testCredentialStoreOperations() throws {
        let store = InMemoryCredentialStore()

        // Initially empty
        XCTAssertNil(store.loadOpenAIKey())
        XCTAssertNil(store.loadTavilyKey())

        // Save keys
        try store.saveOpenAIKey("fake-openai-secret-12345")
        try store.saveTavilyKey("fake-tavily-secret-67890")

        XCTAssertEqual(store.loadOpenAIKey(), "fake-openai-secret-12345")
        XCTAssertEqual(store.loadTavilyKey(), "fake-tavily-secret-67890")

        // Load into session
        let sessionCreds = SessionCredentials(store: store)
        XCTAssertTrue(sessionCreds.hasOpenAIKey)
        XCTAssertTrue(sessionCreds.hasTavilyKey)
        XCTAssertNil(sessionCreds.validationError)
        #if DEBUG
        let hasCompleteDebugConfig = !(LocalDebugSecrets.openAIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
            && !(LocalDebugSecrets.tavilyKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
        if hasCompleteDebugConfig {
            XCTAssertEqual(sessionCreds.openAISource, CredentialSource.debugConfig)
            XCTAssertEqual(sessionCreds.tavilySource, CredentialSource.debugConfig)
        } else {
            XCTAssertEqual(sessionCreds.openAISource, CredentialSource.keychain)
            XCTAssertEqual(sessionCreds.tavilySource, CredentialSource.keychain)
        }
        #else
        XCTAssertEqual(sessionCreds.openAISource, CredentialSource.keychain)
        XCTAssertEqual(sessionCreds.tavilySource, CredentialSource.keychain)
        #endif

        // Update key
        try store.saveOpenAIKey("fake-openai-updated-99999")
        XCTAssertEqual(store.loadOpenAIKey(), "fake-openai-updated-99999")

        // Clear keys
        try sessionCreds.clear()
        XCTAssertNil(store.loadOpenAIKey())
        XCTAssertNil(store.loadTavilyKey())
        XCTAssertFalse(sessionCreds.hasOpenAIKey)
        XCTAssertFalse(sessionCreds.hasTavilyKey)
    }

    // MARK: - 13. Credential Precedence & Debug Fallback
    func testCredentialPrecedenceAndDebugFallback() {
        let emptyStore = InMemoryCredentialStore()
        let session = SessionCredentials(store: emptyStore)

        #if DEBUG
        if let debugOpenAI = LocalDebugSecrets.openAIKey, !debugOpenAI.isEmpty {
            XCTAssertEqual(session.apiKey, debugOpenAI)
            XCTAssertEqual(session.openAISource, CredentialSource.debugConfig)
            XCTAssertEqual(session.openAIStatus, "OpenAI key loaded from local Debug config")
        } else {
            XCTAssertEqual(session.apiKey, "")
            XCTAssertEqual(session.openAISource, CredentialSource.none)
            XCTAssertEqual(session.openAIStatus, "Key missing")
        }
        #else
        XCTAssertEqual(session.apiKey, "")
        XCTAssertEqual(session.openAISource, CredentialSource.none)
        XCTAssertEqual(session.openAIStatus, "Key missing")
        #endif

        // A complete Debug config MUST take precedence over stale Keychain values.
        let populatedStore = InMemoryCredentialStore(
            initialOpenAIKey: "keychain-precedence-key",
            initialTavilyKey: "keychain-precedence-tavily"
        )
        let precedenceSession = SessionCredentials(store: populatedStore)
        #if DEBUG
        let debugOpenAI = LocalDebugSecrets.openAIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let debugTavily = LocalDebugSecrets.tavilyKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !debugOpenAI.isEmpty, !debugTavily.isEmpty {
            XCTAssertEqual(precedenceSession.apiKey, debugOpenAI)
            XCTAssertEqual(precedenceSession.tavilyKey, debugTavily)
            XCTAssertEqual(precedenceSession.openAISource, CredentialSource.debugConfig)
            XCTAssertEqual(precedenceSession.tavilySource, CredentialSource.debugConfig)
        } else {
            XCTAssertEqual(precedenceSession.apiKey, "keychain-precedence-key")
            XCTAssertEqual(precedenceSession.tavilyKey, "keychain-precedence-tavily")
            XCTAssertEqual(precedenceSession.openAISource, CredentialSource.keychain)
            XCTAssertEqual(precedenceSession.tavilySource, CredentialSource.keychain)
        }
        #else
        XCTAssertEqual(precedenceSession.apiKey, "keychain-precedence-key")
        XCTAssertEqual(precedenceSession.tavilyKey, "keychain-precedence-tavily")
        XCTAssertEqual(precedenceSession.openAISource, CredentialSource.keychain)
        XCTAssertEqual(precedenceSession.tavilySource, CredentialSource.keychain)
        #endif

        // Clearing a device override immediately returns to Debug fallback credentials.
        XCTAssertNoThrow(try precedenceSession.clearSavedOverrides())
        XCTAssertNil(populatedStore.loadOpenAIKey())
        XCTAssertNil(populatedStore.loadTavilyKey())
        #if DEBUG
        XCTAssertEqual(precedenceSession.apiKey, debugOpenAI)
        XCTAssertEqual(precedenceSession.tavilyKey, debugTavily)
        #else
        XCTAssertFalse(precedenceSession.hasKeys)
        #endif
    }

    // MARK: - 14. Secret Leakage Regression Test
    func testSecretLeakageRegression() throws {
        let fakeOpenAI = "fake-secret-openai-leak-test-abc123"
        let fakeTavily = "fake-secret-tavily-leak-test-xyz789"

        let store = InMemoryCredentialStore()
        try store.saveOpenAIKey(fakeOpenAI)
        try store.saveTavilyKey(fakeTavily)

        let creds = SessionCredentials(store: store)
        creds.apiKey = fakeOpenAI
        creds.tavilyKey = fakeTavily
        XCTAssertEqual(creds.apiKey, fakeOpenAI)
        XCTAssertEqual(creds.tavilyKey, fakeTavily)

        // Persist session
        let room = DemoKt.demoRoom()
        let products = DemoKt.demoProducts()
        RoomPersistence.saveSession(
            room: room,
            query: "Black chair",
            products: products,
            selectedProductId: products.first?.id,
            chairPose: Pose(x: 2.0, z: 2.0, yaw: 0.0),
            retailerStatuses: ["Amazon UAE": "1 retrieved"],
            sampleMode: true
        )

        // Inspect serialized session file
        let sessionFile = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("roomwise_session.json")
        if let file = sessionFile, let content = try? String(contentsOf: file) {
            XCTAssertFalse(content.contains(fakeOpenAI), "Serialized session must NEVER contain OpenAI key")
            XCTAssertFalse(content.contains(fakeTavily), "Serialized session must NEVER contain Tavily key")
        }

        // Export room
        let exportUrl = RoomPersistence.createExportFile(for: room)
        if let url = exportUrl, let content = try? String(contentsOf: url) {
            XCTAssertFalse(content.contains(fakeOpenAI), "Exported room must NEVER contain OpenAI key")
            XCTAssertFalse(content.contains(fakeTavily), "Exported room must NEVER contain Tavily key")
        }

        // Clean up
        try store.clear()
        RoomPersistence.clearSession()
    }

    // MARK: - 15. Retail Search Anchoring & Candidate Filtering
    func testRetailSearchAnchorsDomainAndSkipsAccessoryResults() async throws {
        let payload: [String: Any] = [
            "results": [
                [
                    "title": "UNDER Definition & Meaning",
                    "url": "https://www.dictionary.com/browse/under",
                    "content": "Dictionary entry"
                ],
                [
                    "title": "Office Chair Armrest Replacement Pads",
                    "url": "https://www.amazon.ae/replacement-pads/dp/B000000001",
                    "content": "Replacement part for a chair"
                ],
                [
                    "title": "Ergonomic Black Office Chair",
                    "url": "https://www.amazon.ae/ergonomic-chair/dp/B000000002",
                    "content": "Complete mesh desk chair"
                ],
                [
                    "title": "Executive Desk Chair",
                    "url": "https://www.amazon.ae/executive-chair/dp/B000000003",
                    "content": "Complete office chair"
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let transport = StubHTTPTransport(responses: [.init(data: data, statusCode: 200)])
        let service = RetailerService(transport: transport)
        let prefs = Preferences(
            category: "chair", budget: KotlinDouble(value: 1_000), currency: "AED", colour: "black",
            requiredFeatures: ["armrests"], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: []
        )

        let listings = try await service.search(store: Retailer.amazon, request: prefs, tavilyKey: "test-key")

        XCTAssertEqual(listings.map(\.title), ["Ergonomic Black Office Chair", "Executive Desk Chair"])
        let request = try XCTUnwrap(transport.requests.first)
        let bodyData = try XCTUnwrap(request.httpBody)
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let query = try XCTUnwrap(body["query"] as? String)
        XCTAssertTrue(query.contains("site:amazon.ae"))
        XCTAssertTrue(query.contains("AED 1000.0 maximum"))
        XCTAssertEqual(body["max_results"] as? Int, 10)
        XCTAssertEqual(body["search_depth"] as? String, "advanced")
        XCTAssertNil(body["country"], "A country filter must not suppress otherwise valid retailer pages")
    }

    // MARK: - 16. Honest Search-Evidence Fallback
    func testEmptyPageExtractionRetainsValidatedSearchEvidence() async throws {
        let emptyExtraction = try JSONSerialization.data(withJSONObject: ["results": []])
        let transport = StubHTTPTransport(responses: [.init(data: emptyExtraction, statusCode: 200)])
        let service = RetailerService(transport: transport)
        let prefs = Preferences(
            category: "chair", budget: nil, currency: "AED", colour: "black",
            requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: []
        )
        let listing = Listing(
            id: "temu-live-1",
            retailer: Retailer.temu,
            title: "Black Ergonomic Office Chair",
            url: "https://www.temu.com/ae/black-ergonomic-office-chair-g-601099572358825.html",
            snippet: "Black ergonomic office chair with a mesh back.",
            imageUrl: nil
        )

        let product = try await service.extract(listing: listing, request: prefs, tavilyKey: "test-key")

        XCTAssertNotNil(product)
        XCTAssertEqual(product?.url, listing.url)
        XCTAssertEqual(product?.provenance, ProductProvenance.live)
        XCTAssertNil(product?.price, "A search snippet without a price must not create one")
        XCTAssertNil(product?.previewSize(), "A search snippet without dimensions must not create them")
        XCTAssertTrue(product?.source.contains("Tavily search result snippet") == true)
        XCTAssertTrue(product?.issues.contains(where: { $0.contains("search-result evidence only") }) == true)
    }
}
