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
    var onDiagnostic: ((String) -> Void)? = nil

    init(transport: HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    /// Case-insensitive chair matching across English and Arabic terms.
    static func isChairMatch(title: String, content: String) -> Bool {
        let combined = title + " " + content
        return combined.range(of: "chair|كرسي", options: [.regularExpression, .caseInsensitive]) != nil
    }

    func search(
        store: Retailer,
        request: Preferences,
        tavilyKey: String,
        onDiagnostic: ((String) -> Void)? = nil
    ) async throws -> [Listing] {
        let diag = onDiagnostic ?? self.onDiagnostic
        guard !Task.isCancelled else { throw CancellationError() }
        let trimmedKey = tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw NSError(domain: "RoomWise", code: 401, userInfo: [NSLocalizedDescriptionKey: "Tavily API key required for live retailer search."])
        }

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
        searchReq.addValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        searchReq.httpBody = try JSONSerialization.data(withJSONObject: searchBody)
        searchReq.timeoutInterval = 25.0

        let (searchData, searchResp) = try await transport.send(request: searchReq)
        guard (200...299).contains(searchResp.statusCode) else {
            diag?("\(store.label): Tavily search returned HTTP \(searchResp.statusCode)")
            throw NSError(domain: "RoomWise", code: searchResp.statusCode, userInfo: [NSLocalizedDescriptionKey: "Tavily search HTTP \(searchResp.statusCode)"])
        }

        guard let searchJson = try JSONSerialization.jsonObject(with: searchData) as? [String: Any],
              let results = searchJson["results"] as? [[String: Any]] else {
            diag?("\(store.label): Tavily search returned unparseable JSON")
            return []
        }

        if results.isEmpty {
            diag?("\(store.label): Tavily search returned 0 candidates")
            return []
        }

        var candidateListings: [Listing] = []
        for item in results {
            guard let url = item["url"] as? String else { continue }
            guard store.accepts(url: url) else {
                diag?("\(store.label): URL rejected (not a valid product page): \(url)")
                continue
            }
            guard let title = item["title"] as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                diag?("\(store.label): Candidate skipped (missing title)")
                continue
            }
            let content = (item["content"] as? String) ?? ""
            guard Self.isChairMatch(title: title, content: content) else {
                diag?("\(store.label): Candidate skipped (not a chair match): \"\(title.prefix(60))\"")
                continue
            }

            var imageUrl: String? = nil
            if let images = item["images"] as? [Any], let first = images.first {
                if let str = first as? String, str.hasPrefix("https://") { imageUrl = str }
                else if let dict = first as? [String: Any], let str = dict["url"] as? String, str.hasPrefix("https://") { imageUrl = str }
            }

            let listing = Listing(
                id: "\(store.name)-\(abs(url.hashValue))",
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

        diag?("\(store.label): \(candidateListings.count) verified product candidates found")
        return candidateListings
    }

    func extract(
        listing: Listing,
        request: Preferences,
        tavilyKey: String,
        onDiagnostic: ((String) -> Void)? = nil
    ) async throws -> Product? {
        let diag = onDiagnostic ?? self.onDiagnostic
        guard !Task.isCancelled else { throw CancellationError() }
        let trimmedKey = tavilyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw NSError(domain: "RoomWise", code: 401, userInfo: [NSLocalizedDescriptionKey: "Tavily API key required for live retailer search."])
        }

        let extractBody: [String: Any] = [
            "urls": [listing.url],
            "extract_depth": "basic",
            "format": "text"
        ]
        var extractReq = URLRequest(url: URL(string: "https://api.tavily.com/extract")!)
        extractReq.httpMethod = "POST"
        extractReq.addValue("application/json", forHTTPHeaderField: "Content-Type")
        extractReq.addValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        extractReq.httpBody = try JSONSerialization.data(withJSONObject: extractBody)
        extractReq.timeoutInterval = 25.0

        let (extData, extResp) = try await transport.send(request: extractReq)
        guard (200...299).contains(extResp.statusCode) else {
            diag?("\(listing.retailer.label): Tavily extract returned HTTP \(extResp.statusCode) for \(listing.url)")
            throw NSError(domain: "RoomWise", code: extResp.statusCode, userInfo: [NSLocalizedDescriptionKey: "Tavily extract HTTP \(extResp.statusCode)"])
        }

        guard let extJson = try JSONSerialization.jsonObject(with: extData) as? [String: Any],
              let extResults = extJson["results"] as? [[String: Any]],
              let rawText = extResults.first?["raw_content"] as? String,
              !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            diag?("\(listing.retailer.label): Tavily extract returned empty content for \(listing.url)")
            return nil
        }

        let retrievedAt = ISO8601DateFormatter().string(from: Date())
        let product = ProductExtractionKt.extractProduct(
            listing: listing,
            text: rawText,
            request: request,
            retrievedAt: retrievedAt
        )

        // Ensure product is marked as LIVE provenance
        let liveProduct = product.doCopy(
            id: product.id,
            retailer: product.retailer,
            title: product.title,
            url: product.url,
            imageUrl: product.imageUrl,
            price: product.price,
            currency: product.currency,
            retrievedAt: product.retrievedAt,
            variant: product.variant,
            seller: product.seller,
            dimensions: product.dimensions,
            features: product.features,
            delivery: product.delivery,
            availability: product.availability,
            issues: product.issues,
            source: product.source,
            savedDemo: false,
            provenance: ProductProvenance.live
        )

        if liveProduct.previewSize() == nil {
            diag?("\(listing.retailer.label): Extracted product has missing/unverified dimensions: \"\(liveProduct.title.prefix(50))\"")
        } else {
            diag?("\(listing.retailer.label): Extracted product with verified dimensions: \"\(liveProduct.title.prefix(50))\"")
        }

        return liveProduct
    }

    func searchAndExtract(
        store: Retailer,
        request: Preferences,
        tavilyKey: String,
        onDiagnostic: ((String) -> Void)? = nil
    ) async throws -> [Product] {
        guard !Task.isCancelled else { throw CancellationError() }
        let listings = try await search(store: store, request: request, tavilyKey: tavilyKey, onDiagnostic: onDiagnostic)
        guard !listings.isEmpty else { return [] }

        var products: [Product] = []
        for listing in listings {
            guard !Task.isCancelled else { throw CancellationError() }
            do {
                if let product = try await extract(listing: listing, request: request, tavilyKey: tavilyKey, onDiagnostic: onDiagnostic) {
                    products.append(product)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                onDiagnostic?("\(store.label): Extraction failed for \(listing.url): \(error.localizedDescription)")
            }
        }
        return products
    }
}
