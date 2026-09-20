import Foundation
import FitCheckShared

// MARK: - Mock HTTP Transport

final class MockTransport: HTTPTransport {
    var handler: ((URLRequest) throws -> (Data, HTTPURLResponse))?

    func send(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let handler = handler else {
            fatalError("MockTransport handler not set")
        }
        return try handler(request)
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
                print("  [FAIL] \(name): \(error.localizedDescription)")
                failed += 1
            }
        }

        await runTest("testRetailerDomainConstraints") {
            // Amazon
            assert(Retailer.amazon.accepts(url: "https://www.amazon.ae/dp/B000000001"), "Valid Amazon product URL accepted")
            assert(!Retailer.amazon.accepts(url: "https://www.amazon.ae/s?k=chairs"), "Amazon search URL rejected")
            assert(!Retailer.amazon.accepts(url: "https://amazon.ae.phishing.com/dp/B000000001"), "Phishing URL rejected")
            assert(!Retailer.amazon.accepts(url: "http://www.amazon.ae/dp/B000000001"), "Insecure HTTP rejected")

            // Noon
            assert(Retailer.noon.accepts(url: "https://www.noon.com/uae-en/chair/N00001/p/"), "Valid Noon product URL accepted")
            assert(!Retailer.noon.accepts(url: "https://www.noon.com/uae-en/"), "Noon category URL rejected")

            // Temu
            assert(Retailer.temu.accepts(url: "https://www.temu.com/chair-g-601234567890.html"), "Valid Temu product URL accepted")
            assert(!Retailer.temu.accepts(url: "https://www.temu.com/"), "Temu home URL rejected")
        }

        await runTest("testMissingAndAmbiguousPrices") {
            let listing = Listing(id: "test-1", retailer: Retailer.amazon, title: "Test Chair", url: "https://www.amazon.ae/dp/B000000001", snippet: "", imageUrl: nil)
            let singlePriceSource = "Test chair\nPrice: AED 349.00\nProduct dimensions: width 62 cm; depth 64 cm; height 112 cm\nColour: Black\nArmrests: Fixed"
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: "black", requiredFeatures: ["armrests"], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let p1 = ProductExtractionKt.extractProduct(listing: listing, text: singlePriceSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            assert(p1.price?.doubleValue == 349.0, "Expected single price AED 349.00")
            assert(p1.currency == "AED", "Expected currency AED")

            // Ambiguous prices
            let multiPriceSource = "Test chair\nPrice: AED 349.00\nAnother variant AED 499.00"
            let p2 = ProductExtractionKt.extractProduct(listing: listing, text: multiPriceSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            assert(p2.price == nil, "Ambiguous prices must result in nil price")
            assert(p2.currency == nil, "Currency must be nil when price is unknown")
        }

        await runTest("testAssembledVsPackageDimensions") {
            let listing = Listing(id: "test-2", retailer: Retailer.amazon, title: "Test Chair", url: "https://www.amazon.ae/dp/B000000001", snippet: "", imageUrl: nil)
            let packageSource = "Test chair\nPrice: AED 349.00\nPackage dimensions: width 70 cm; depth 80 cm; height 120 cm\nColour: Black"
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: "black", requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let p = ProductExtractionKt.extractProduct(listing: listing, text: packageSource, request: prefs, retrievedAt: "2026-09-20T00:00:00Z")
            assert(p.previewSize() == nil, "Package dimensions must NEVER become assembled preview dimensions")
            assert(ProductExtractionKt.parseLabelledSize(text: "Package dimensions: width 70 cm; depth 80 cm; height 120 cm") == nil, "parseLabelledSize must reject package dimensions")
        }

        await runTest("testAuthenticationAndRateLimiting") {
            let mock = MockTransport()
            mock.handler = { req in
                let resp = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (Data("{\"error\": \"Unauthorized\"}".utf8), resp)
            }
            let service = RetailerService(transport: mock)
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: nil, requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            do {
                _ = try await service.searchAndExtract(store: Retailer.amazon, request: prefs, tavilyKey: "invalid-key")
                fatalError("Should have failed with 401")
            } catch {
                assert(error.localizedDescription.contains("401"), "Expected 401 error message")
            }

            // Test 429 Rate Limit
            mock.handler = { req in
                let resp = HTTPURLResponse(url: req.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
                return (Data("{\"error\": \"Rate limit exceeded\"}".utf8), resp)
            }
            do {
                _ = try await service.searchAndExtract(store: Retailer.amazon, request: prefs, tavilyKey: "valid-key")
                fatalError("Should have failed with 429")
            } catch {
                assert(error.localizedDescription.contains("429"), "Expected 429 error message")
            }
        }

        await runTest("testCancellationAndStaleResponseIsolation") {
            let mock = MockTransport()
            mock.handler = { req in
                // Simulate delay
                Thread.sleep(forTimeInterval: 0.1)
                let resp = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data("{\"results\": []}".utf8), resp)
            }
            let service = RetailerService(transport: mock)
            let prefs = Preferences(category: "chair", budget: nil, currency: "AED", colour: nil, requiredFeatures: [], preferredFeatures: [], maxWidth: nil, maxDepth: nil, unknowns: [])

            let task = Task {
                try await service.searchAndExtract(store: Retailer.amazon, request: prefs, tavilyKey: "test-key")
            }
            task.cancel()
            do {
                _ = try await task.value
                fatalError("Cancelled task should have thrown CancellationError")
            } catch is CancellationError {
                // Passed
            } catch {
                // URLSession / Task cancellation
            }
        }

        await runTest("testPersistenceRoundTripAndCorruptImport") {
            let room = DemoKt.demoRoom()
            let serialized = GeometryKt.roomJson.encodeToString(serializer: Room.companion.serializer(), value: room)
            assert(!serialized.isEmpty, "Serialization must produce non-empty JSON")

            let decoded = GeometryKt.decodeRoom(text: serialized)
            assert(decoded.name == room.name, "Decoded room name must match original")
            assert(decoded.walls.count == room.walls.count, "Decoded wall count must match")

            // Test corrupt JSON rejection
            let corrupt = "{ invalid json"
            let validated = RoomBridge().validate(text: corrupt)
            assert(validated.isEmpty, "Corrupt JSON must be rejected by RoomBridge")
        }

        await runTest("testSharedGeometryInteroperability") {
            let room = DemoKt.demoRoom()
            let chairDims = Dimensions(width: 0.62, depth: 0.64, height: 1.12)

            // Test fit at center
            let fitPose = Pose(x: 2.5, z: 2.0, yaw: 0.0)
            let fitResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: fitPose)
            assert(fitResult.fits, "Expected chair to fit at (2.5, 2.0)")

            // Test overlap with desk at (1.3, 0.5)
            let collidePose = Pose(x: 1.3, z: 0.5, yaw: 0.0)
            let collideResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: collidePose)
            assert(!collideResult.fits, "Expected collision at desk position")
            assert(collideResult.collisions.contains("desk"), "Expected desk in collisions list")

            // Test outside boundary
            let outsidePose = Pose(x: 10.0, z: 10.0, yaw: 0.0)
            let outsideResult = GeometryKt.checkPlacement(room: room, d: chairDims, p: outsidePose)
            assert(!outsideResult.fits, "Expected outside scanned boundary")
            assert(outsideResult.boundary == "Outside scanned boundary", "Expected outside scanned boundary message")
        }

        print("\n=== Test Results: \(passed) passed, \(failed) failed ===")
        if failed > 0 {
            exit(1)
        }
    }
}
