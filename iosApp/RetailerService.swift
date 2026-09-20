import Foundation
import FitCheckShared

protocol HTTPTransport {
    func send(request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

final class URLSessionTransport: HTTPTransport {
    func send(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

struct RetailerStatus: Equatable {
    let storeName: String
    var statusText: String
    var products: [Product]
}

final class RetailerService {
    private let transport: HTTPTransport

    init(transport: HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    func searchAndExtract(
        store: Retailer,
        request: Preferences,
        tavilyKey: String
    ) async throws -> [Product] {
        guard !Task.isCancelled else { throw CancellationError() }
        guard !tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "RoomWise", code: 401, userInfo: [NSLocalizedDescriptionKey: "Tavily API key required for live retailer search."])
        }

        // 1. Tavily Search
        let queryParts = [
            request.colour,
            request.category,
            request.requiredFeatures.joined(separator: " "),
            request.budget != nil ? "under \(request.currency) \(request.budget!)" : nil,
            "UAE assembled dimensions"
        ].compactMap { $0 }
        let query = String(queryParts.joined(separator: " ").prefix(500))

        let searchBody: [String: Any] = [
            "query": query,
            "max_results": 4,
            "search_depth": "basic",
            "topic": "general",
            "country": "united arab emirates",
            "include_answer": false,
            "include_raw_content": false,
            "include_images": true,
            "include_domains": [store.domain]
        ]

        var searchReq = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
        searchReq.httpMethod = "POST"
        searchReq.addValue("application/json", forHTTPHeaderField: "Content-Type")
        searchReq.addValue("Bearer \(tavilyKey)", forHTTPHeaderField: "Authorization")
        searchReq.httpBody = try JSONSerialization.data(withJSONObject: searchBody)
        searchReq.timeoutInterval = 25.0

        let (searchData, searchResp) = try await transport.send(request: searchReq)
        guard (200...299).contains(searchResp.statusCode) else {
            throw NSError(domain: "RoomWise", code: searchResp.statusCode, userInfo: [NSLocalizedDescriptionKey: "Tavily search HTTP \(searchResp.statusCode)"])
        }

        guard let searchJson = try JSONSerialization.jsonObject(with: searchData) as? [String: Any],
              let results = searchJson["results"] as? [[String: Any]] else {
            return []
        }

        var candidateListings: [Listing] = []
        for item in results {
            guard let url = item["url"] as? String, store.accepts(url: url) else { continue }
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            let content = (item["content"] as? String) ?? ""
            let combined = title + " " + content
            guard combined.range(of: "chair|كرسي", options: .regularExpression) != nil else { continue }

            var imageUrl: String? = nil
            if let images = item["images"] as? [Any], let first = images.first {
                if let str = first as? String, str.hasPrefix("https://") { imageUrl = str }
                else if let dict = first as? [String: Any], let str = dict["url"] as? String, str.hasPrefix("https://") { imageUrl = str }
            }

            let listing = Listing(
                id: "\(store.name)-\(url.hashValue)",
                retailer: store,
                title: String(title.prefix(300)),
                url: url,
                snippet: String(content.prefix(6000)),
                imageUrl: imageUrl
            )
            if !candidateListings.contains(where: { $0.url == listing.url }) {
                candidateListings.append(listing)
            }
            if candidateListings.count >= 2 { break }
        }

        guard !candidateListings.isEmpty else { return [] }
        guard !Task.isCancelled else { throw CancellationError() }

        // 2. Tavily Extract
        var extractedProducts: [Product] = []
        for listing in candidateListings {
            guard !Task.isCancelled else { throw CancellationError() }
            do {
                let extractBody: [String: Any] = [
                    "urls": [listing.url],
                    "extract_depth": "basic",
                    "format": "text"
                ]
                var extractReq = URLRequest(url: URL(string: "https://api.tavily.com/extract")!)
                extractReq.httpMethod = "POST"
                extractReq.addValue("application/json", forHTTPHeaderField: "Content-Type")
                extractReq.addValue("Bearer \(tavilyKey)", forHTTPHeaderField: "Authorization")
                extractReq.httpBody = try JSONSerialization.data(withJSONObject: extractBody)
                extractReq.timeoutInterval = 25.0

                let (extData, extResp) = try await transport.send(request: extractReq)
                guard (200...299).contains(extResp.statusCode) else { continue }
                guard let extJson = try JSONSerialization.jsonObject(with: extData) as? [String: Any],
                      let extResults = extJson["results"] as? [[String: Any]],
                      let rawText = extResults.first?["raw_content"] as? String,
                      !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    continue
                }

                let retrievedAt = ISO8601DateFormatter().string(from: Date())
                let product = ProductExtractionKt.extractProduct(
                    listing: listing,
                    text: rawText,
                    request: request,
                    retrievedAt: retrievedAt
                )
                extractedProducts.append(product)
            } catch {
                // Keep partial results if one extraction fails
                NSLog("[RetailerService] Failed to extract listing \(listing.url): \(error.localizedDescription)")
            }
        }

        return extractedProducts
    }
}
