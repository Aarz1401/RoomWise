import Foundation
import SwiftUI
import FitCheckShared

/// In-memory credentials for this session only. Never written to disk, exported rooms, or logs.
final class SessionCredentials: ObservableObject {
    @Published var provider: String = "openai" // "openai" or "anthropic"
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
        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "API key is required for live search."
        }
        if tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Tavily search key is required for live retailer search."
        }
        if model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Model ID is required (e.g. gpt-4o or claude-3-5-sonnet-20241022)."
        }
        return nil
    }
}

/// Local persistence of accepted rooms and session state.
enum RoomPersistence {
    private static let savedRoomKey = "roomwise_saved_room_json"
    private static let lastQueryKey = "roomwise_last_search_query"

    static func saveRoom(json: String) {
        guard !json.isEmpty else { return }
        UserDefaults.standard.set(json, forKey: savedRoomKey)
    }

    static func loadSavedRoom() -> Room? {
        guard let json = UserDefaults.standard.string(forKey: savedRoomKey), !json.isEmpty else {
            return nil
        }
        return GeometryKt.decodeRoom(text: json)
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

    /// Exports a validated room to a temporary JSON file for sharing.
    static func createExportFile(for room: Room) -> URL? {
        let validated = RoomBridge().validate(text: GeometryKt.roomJson.encodeToString(serializer: Room.companion.serializer(), value: room))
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
