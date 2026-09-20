import SwiftUI
import RoomPlan
import AVFoundation
import simd
import FitCheckShared

private let forestGreen = Color(red: 0.14, green: 0.29, blue: 0.21)
private let sageSurface = Color(red: 0.94, green: 0.95, blue: 0.94)
private let sageBorder = Color(red: 0.86, green: 0.89, blue: 0.87)
private let openingsAmber = Color(red: 0.73, green: 0.41, blue: 0.13)
private let charcoalText = Color(red: 0.09, green: 0.13, blue: 0.11)

extension Product: @retroactive Identifiable {}

@main
struct FitCheckApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @StateObject private var capture = RoomCaptureController()
    @StateObject private var credentials = SessionCredentials()

    @State private var activeRoom: Room
    @State private var queryText: String
    @State private var sampleMode: Bool = true
    @State private var isSearching: Bool = false
    @State private var searchTask: Task<Void, Never>? = nil
    @State private var activeRequestId: UUID = UUID()

    @State private var searchLogs: [String] = []
    @State private var retailerStatuses: [String: String]
    @State private var products: [Product]
    @State private var selectedProduct: Product?
    @State private var chairPose: Pose

    // Sheets & Dialogs
    @State private var showConnections: Bool = false
    @State private var showScanSheet: Bool = false
    @State private var showShareSheet: Bool = false
    @State private var exportURL: URL? = nil
    @State private var showFileImporter: Bool = false
    @State private var editingProductForDims: Product? = nil
    @State private var detailsProduct: Product? = nil
    @State private var statusBanner: String = "Sample room loaded · 3 sample chairs"
    @State private var showSearchDetails: Bool = false

    init() {
        let saved = RoomPersistence.loadSession()
        let initialRoom = saved?.room ?? DemoKt.demoRoom()
        _activeRoom = State(initialValue: initialRoom)
        _queryText = State(initialValue: saved?.query ?? RoomPersistence.loadLastQuery())
        let initialSampleMode = saved?.sampleMode ?? RoomPersistence.loadSampleMode()
        _sampleMode = State(initialValue: initialSampleMode)

        let initialProducts: [Product]
        if let saved = saved {
            initialProducts = saved.products
        } else {
            initialProducts = DemoKt.demoProducts()
        }
        _products = State(initialValue: initialProducts)
        _selectedProduct = State(initialValue: initialProducts.first(where: { $0.id == saved?.selectedProductId }) ?? initialProducts.first)
        _chairPose = State(initialValue: saved?.chairPose ?? GeometryKt.initialPlacement(room: initialRoom, d: initialProducts.first?.previewSize()))
        _retailerStatuses = State(initialValue: saved?.retailerStatuses ?? [
            "Amazon UAE": "Sample fixture",
            "Noon UAE": "Sample fixture",
            "Temu": "Sample fixture"
        ])
    }

    private var productProvenanceBadge: (text: String, color: Color) {
        if sampleMode {
            return ("SAMPLE DATA", forestGreen)
        }
        if products.isEmpty {
            return ("NO LIVE RESULTS", openingsAmber)
        }
        if products.allSatisfy({ $0.provenance == ProductProvenance.fixture }) {
            return ("SAMPLE DATA", Color.secondary)
        }
        if products.contains(where: { $0.provenance == ProductProvenance.savedLive }) {
            return ("SAVED LIVE RESULTS", forestGreen)
        }
        return ("LIVE RESULTS", forestGreen)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. Header
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("RoomWise")
                                    .font(.title3.bold())
                                    .foregroundColor(forestGreen)
                                Text("—")
                                    .foregroundColor(.secondary)
                                Text(activeRoom.name)
                                    .font(.subheadline)
                                    .foregroundColor(charcoalText)
                                    .lineLimit(1)
                            }
                            HStack(spacing: 6) {
                                if activeRoom.savedDemo {
                                    Text("SAMPLE ROOM")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(sageSurface)
                                        .foregroundColor(.secondary)
                                        .clipShape(Capsule())
                                } else {
                                    let quality = activeRoom.scanQuality()
                                    let label = (quality == ScanQuality.complete) ? "COMPLETE SCAN" : "PARTIAL SCAN"
                                    let col = (quality == ScanQuality.complete) ? forestGreen : openingsAmber
                                    Text(label)
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(sageSurface)
                                        .foregroundColor(col)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        Spacer()
                        Menu {
                            Button(action: { showScanSheet = true }) {
                                Label("Scan room (LiDAR)", systemImage: "viewfinder")
                            }
                            Button(action: {
                                activeRoom = DemoKt.demoRoom()
                                chairPose = GeometryKt.initialPlacement(room: activeRoom, d: selectedProduct?.previewSize())
                                persistCurrentSession()
                                statusBanner = "Sample room loaded"
                            }) {
                                Label("Load sample room", systemImage: "cube.transparent")
                            }
                            Button(action: { showFileImporter = true }) {
                                Label("Import room file", systemImage: "square.and.arrow.down")
                            }
                            Button(action: {
                                if let url = RoomPersistence.createExportFile(for: activeRoom) {
                                    exportURL = url
                                    showShareSheet = true
                                }
                            }) {
                                Label("Export room file", systemImage: "square.and.arrow.up")
                            }
                            Divider()
                            Button(action: { showConnections = true }) {
                                Label("Connections", systemImage: "key")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.title3)
                                .foregroundColor(forestGreen)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 4)

                    // 2. Room Floor Plan & Placement Canvas
                    FloorPlanCanvas(
                        room: activeRoom,
                        selectedProduct: selectedProduct,
                        pose: $chairPose,
                        onPoseChange: {
                            chairPose = $0
                            persistCurrentSession()
                        }
                    )
                    .padding(.horizontal)

                    // 3. Shopping Sidebar / Discovery
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Find furniture.")
                                .font(.headline)
                                .foregroundColor(charcoalText)
                            Spacer()
                            Text(productProvenanceBadge.text)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(sageSurface)
                                .foregroundColor(productProvenanceBadge.color)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(productProvenanceBadge.color.opacity(0.3), lineWidth: 1))
                        }
                        Text("Describe the chair you’re looking for.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        // Search Input
                        HStack(spacing: 8) {
                            TextField("e.g. Black office chair with armrests", text: $queryText)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()

                            if isSearching {
                                Button("Cancel") {
                                    cancelSearch()
                                }
                                .buttonStyle(.bordered)
                                .tint(openingsAmber)
                                .controlSize(.regular)
                            } else {
                                Button("Search") {
                                    performSearch()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(forestGreen)
                                .controlSize(.regular)
                                .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }

                        // Sample Mode Toggle
                        HStack {
                            Toggle("Sample mode", isOn: Binding(
                                get: { sampleMode },
                                set: { newValue in
                                    sampleMode = newValue
                                    RoomPersistence.saveSampleMode(newValue)
                                    persistCurrentSession()
                                }
                            ))
                            .toggleStyle(SwitchToggleStyle(tint: forestGreen))
                            .font(.subheadline)
                            Spacer()
                            if sampleMode {
                                Text("Offline demo")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }

                        // Retailer Status Row (3 equal cells)
                        HStack(spacing: 8) {
                            ForEach(["Amazon UAE", "Noon UAE", "Temu"], id: \.self) { store in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store)
                                        .font(.caption2.bold())
                                        .foregroundColor(charcoalText)
                                        .lineLimit(1)
                                    Text(retailerStatuses[store] ?? "Pending")
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .background(sageSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }

                        // Status Banner
                        if !statusBanner.isEmpty {
                            Text(statusBanner)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        // Product Cards Shortlist
                        VStack(spacing: 12) {
                            ForEach(products, id: \.id) { product in
                                ProductCardView(
                                    product: product,
                                    isSelected: selectedProduct?.id == product.id,
                                    isLowestPrice: isLowestPrice(product: product),
                                    onPreview: {
                                        selectedProduct = product
                                        persistCurrentSession()
                                    },
                                    onEditDimensions: {
                                        editingProductForDims = product
                                    },
                                    onDetails: {
                                        detailsProduct = product
                                    }
                                )
                            }
                        }

                        // Collapsible Search Details
                        DisclosureGroup("Search details (\(searchLogs.count))", isExpanded: $showSearchDetails) {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(searchLogs, id: \.self) { log in
                                    Text("• \(log)")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                        }
                        .font(.caption)
                        .foregroundColor(forestGreen)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showScanSheet) {
                ScanSheetView(
                    controller: capture,
                    onAccept: { newRoom in
                        activeRoom = newRoom
                        chairPose = GeometryKt.initialPlacement(room: newRoom, d: selectedProduct?.previewSize())
                        persistCurrentSession()
                        let quality = newRoom.scanQuality()
                        statusBanner = (quality == ScanQuality.complete) ? "Complete room scan accepted" : "Partial room scan accepted (boundary unverified)"
                        showScanSheet = false
                    },
                    onDismiss: {
                        showScanSheet = false
                    }
                )
            }
            .sheet(isPresented: $showConnections) {
                ConnectionsSheetView(credentials: credentials)
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = exportURL {
                    ShareSheet(url: url)
                }
            }
            .sheet(item: $editingProductForDims) { prod in
                EditDimensionsSheetView(product: prod) { updated in
                    if let idx = products.firstIndex(where: { $0.id == updated.id }) {
                        products[idx] = updated
                        if selectedProduct?.id == updated.id {
                            selectedProduct = updated
                        }
                        persistCurrentSession()
                    }
                }
            }
            .sheet(item: $detailsProduct) { prod in
                ProductDetailsSheetView(product: prod)
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    if let text = try? String(contentsOf: url),
                       let room = RoomPersistence.safeDecodeRoom(json: text) {
                        activeRoom = room
                        chairPose = GeometryKt.initialPlacement(room: room, d: selectedProduct?.previewSize())
                        persistCurrentSession()
                        statusBanner = "Imported room: \(room.name)"
                    } else {
                        statusBanner = "Import failed: file is not a valid RoomWise room. Previous room preserved."
                    }
                case .failure(let err):
                    statusBanner = "Import error: \(err.localizedDescription)"
                }
            }
        }
    }

    private func persistCurrentSession() {
        RoomPersistence.saveSession(
            room: activeRoom,
            query: queryText,
            products: products,
            selectedProductId: selectedProduct?.id,
            chairPose: chairPose,
            retailerStatuses: retailerStatuses,
            sampleMode: sampleMode
        )
    }

    // MARK: - Search Orchestration

    private func performSearch() {
        searchTask?.cancel()
        searchTask = nil

        let requestId = UUID()
        activeRequestId = requestId
        RoomPersistence.saveLastQuery(queryText)
        isSearching = true
        searchLogs.removeAll()
        searchLogs.append("Started search: \"\(queryText)\"")

        if sampleMode {
            // Offline demo mode
            let prefs = ProductExtractionKt.parseFixtureRequest(text: queryText)
            searchLogs.append("Parsed fixture request: budget \(prefs.budget != nil ? "AED \(prefs.budget!)" : "none"), colour \(prefs.colour ?? "any")")
            let demo = DemoKt.demoProducts()
            products = demo
            selectedProduct = demo.first
            for store in ["Amazon UAE", "Noon UAE", "Temu"] {
                retailerStatuses[store] = "Sample fixture"
            }
            statusBanner = "Sample products loaded (offline demo)"
            isSearching = false
            persistCurrentSession()
            return
        }

        // Live mode
        if let err = credentials.validationError {
            statusBanner = err
            searchLogs.append("Missing credentials: \(err)")
            if products.allSatisfy({ $0.provenance == ProductProvenance.fixture }) {
                products = []
                selectedProduct = nil
                for store in ["Amazon UAE", "Noon UAE", "Temu"] {
                    retailerStatuses[store] = "Key required"
                }
            }
            showConnections = true
            isSearching = false
            return
        }

        // Clear products for fresh live query so old products are not mistaken for new query results
        products = []
        selectedProduct = nil
        for store in ["Amazon UAE", "Noon UAE", "Temu"] {
            retailerStatuses[store] = "Searching…"
        }
        statusBanner = "Searching retailers for \"\(queryText)\"…"

        searchTask = Task {
            do {
                let agent = ShoppingAgent()
                _ = try await agent.run(
                    requestId: requestId,
                    prompt: queryText,
                    room: activeRoom,
                    credentials: credentials,
                    onStatus: { id, msg in
                        DispatchQueue.main.async {
                            guard id == self.activeRequestId else { return }
                            self.searchLogs.append(msg)
                            self.statusBanner = msg
                        }
                    },
                    onStoreUpdate: { id, store, prods, status in
                        DispatchQueue.main.async {
                            guard id == self.activeRequestId else { return }
                            self.retailerStatuses[store] = status
                            if !prods.isEmpty {
                                var current = self.products.filter { $0.retailer != store }
                                current.append(contentsOf: prods)
                                self.products = current
                                if self.selectedProduct == nil || self.selectedProduct?.retailer == store {
                                    self.selectedProduct = prods.first
                                }
                            }
                        }
                    },
                    onPreview: { id, prodId, pose in
                        DispatchQueue.main.async {
                            guard id == self.activeRequestId else { return }
                            if let found = self.products.first(where: { $0.id == prodId }) {
                                self.selectedProduct = found
                                self.chairPose = pose
                            }
                        }
                    },
                    onDiagnostic: { id, diag in
                        DispatchQueue.main.async {
                            guard id == self.activeRequestId else { return }
                            self.searchLogs.append(diag)
                        }
                    }
                )
                DispatchQueue.main.async {
                    guard requestId == self.activeRequestId else { return }
                    self.statusBanner = self.products.isEmpty ? "0 verified products found for \"\(self.queryText)\"" : "\(self.products.count) products retrieved"
                    self.isSearching = false
                    self.persistCurrentSession()
                }
            } catch is CancellationError {
                DispatchQueue.main.async {
                    guard requestId == self.activeRequestId else { return }
                    self.statusBanner = "Search cancelled; previous state preserved."
                    self.searchLogs.append("Search was cancelled.")
                    self.isSearching = false
                }
            } catch {
                DispatchQueue.main.async {
                    guard requestId == self.activeRequestId else { return }
                    self.statusBanner = "Search error: \(error.localizedDescription)"
                    self.searchLogs.append("Error: \(error.localizedDescription)")
                    self.isSearching = false
                }
            }
        }
    }
    private func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        activeRequestId = UUID() // Immediately invalidate any in-flight callbacks
        isSearching = false
        statusBanner = "Search cancelled"
    }

    private func isLowestPrice(product: Product) -> Bool {
        guard let price = product.price?.doubleValue, price > 0 else { return false }
        guard product.previewSize() != nil else { return false }
        let validPrices = products.compactMap { p -> Double? in
            guard p.previewSize() != nil else { return nil }
            return p.price?.doubleValue
        }
        guard let minPrice = validPrices.min() else { return false }
        return abs(price - minPrice) < 0.01
    }
}

// MARK: - Product Card View

struct ProductCardView: View {
    let product: Product
    let isSelected: Bool
    let isLowestPrice: Bool
    let onPreview: () -> Void
    let onEditDimensions: () -> Void
    let onDetails: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(product.retailer)
                    .font(.caption.bold())
                    .foregroundColor(forestGreen)
                Spacer()
                if isLowestPrice {
                    Text("Lowest price in these results")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(sageSurface)
                        .foregroundColor(forestGreen)
                        .clipShape(Capsule())
                }
                if product.provenance == ProductProvenance.fixture {
                    Text("Sample fixture")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                } else if product.provenance == ProductProvenance.savedLive {
                    Text("Saved live result")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(forestGreen)
                } else {
                    Text("Live result")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(forestGreen)
                }
            }

            Text(product.title)
                .font(.subheadline.bold())
                .foregroundColor(charcoalText)
                .lineLimit(2)

            HStack {
                if let price = product.price?.doubleValue, let curr = product.currency {
                    Text("\(curr) \(String(format: "%.2f", price))")
                        .font(.headline)
                        .foregroundColor(charcoalText)
                } else {
                    Text("Price unavailable")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if let dims = product.previewSize() {
                    Text("\(Int(round(dims.width * 100))) × \(Int(round(dims.depth * 100))) × \(Int(round(dims.height * 100))) cm")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                } else {
                    Text("Dimensions unavailable")
                        .font(.caption)
                        .foregroundColor(openingsAmber)
                }
            }

            // Plain-language feature badges
            if !product.features.isEmpty {
                HStack(spacing: 6) {
                    ForEach(product.features, id: \.name) { f in
                        let statusText = f.status == EvidenceStatus.supported ? "Listed" :
                                         f.status == EvidenceStatus.unsupported ? "Not listed" : "Not verified"
                        Text("\(f.name): \(statusText)")
                            .font(.system(size: 10))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(sageSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }

            // Actions
            HStack(spacing: 8) {
                if product.previewSize() != nil {
                    Button("Preview in room") {
                        onPreview()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isSelected ? forestGreen : Color.secondary.opacity(0.15))
                    .foregroundColor(isSelected ? .white : forestGreen)
                    .controlSize(.small)
                } else {
                    Button("Add dimensions") {
                        onEditDimensions()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(forestGreen)
                    .controlSize(.small)
                }

                Button("Edit") {
                    onEditDimensions()
                }
                .buttonStyle(.bordered)
                .tint(forestGreen)
                .controlSize(.small)

                Button("Details") {
                    onDetails()
                }
                .buttonStyle(.bordered)
                .tint(forestGreen)
                .controlSize(.small)

                Spacer()

                if let url = URL(string: product.url) {
                    if product.provenance == ProductProvenance.fixture {
                        Link("Retailer home · sample ↗", destination: url)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        let isAccepted: Bool = {
                            for r in [Retailer.amazon, Retailer.noon, Retailer.temu] {
                                if r.label == product.retailer && r.accepts(url: product.url) {
                                    return true
                                }
                            }
                            return false
                        }()
                        if isAccepted {
                            Link("Open product ↗", destination: url)
                                .font(.caption)
                                .foregroundColor(forestGreen)
                        } else {
                            Text("Listing URL unverified")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? forestGreen : sageBorder, lineWidth: isSelected ? 2 : 1)
        )
    }
}

// MARK: - Scan Sheet View

struct ScanSheetView: View {
    @ObservedObject var controller: RoomCaptureController
    let onAccept: (Room) -> Void
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                switch controller.phase {
                case .idle:
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "viewfinder")
                            .font(.system(size: 64))
                            .foregroundColor(forestGreen)
                        Text("Scan your room")
                            .font(.title3.bold())
                            .foregroundColor(forestGreen)
                        Text("Capture the room using your iPhone’s LiDAR scanner, then review and preview chairs directly on your phone.")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 32)

                        Button("Start scan") {
                            controller.startScan()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(forestGreen)
                        .controlSize(.large)
                        Spacer()
                    }

                case .scanning:
                    VStack(spacing: 12) {
                        CaptureViewRepresentable(controller: controller)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal)

                        Text("Move slowly to scan all walls, openings, and furniture.")
                            .font(.footnote)
                            .foregroundColor(.secondary)

                        HStack(spacing: 16) {
                            Button("Cancel") {
                                controller.cancelScan()
                            }
                            .buttonStyle(.bordered)
                            .tint(openingsAmber)
                            .controlSize(.large)

                            Button("Finish scan") {
                                controller.finishScan()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(forestGreen)
                            .controlSize(.large)
                        }
                    }

                case .processing:
                    VStack(spacing: 16) {
                        Spacer()
                        ProgressView("Processing room geometry…")
                            .font(.headline)
                            .tint(forestGreen)
                        Text("Aligning walls and detected furniture…")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        if controller.isProcessingLongerThanExpected {
                            VStack(spacing: 8) {
                                Text("Processing is taking longer than 15 seconds.")
                                    .font(.caption)
                                    .foregroundColor(openingsAmber)
                                Button("Cancel and keep previous room") {
                                    controller.cancelScan()
                                    onDismiss()
                                }
                                .buttonStyle(.bordered)
                                .tint(openingsAmber)
                                .controlSize(.small)
                            }
                            .padding(.top, 16)
                        }
                        Spacer()
                    }

                case .reviewing(let room):
                    let raw = (try? RoomExporter.data(room)) ?? Data()
                    let jsonStr = String(decoding: raw, as: UTF8.self)
                    let decodedRoom = RoomPersistence.safeDecodeRoom(json: jsonStr)
                    let quality = decodedRoom?.scanQuality() ?? ScanQuality.unusable

                    VStack(spacing: 14) {
                        Text("Review scan")
                            .font(.headline)
                            .foregroundColor(forestGreen)
                        Text("\(room.walls.count) walls · \(room.doors.count + room.windows.count + room.openings.count) openings · \(room.objects.count) objects")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        RoomReview(room: room)
                            .frame(height: 280)
                            .padding(.horizontal)

                        if quality == ScanQuality.complete {
                            Text("Complete scan · Boundary closed and placement-ready")
                                .font(.caption.bold())
                                .foregroundColor(forestGreen)
                        } else if quality == ScanQuality.partial {
                            Text("⚠️ Partial scan: Only \(room.walls.count) walls captured. Room boundary cannot be verified; furniture placement cannot confirm wall clearance.")
                                .font(.caption)
                                .foregroundColor(openingsAmber)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        } else {
                            Text("❌ Incomplete scan: No walls detected. Room cannot be used for placement.")
                                .font(.caption)
                                .foregroundColor(openingsAmber)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }

                        VStack(spacing: 10) {
                            if quality == ScanQuality.complete {
                                Button("Accept scan") {
                                    if let decoded = decodedRoom {
                                        onAccept(decoded)
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(forestGreen)
                                .controlSize(.large)
                            } else if quality == ScanQuality.partial {
                                Button("Use partial scan (boundary fit unverified)") {
                                    if let decoded = decodedRoom {
                                        onAccept(decoded)
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(openingsAmber)
                                .controlSize(.large)
                            }

                            HStack(spacing: 16) {
                                Button("Scan again") {
                                    controller.startScan()
                                }
                                .foregroundColor(forestGreen)

                                Button("Discard") {
                                    controller.discardReview()
                                    onDismiss()
                                }
                                .foregroundColor(openingsAmber)
                            }
                        }
                        .padding(.horizontal)
                    }

                case .failed(let msg):
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 50))
                            .foregroundColor(openingsAmber)
                        Text("Scan failed")
                            .font(.headline)
                        Text(msg)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        Button("Try again") {
                            controller.startScan()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(forestGreen)
                        Spacer()
                    }
                }
            }
            .navigationTitle("LiDAR Scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        if case .scanning = controller.phase {
                            controller.cancelScan()
                        } else if case .processing = controller.phase {
                            controller.cancelScan()
                        }
                        onDismiss()
                    }
                }
            }
            .onDisappear {
                if case .scanning = controller.phase {
                    controller.cancelScan()
                } else if case .processing = controller.phase {
                    controller.cancelScan()
                }
            }
        }
    }
}

