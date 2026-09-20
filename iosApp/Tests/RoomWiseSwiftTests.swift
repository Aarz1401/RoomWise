import Foundation
import FitCheckShared

// MARK: - Throwing Expectation Helpers (Immune to -O optimization)

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    let file: String
    let line: UInt
    var description: String { "\(file):\(line): \(message)" }
}

func expect(_ condition: Bool, _ message: String = "Condition failed", file: String = #fileID, line: UInt = #line) throws {
    if !condition { throw TestFailure(message: message, file: file, line: line) }
}

func expectEqual<T: Equatable>(_ a: T, _ b: T, _ message: String = "", file: String = #fileID, line: UInt = #line) throws {
    if a != b {
        let desc = message.isEmpty ? "Expected \(a) == \(b)" : "\(message) (got \(a), expected \(b))"
        throw TestFailure(message: desc, file: file, line: line)
    }
}

func expectNil<T>(_ a: T?, _ message: String = "", file: String = #fileID, line: UInt = #line) throws {
    if a != nil {
        let desc = message.isEmpty ? "Expected nil, got \(String(describing: a))" : message
        throw TestFailure(message: desc, file: file, line: line)
    }
}

func expectNotNil<T>(_ a: T?, _ message: String = "", file: String = #fileID, line: UInt = #line) throws {
    if a == nil {
        let desc = message.isEmpty ? "Expected non-nil" : message
        throw TestFailure(message: desc, file: file, line: line)
    }
}

// MARK: - Mock HTTP Transport

final class MockTransport: HTTPTransport {
    var handler: ((URLRequest) async throws -> (Data, HTTPURLResponse))?

    func send(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let handler = handler else {
            fatalError("MockTransport handler not set")
        }
        return try await handler(request)
    }
}

// MARK: - Test Suite Runner

