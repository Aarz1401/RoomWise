import Foundation
import SwiftUI
import FitCheckShared

/// In-memory credentials for this session only. Never written to disk, exported rooms, or logs.
final class SessionCredentials: ObservableObject {
    @Published var provider: String = "openai" // OpenAI only for this release
    @Published var model: String = "gpt-4o"
    @Published var apiKey: String = ""
    @Published var tavilyKey: String = ""

    func clear() {
        apiKey = ""
        tavilyKey = ""
    }

    var hasKeys: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var validationError: String? {
        let p = provider.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard p == "openai" else {
            return "Only OpenAI is supported on iOS for this release. Configured provider '\(provider)' is unsupported."
        }
        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "OpenAI API key is required for live search."
        }
        if tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Tavily search key is required for live retailer search."
        }
        if model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Model ID is required (e.g. gpt-4o)."
        }
        return nil
    }
}

struct SavedSession {
    let room: Room?
    let query: String
    let products: [Product]
    let selectedProductId: String?
    let chairPose: Pose
    let retailerStatuses: [String: String]
}

/// Local persistence of accepted rooms and session state.
enum RoomPersistence {
    private static let savedRoomKey = "roomwise_saved_room_json"
    private static let lastQueryKey = "roomwise_last_search_query"
    private static let savedProductsKey = "roomwise_saved_products_json"
    private static let savedSelectedProductKey = "roomwise_saved_selected_product_id"
    private static let savedChairPoseKey = "roomwise_saved_chair_pose"
    private static let savedStatusesKey = "roomwise_saved_retailer_statuses"

    static func safeDecodeRoom(json: String) -> Room? {
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let validated = RoomBridge().validate(text: trimmed)
        guard !validated.isEmpty else { return nil }
        return RoomBridge().safeDecode(text: validated)
    }

    static func saveRoom(json: String) {
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let validated = RoomBridge().validate(text: trimmed)
        guard !validated.isEmpty else { return }
        UserDefaults.standard.set(validated, forKey: savedRoomKey)
    }

    static func loadSavedRoom() -> Room? {
        guard let json = UserDefaults.standard.string(forKey: savedRoomKey), !json.isEmpty else {
            return nil
        }
        return safeDecodeRoom(json: json)
    }

    static func clearSavedRoom() {
        UserDefaults.standard.removeObject(forKey: savedRoomKey)
    }

    static func saveLastQuery(_ query: String) {
        UserDefaults.standard.set(query, forKey: lastQueryKey)
    }

    static func loadLastQuery() -> String {
        UserDefaults.standard.string(forKey: lastQueryKey) ?? "Black office chair with armrests under AED 400"
    }

    static func saveSession(
        room: Room?,
        query: String,
        products: [Product],
        selectedProductId: String?,
        chairPose: Pose,
        retailerStatuses: [String: String]
    ) {
        if let room = room {
            let roomJson = RoomBridge().encodeRoom(room: room)
            if !roomJson.isEmpty {
                UserDefaults.standard.set(roomJson, forKey: savedRoomKey)
            }
        }
        UserDefaults.standard.set(query, forKey: lastQueryKey)

        let productsJson = RoomBridge().encodeProducts(products: products)
        UserDefaults.standard.set(productsJson, forKey: savedProductsKey)

        if let selectedId = selectedProductId {
            UserDefaults.standard.set(selectedId, forKey: savedSelectedProductKey)
        } else {
            UserDefaults.standard.removeObject(forKey: savedSelectedProductKey)
        }

        let poseDict: [String: Double] = ["x": chairPose.x, "z": chairPose.z, "yaw": chairPose.yaw]
        if let poseData = try? JSONSerialization.data(withJSONObject: poseDict) {
            UserDefaults.standard.set(poseData, forKey: savedChairPoseKey)
        }

        if let statusData = try? JSONSerialization.data(withJSONObject: retailerStatuses) {
            UserDefaults.standard.set(statusData, forKey: savedStatusesKey)
        }
    }

    static func loadSession() -> SavedSession? {
        let room = loadSavedRoom()
        let query = UserDefaults.standard.string(forKey: lastQueryKey) ?? loadLastQuery()

        var products: [Product] = []
        if let productsJson = UserDefaults.standard.string(forKey: savedProductsKey), !productsJson.isEmpty {
            let decoded = RoomBridge().decodeProducts(text: productsJson)
            products = decoded.map { p in
                p.doCopy(
                    id: p.id,
                    retailer: p.retailer,
                    title: p.title,
                    url: p.url,
                    imageUrl: p.imageUrl,
                    price: p.price,
                    currency: p.currency,
                    retrievedAt: p.retrievedAt,
                    variant: p.variant,
                    seller: p.seller,
                    dimensions: p.dimensions,
                    features: p.features,
                    delivery: p.delivery,
                    availability: p.availability,
                    issues: p.issues,
                    source: p.source,
                    savedDemo: true
                )
            }
        }

        let selectedId = UserDefaults.standard.string(forKey: savedSelectedProductKey)

        var pose = Pose(x: 2.0, z: 2.0, yaw: 0.0)
        if let poseData = UserDefaults.standard.data(forKey: savedChairPoseKey),
           let poseDict = (try? JSONSerialization.jsonObject(with: poseData)) as? [String: Double],
           let x = poseDict["x"], let z = poseDict["z"], let yaw = poseDict["yaw"] {
            pose = Pose(x: x, z: z, yaw: yaw)
        }

        var statuses: [String: String] = [
            "Amazon UAE": "Saved session",
            "Noon UAE": "Saved session",
            "Temu": "Saved session"
        ]
        if let statusData = UserDefaults.standard.data(forKey: savedStatusesKey),
           let statusDict = (try? JSONSerialization.jsonObject(with: statusData)) as? [String: String] {
            statuses = statusDict
        }

        guard room != nil || !products.isEmpty || UserDefaults.standard.string(forKey: lastQueryKey) != nil else {
            return nil
        }

        return SavedSession(
            room: room,
            query: query,
            products: products,
            selectedProductId: selectedId,
            chairPose: pose,
            retailerStatuses: statuses
        )
    }

    static func clearSession() {
        UserDefaults.standard.removeObject(forKey: savedRoomKey)
        UserDefaults.standard.removeObject(forKey: lastQueryKey)
        UserDefaults.standard.removeObject(forKey: savedProductsKey)
        UserDefaults.standard.removeObject(forKey: savedSelectedProductKey)
        UserDefaults.standard.removeObject(forKey: savedChairPoseKey)
        UserDefaults.standard.removeObject(forKey: savedStatusesKey)
    }

    /// Exports a validated room to a temporary JSON file for sharing.
    static func createExportFile(for room: Room) -> URL? {
        let roomText = RoomBridge().encodeRoom(room: room)
        let validated = RoomBridge().validate(text: roomText)
        guard !validated.isEmpty, let data = validated.data(using: .utf8) else { return nil }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("RoomWise-room.json")
        do {
            try data.write(to: tempURL, options: .atomic)
            return tempURL
        } catch {
            return nil
        }
    }
}