// MARK: - Connections Sheet View

struct ConnectionsSheetView: View {
    @ObservedObject var credentials: SessionCredentials
    @Environment(\.dismiss) private var dismiss
    @State private var saveMessage: String = ""

    private var usesRepositoryDebugCredentials: Bool {
        guard case .debugConfig = credentials.openAISource else { return false }
        guard case .debugConfig = credentials.tavilySource else { return false }
        return true
    }

    private var connectionFooter: String {
        if usesRepositoryDebugCredentials {
            return "Repository demo credentials are already loaded for this Debug build. Saved device keys are ignored so a clone can run without setup. Credentials are not included in exported rooms or app logs."
        }
        #if DEBUG
        return "Credentials entered here are saved in this device’s Keychain. Credentials are not included in exported rooms or app logs."
        #else
        return "Credentials entered here are saved in this device’s Keychain. Credentials are not included in exported rooms or app logs."
        #endif
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(
                    header: Text("Runtime Connections"),
                    footer: Text(connectionFooter)
                ) {
                    HStack {
                        Text("LLM Provider")
                        Spacer()
                        Text("OpenAI")
                            .foregroundColor(.secondary)
                    }

                    if usesRepositoryDebugCredentials {
                        HStack {
                            Text("Model")
                            Spacer()
                            Text(credentials.model)
                                .foregroundColor(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Label("Demo connections ready", systemImage: "checkmark.shield.fill")
                                .font(.headline)
                                .foregroundColor(forestGreen)
                            Text("OpenAI and Tavily are configured. No key entry is required on this device.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        TextField("Model ID (e.g. gpt-4o)", text: $credentials.model)
                        SecureField("OpenAI API Key", text: $credentials.apiKey)
                        SecureField("Tavily Search Key", text: $credentials.tavilyKey)
                    }
                }

                Section(header: Text("Credential Status")) {
                    HStack {
                        Text("OpenAI")
                        Spacer()
                        Text(credentials.openAIStatus)
                            .foregroundColor(credentials.hasOpenAIKey ? forestGreen : openingsAmber)
                            .font(.caption)
                    }
                    HStack {
                        Text("Tavily")
                        Spacer()
                        Text(credentials.tavilyStatus)
                            .foregroundColor(credentials.hasTavilyKey ? forestGreen : openingsAmber)
                            .font(.caption)
                    }
                    if !saveMessage.isEmpty {
                        Text(saveMessage)
                            .font(.caption)
                            .foregroundColor(forestGreen)
                    }
                }

                if !usesRepositoryDebugCredentials {
                    Section {
                        Button("Save securely to Keychain") {
                            do {
                                try credentials.saveToKeychain()
                                saveMessage = "Credentials saved securely to Keychain."
                            } catch {
                                saveMessage = "Keychain error: \(error.localizedDescription)"
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(forestGreen)
                        .disabled(!credentials.hasKeys)

                        if credentials.hasOpenAISaved || credentials.hasTavilySaved {
                            Button("Clear saved keys", role: .destructive) {
                                do {
                                    try credentials.clearSavedOverrides()
                                    saveMessage = credentials.statusMessage
                                } catch {
                                    saveMessage = "Error clearing keys: \(error.localizedDescription)"
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Connections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Edit Dimensions Sheet View

struct EditDimensionsSheetView: View {
    let product: Product
    let onSave: (Product) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var widthCm: String = ""
    @State private var depthCm: String = ""
    @State private var heightCm: String = ""

    init(product: Product, onSave: @escaping (Product) -> Void) {
        self.product = product
        self.onSave = onSave
        if let dims = product.previewSize() {
            _widthCm = State(initialValue: "\(Int(round(dims.width * 100)))")
            _depthCm = State(initialValue: "\(Int(round(dims.depth * 100)))")
            _heightCm = State(initialValue: "\(Int(round(dims.height * 100)))")
        } else {
            _widthCm = State(initialValue: "60")
            _depthCm = State(initialValue: "60")
            _heightCm = State(initialValue: "100")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Assembled Dimensions (cm)"), footer: Text("Manual dimensions will be explicitly labelled as user-entered and will enable room preview.")) {
                    HStack {
                        Text("Width:")
                        TextField("cm", text: $widthCm)
                            .keyboardType(.numberPad)
                    }
                    HStack {
                        Text("Depth:")
                        TextField("cm", text: $depthCm)
                            .keyboardType(.numberPad)
                    }
                    HStack {
                        Text("Height:")
                        TextField("cm", text: $heightCm)
                            .keyboardType(.numberPad)
                    }
                }
            }
            .navigationTitle("Add Dimensions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let w = Double(widthCm), let d = Double(depthCm), let h = Double(heightCm),
                           w > 0, d > 0, h > 0 {
                            let dims = Dimensions(width: w / 100.0, depth: d / 100.0, height: h / 100.0)
                            let evidence = SizeEvidence(
                                size: dims,
                                source: "User-entered dimensions: \(Int(w)) × \(Int(d)) × \(Int(h)) cm",
                                origin: "user",
                                kind: "assembled",
                                unit: "m"
                            )
                            let updated = product.doCopy(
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
                                dimensions: evidence,
                                features: product.features,
                                delivery: product.delivery,
                                availability: product.availability,
                                issues: product.issues,
                                source: product.source,
                                savedDemo: product.savedDemo,
                                provenance: product.provenance
                            )
                            onSave(updated)
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Product Details Sheet View

struct ProductDetailsSheetView: View {
    let product: Product
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("Overview")) {
                    LabeledContent("Retailer", value: product.retailer)
                    LabeledContent("Title", value: product.title)
                    if let price = product.price?.doubleValue, let curr = product.currency {
                        LabeledContent("Price", value: "\(curr) \(String(format: "%.2f", price))")
                    } else {
                        LabeledContent("Price", value: "Price unavailable")
                    }
                    if let variant = product.variant {
                        LabeledContent("Variant / Model", value: variant)
                    }
                    if let seller = product.seller {
                        LabeledContent("Seller", value: seller)
                    }
                    LabeledContent("Retrieved", value: product.retrievedAt)
                }

                Section(header: Text("Dimensions & Evidence")) {
                    if let dims = product.dimensions {
                        LabeledContent("Origin", value: dims.origin)
                        LabeledContent("Kind", value: dims.kind)
                        LabeledContent("Source", value: dims.source)
                    } else {
                        Text("No assembled dimensions extracted from listing.")
                            .foregroundColor(.secondary)
                    }
                }

                if !product.features.isEmpty {
                    Section(header: Text("Feature Evidence")) {
                        ForEach(product.features, id: \.name) { f in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(f.name.capitalized)
                                        .font(.subheadline.bold())
                                    Spacer()
                                    Text(f.status == EvidenceStatus.supported ? "Listed" :
                                         f.status == EvidenceStatus.unsupported ? "Not listed" : "Not verified")
                                        .font(.caption)
                                        .foregroundColor(f.status == EvidenceStatus.supported ? forestGreen : openingsAmber)
                                }
                                if !f.source.isEmpty {
                                    Text(f.source)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }

                if !product.issues.isEmpty {
                    Section(header: Text("Notes & Uncertainty")) {
                        ForEach(product.issues, id: \.self) { issue in
                            Text("• \(issue)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Product Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Room Review Canvas

struct RoomReview: View {
    let room: CapturedRoom
    var body: some View {
        Canvas { context, size in
            let walls = room.walls
            let points = walls.flatMap { w -> [SIMD3<Float>] in
                let a = w.transform * SIMD4<Float>(-w.dimensions.x / 2, 0, 0, 1)
                let b = w.transform * SIMD4<Float>(w.dimensions.x / 2, 0, 0, 1)
                return [SIMD3(a.x, a.y, a.z), SIMD3(b.x, b.y, b.z)]
            }
            let minX = points.map(\.x).min() ?? -2, maxX = points.map(\.x).max() ?? 2
            let minZ = points.map(\.z).min() ?? -2, maxZ = points.map(\.z).max() ?? 2
            let scale = min((size.width - 24) / CGFloat(max(maxX - minX, 1)), (size.height - 24) / CGFloat(max(maxZ - minZ, 1)))
            func point(_ x: Float, _ z: Float) -> CGPoint {
                CGPoint(x: 12 + CGFloat(x - minX) * scale, y: 12 + CGFloat(z - minZ) * scale)
            }
            for i in stride(from: 0, to: points.count, by: 2) {
                var path = Path()
                path.move(to: point(points[i].x, points[i].z))
                path.addLine(to: point(points[i+1].x, points[i+1].z))
                context.stroke(path, with: .color(forestGreen), lineWidth: 3)
            }
            for o in room.objects {
                var path = Path()
                for (i, pair) in [(-1, -1), (1, -1), (1, 1), (-1, 1)].enumerated() {
                    let p = o.transform * SIMD4<Float>(Float(pair.0) * o.dimensions.x / 2, 0, Float(pair.1) * o.dimensions.z / 2, 1)
                    if i == 0 { path.move(to: point(p.x, p.z)) } else { path.addLine(to: point(p.x, p.z)) }
                }
                path.closeSubpath()
                context.fill(path, with: .color(forestGreen.opacity(0.22)))
            }
        }
        .background(sageSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