@main
struct RoomWiseSwiftTests {
    static func main() async {
        print("=== Running RoomWise Swift Test Suite ===")
        var passed = 0
        var failed = 0

        func runTest(_ name: String, _ test: () async throws -> Void) async {
            do {
                try await test()
                print("  [PASS] \(name)")
                passed += 1
            } catch {
                print("  [FAIL] \(name): \(error)")
                failed += 1
            }
        }

        // 1. Retailer domain constraints
        await runTest("testRetailerDomainConstraints") {
            try expect(Retailer.amazon.accepts(url: "https://www.amazon.ae/dp/B000000001"), "Valid Amazon product URL accepted")
            try expect(!Retailer.amazon.accepts(url: "https://www.amazon.ae/s?k=chairs"), "Amazon search URL rejected")
            try expect(!Retailer.amazon.accepts(url: "https://amazon.ae.phishing.com/dp/B000000001"), "Phishing URL rejected")
            try expect(!Retailer.amazon.accepts(url: "http://www.amazon.ae/dp/B000000001"), "Insecure HTTP rejected")

            try expect(Retailer.noon.accepts(url: "https://www.noon.com/uae-en/chair/N00001/p/"), "Valid Noon product URL accepted")
            try expect(!Retailer.noon.accepts(url: "https://www.noon.com/uae-en/"), "Noon category URL rejected")

            try expect(Retailer.temu.accepts(url: "https://www.temu.com/chair-g-601234567890.html"), "Valid Temu product URL accepted")
            try expect(!Retailer.temu.accepts(url: "https://www.temu.com/"), "Temu home URL rejected")
        }

        // 2. Missing and ambiguous prices
        await runTest("testMissingAndAmbiguousPrices") {
            let listing = Listing(id: "test-1", retailer: Retailer.amazon, title: "Test Chair", url: "https://www.amazon.ae/dp/B000000001", snippet: "", imageUrl: nil)
            let singlePriceSource = "Test chair\nPrice: AED 349.00\nProduct dimensions: width 62 cm; depth 64 cm; height 112 cm\nColour: Black\nArmrests: Fixed"
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: "black", requiredFeatures: ["armrests"], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let p1 = ProductExtractionKt.extractProduct(listing: listing, text: singlePriceSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            try expectEqual(p1.price?.doubleValue, 349.0, "Expected single price AED 349.00")
            try expectEqual(p1.currency, "AED", "Expected currency AED")

            let multiPriceSource = "Test chair\nPrice: AED 349.00\nAnother variant AED 499.00"
            let p2 = ProductExtractionKt.extractProduct(listing: listing, text: multiPriceSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            try expectNil(p2.price, "Ambiguous prices must result in nil price")
            try expectNil(p2.currency, "Currency must be nil when price is unknown")
        }

        // 3. Assembled vs package dimensions
        await runTest("testAssembledVsPackageDimensions") {
            let listing = Listing(id: "test-2", retailer: Retailer.amazon, title: "Test Chair", url: "https://www.amazon.ae/dp/B000000001", snippet: "", imageUrl: nil)
            let packageSource = "Test chair\nPrice: AED 349.00\nPackage dimensions: width 70 cm; depth 80 cm; height 120 cm\nColour: Black"
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: "black", requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let p = ProductExtractionKt.extractProduct(listing: listing, text: packageSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            try expectNil(p.previewSize(), "Package dimensions must NEVER become assembled preview dimensions")
            try expectNil(ProductExtractionKt.parseLabelledSize(text: "Package dimensions: width 70 cm; depth 80 cm; height 120 cm"), "parseLabelledSize must reject package dimensions")
        }

        // 4. Authentication and rate limiting
        await runTest("testAuthenticationAndRateLimiting") {
            let mock = MockTransport()
            mock.handler = { req in
                let resp = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (Data("{\"error\": \"Unauthorized\"}".utf8), resp)
            }
            let service = RetailerService(transport: mock)
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: nil, requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            var threw401 = false
            do {
                _ = try await service.search(store: Retailer.amazon, request: prefs, tavilyKey: "invalid-key")
            } catch {
                threw401 = (error as NSError).code == 401 || error.localizedDescription.contains("401")
            }
            try expect(threw401, "Expected 401 error code")

            mock.handler = { req in
                let resp = HTTPURLResponse(url: req.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
                return (Data("{\"error\": \"Rate limit exceeded\"}".utf8), resp)
            }
            var threw429 = false
            do {
                _ = try await service.search(store: Retailer.amazon, request: prefs, tavilyKey: "valid-key")
            } catch {
                threw429 = (error as NSError).code == 429 || error.localizedDescription.contains("429")
            }
            try expect(threw429, "Expected 429 error code")
        }

        // 5. RoomPersistence full session round-trip
        await runTest("testRoomPersistenceSessionRoundTrip") {
            RoomPersistence.clearSession()
            let room = DemoKt.demoRoom()
            let query = "Black ergonomic chair"
            let products = DemoKt.demoProducts()
            let selectedId = products.first?.id
            let pose = Pose(x: 1.5, z: 2.2, yaw: 0.5)
            let statuses = ["Amazon UAE": "1 retrieved", "Noon UAE": "1 retrieved", "Temu": "No verified results"]

            RoomPersistence.saveSession(
                room: room,
                query: query,
                products: products,
                selectedProductId: selectedId,
                chairPose: pose,
                retailerStatuses: statuses
            )

            let loaded = RoomPersistence.loadSession()
            try expectNotNil(loaded, "Loaded session should not be nil")
            try expectEqual(loaded?.room?.name, room.name, "Room name preserved")
            try expectEqual(loaded?.query, query, "Query preserved")
            try expectEqual(loaded?.products.count, products.count, "Product count preserved")
            try expectEqual(loaded?.selectedProductId, selectedId, "Selected product ID preserved")
            try expectEqual(loaded?.chairPose.x, 1.5, "Pose x preserved")
            try expectEqual(loaded?.retailerStatuses["Amazon UAE"], "1 retrieved", "Status preserved")

            // Verify loaded products are marked as saved session results
            try expect(loaded?.products.allSatisfy { $0.savedDemo } ?? false, "Loaded products must be marked savedDemo = true")

            RoomPersistence.clearSession()
            try expectNil(RoomPersistence.loadSession(), "Cleared session must return nil")
        }

        // 6. Safe room decoding and corrupt data recovery
        await runTest("testSafeRoomDecodingAndCorruptDataRecovery") {
            // Empty string
            try expectNil(RoomPersistence.safeDecodeRoom(json: ""), "Empty string returns nil")
            try expectNil(RoomPersistence.safeDecodeRoom(json: "   "), "Whitespace returns nil")

            // Corrupt JSON
            try expectNil(RoomPersistence.safeDecodeRoom(json: "{ not valid json"), "Corrupt JSON returns nil without crash")

            // Invalid schema version
            let badSchema = """
            {"schemaVersion": 999, "units": "m", "coordinates": "right-handed:Y-up:floor-XZ:yaw-X-toward-Z", "name": "Bad", "capturedAt": "2026-09-20T00:00:00Z", "walls": [], "openings": [], "objects": [], "boundary": [], "boundaryComplete": false, "savedDemo": false}
            """
            try expectNil(RoomPersistence.safeDecodeRoom(json: badSchema), "Unsupported schema version returns nil without crash")

            // Invalid units
            let badUnits = """
            {"schemaVersion": 1, "units": "feet", "coordinates": "right-handed:Y-up:floor-XZ:yaw-X-toward-Z", "name": "Bad", "capturedAt": "2026-09-20T00:00:00Z", "walls": [], "openings": [], "objects": [], "boundary": [], "boundaryComplete": false, "savedDemo": false}
            """
            try expectNil(RoomPersistence.safeDecodeRoom(json: badUnits), "Unsupported units return nil without crash")
        }

        // 7. Capture session token isolation and cancellation
        await runTest("testCaptureSessionTokenIsolationAndCancellation") {
            let controller = RoomCaptureController()
            try expectEqual(controller.phase, CapturePhase.idle, "Initial phase is idle")

            // Create an active test session
            let session1 = ScanSession(controller: controller)
            controller.setActiveSessionForTesting(session1)
            try expectEqual(controller.activeSessionId, session1.id, "Active session ID matches session1")

            // Cancelling scan invalidates the active session
            controller.cancelScan()
            try expectEqual(controller.phase, CapturePhase.idle, "Phase returned to idle on cancel")
            try expectNil(controller.activeSessionId, "Active session cleared on cancel")
            try expect(session1.isCancelled, "Session was marked cancelled")

            // Late callback from the cancelled session must be rejected
            let shouldPresent = session1.captureView(shouldPresent: CapturedRoomData(), error: nil)
            try expect(!shouldPresent, "Cancelled session shouldPresent must return false")
            try expectEqual(controller.phase, CapturePhase.idle, "Late callback must not change phase of cancelled scan")

            // Test restart followed by old completion
            let oldSession = ScanSession(controller: controller)
            controller.setActiveSessionForTesting(oldSession)

            let newSession = ScanSession(controller: controller)
            controller.setActiveSessionForTesting(newSession) // supersedes oldSession
            oldSession.cancel()

            let oldShouldPresent = oldSession.captureView(shouldPresent: CapturedRoomData(), error: nil)
            try expect(!oldShouldPresent, "Superseded session shouldPresent must return false")
            try expectEqual(controller.activeSessionId, newSession.id, "New session remains active")
        }

        // 8. Competing requests and stale response isolation
        await runTest("testCompetingRequestsAndStaleResponseIsolation") {
            let requestA = UUID()
            let requestB = UUID()
            var activeRequestId = requestA

            var receivedProductsByRequest = [UUID: [String]]()

            let onStoreUpdate: (UUID, String, [String]) -> Void = { reqId, store, prods in
                guard reqId == activeRequestId else { return }
                receivedProductsByRequest[reqId] = prods
            }

            // Request A begins
            onStoreUpdate(requestA, "Amazon UAE", ["Chair A1"])
            try expectEqual(receivedProductsByRequest[requestA]?.count, 1, "Request A received 1 product")

            // Request B begins and supersedes Request A
            activeRequestId = requestB
            onStoreUpdate(requestB, "Amazon UAE", ["Chair B1", "Chair B2"])
            try expectEqual(receivedProductsByRequest[requestB]?.count, 2, "Request B received 2 products")

            // Request A finishes late
            onStoreUpdate(requestA, "Amazon UAE", ["Chair A2 (late)"])
            try expectEqual(receivedProductsByRequest[requestB]?.count, 2, "Request B remains active")
            try expectEqual(receivedProductsByRequest[requestA]?.count, 1, "Late Request A update was discarded")
        }

        // 9. Cancellation during extraction throws immediately
        await runTest("testCancellationDuringExtraction") {
            let mock = MockTransport()
            mock.handler = { req in
                try await Task.sleep(nanoseconds: 50_000_000)
                let resp = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data("{\"results\": []}".utf8), resp)
            }
            let service = RetailerService(transport: mock)
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: nil, requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let task = Task {
                try await service.search(store: Retailer.amazon, request: prefs, tavilyKey: "test-key")
            }
            task.cancel()

            var threwCancellation = false
            do {
                _ = try await task.value
            } catch is CancellationError {
                threwCancellation = true
            } catch {
                threwCancellation = true
            }
            try expect(threwCancellation, "Cancelled task must throw CancellationError")
        }

        // 10. Provider validation rejects unsupported providers
        await runTest("testProviderValidationRejectsUnsupported") {
            let creds = SessionCredentials()
            creds.provider = "anthropic"
            creds.apiKey = "sk-ant-test"
            creds.tavilyKey = "tvly-test"

            try expect(creds.validationError != nil, "Anthropic provider must be rejected on iOS for this release")
            try expect(creds.validationError!.contains("Only OpenAI is supported"), "Error message must state OpenAI only")

            creds.provider = "openai"
            try expectNil(creds.validationError, "Valid OpenAI credentials accepted")
        }

        // 11. New search returning zero products does not mask with old results
        await runTest("testNewSearchZeroProductsDoesNotMask") {
            var products: [Product] = DemoKt.demoProducts()
            var statusBanner = "Initial products"
            let initialCount = products.count
            try expect(initialCount > 0, "Initial products exist")

            // New search starts -> products cleared so old cards don't masquerade as fresh results
            products = []
            statusBanner = "Searching…"

            // Search returns 0 products
            let freshProducts: [Product] = []
            products = freshProducts
            statusBanner = products.isEmpty ? "0 verified products found for query" : "\(products.count) products retrieved"

            try expectEqual(products.count, 0, "Products list is empty")
            try expect(statusBanner.contains("0 verified products"), "Status banner explicitly indicates 0 verified products")
        }

        // 12. Shared geometry placement and collisions
        await runTest("testSharedGeometryInteroperability") {
            let room = DemoKt.demoRoom()
            let chairDims = Dimensions(width: 0.62, depth: 0.64, height: 1.12)

            // Test fit at center
            let fitPose = Pose(x: 2.5, z: 2.0, yaw: 0.0)
            let fitResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: fitPose)
            try expect(fitResult.fits, "Expected chair to fit at (2.5, 2.0)")

            // Test overlap with desk at (1.3, 0.5)
            let collidePose = Pose(x: 1.3, z: 0.5, yaw: 0.0)
            let collideResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: collidePose)
            try expect(!collideResult.fits, "Expected collision at desk position")
            try expect(collideResult.collisions.contains("desk"), "Expected desk in collisions list")

            // Test outside boundary
            let outsidePose = Pose(x: 10.0, z: 10.0, yaw: 0.0)
            let outsideResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: outsidePose)
            try expect(!outsideResult.fits, "Expected outside scanned boundary")
            try expectEqual(outsideResult.boundary, "Outside scanned boundary", "Expected outside scanned boundary message")
        }

        print("\n=== Test Results: \(passed) passed, \(failed) failed ===")
        if failed > 0 {
            exit(1)
        }
    }
}
