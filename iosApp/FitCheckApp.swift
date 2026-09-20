import SwiftUI
import RoomPlan
import AVFoundation
import simd
import FitCheckShared

private let forestGreen = Color(red: 0.11, green: 0.23, blue: 0.17)
private let sageBg = Color(red: 0.94, green: 0.96, blue: 0.94)
private let warmOffWhite = Color(red: 0.98, green: 0.98, blue: 0.96)

@main struct FitCheckApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var capture = CaptureController()
    @State private var scanning = false
    @State private var sharing = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Header Brand
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(forestGreen)
                            .frame(width: 34, height: 34)
                        Text("rw")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RoomWise")
                            .font(.title2.bold())
                            .foregroundColor(forestGreen)
                        Text("Find it. Compare it. See it in your space.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal)

                if scanning {
                    CaptureView(controller: capture)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.secondary.opacity(0.2), lineWidth: 1))
                        .padding(.horizontal)

                    Text("Move slowly to scan all walls, openings, and furniture.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button("Finish scan") {
                        capture.view.captureSession.stop()
                        scanning = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(forestGreen)
                    .controlSize(.large)
                } else if capture.isProcessing {
                    Spacer()
                    ProgressView("Processing room geometry…")
                        .font(.headline)
                        .tint(forestGreen)
                    Text("Aligning walls and recognized objects…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                } else if let room = capture.room {
                    VStack(spacing: 14) {
                        Text("Review your scan")
                            .font(.headline)
                            .foregroundColor(forestGreen)
                        Text("\(room.walls.count) walls · \(room.doors.count + room.windows.count + room.openings.count) openings · \(room.objects.count) objects")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        RoomReview(room: room)
                            .frame(height: 280)
                            .padding(.horizontal)

                        Text("Objects are dimension boxes. Boundary checks complete once verified on Mac.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        VStack(spacing: 10) {
                            Button(action: {
                                capture.export()
                                sharing = capture.exportURL != nil
                            }) {
                                Label("Send to Mac", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(forestGreen)
                            .controlSize(.large)

                            Button("Scan again") {
                                capture.room = nil
                            }
                            .foregroundColor(forestGreen)
                        }
                        .padding(.horizontal)
                    }
                } else {
                    Spacer()
                    Image(systemName: "viewfinder")
                        .font(.system(size: 72))
                        .foregroundColor(forestGreen)
                        .padding(.bottom, 8)

                    Text("Scan your room")
                        .font(.title3.bold())
                        .foregroundColor(forestGreen)

                    Text("Use your iPhone’s LiDAR scanner to capture the room you are standing in.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 32)

                    Button("Scan my room") {
                        guard RoomCaptureSession.isSupported else {
                            capture.message = "RoomPlan requires a LiDAR-equipped iPhone (Pro model). Simulator capture is unavailable."
                            return
                        }
                        AVCaptureDevice.requestAccess(for: .video) { allowed in
                            DispatchQueue.main.async {
                                if allowed {
                                    scanning = true
                                    capture.message = "Move slowly and capture all walls and furniture."
                                } else {
                                    capture.message = "Camera access is required. Enable it in Settings → RoomWise → Camera."
                                }
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(forestGreen)
                    .controlSize(.large)
                    .padding(.top, 8)

                    Spacer()
                }

                Text(capture.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $sharing) {
                if let url = capture.exportURL { ShareSheet(url: url) }
            }
        }
    }
}

final class CaptureController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    lazy var view: RoomCaptureView = {
        let captureView = RoomCaptureView(frame: .zero)
        captureView.delegate = self
        return captureView
    }()
    @Published var room: CapturedRoom?
    @Published var isProcessing = false
    @Published var message = "LiDAR capture stays on your phone. Share the JSON file to your Mac."
    @Published var exportURL: URL?

    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) { /* Capture sessions are transient. */ }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if error != nil {
            DispatchQueue.main.async {
                self.isProcessing = false
                self.message = "Scan processing failed. Please scan again."
            }
            return false
        }
        DispatchQueue.main.async { self.isProcessing = true }
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            self.isProcessing = false
            if error == nil {
                self.room = processedResult
                self.message = "Scan ready. Review geometry and tap 'Send to Mac'."
            } else {
                self.message = "Scan failed. Please try again."
            }
        }
    }

    func export() {
        guard let room else { return }
        do {
            let raw = try RoomExporter.data(room)
            let validated = RoomBridge().validate(text: String(decoding: raw, as: UTF8.self))
            guard !validated.isEmpty, let data = validated.data(using: .utf8) else {
                message = "Room geometry failed shared validation. Scan again before exporting."
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("RoomWise-room.json")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            message = "Could not export this scan. Please try again."
        }
    }
}

struct CaptureView: UIViewRepresentable {
    let controller: CaptureController
    func makeUIView(context: Context) -> RoomCaptureView {
        controller.view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        return controller.view
    }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

enum RoomExporter {
    static func element(_ id: UUID, _ kind: String, _ d: SIMD3<Float>, _ t: simd_float4x4) -> [String: Any] {
        // Keep RoomPlan's gravity-aligned world origin and full column-major transform.
        // Plan uses world X/Z; positive yaw turns the local width axis from +X toward +Z.
        ["id": id.uuidString, "kind": kind,
         "dimensions": ["width": Double(d.x), "height": Double(d.y), "depth": Double(d.z)],
         "pose": ["x": Double(t.columns.3.x), "z": Double(t.columns.3.z), "yaw": Double(atan2(t.columns.0.z, t.columns.0.x))],
         "transform": (0..<4).flatMap { col in (0..<4).map { row in Double(t[col][row]) } }]
    }
    static func data(_ r: CapturedRoom) throws -> Data {
        let surfaces = r.doors + r.windows + r.openings
        let json: [String: Any] = [
            "schemaVersion": 1, "units": "m", "coordinates": "right-handed:Y-up:floor-XZ:yaw-X-toward-Z",
            "name": "iPhone room scan", "capturedAt": ISO8601DateFormatter().string(from: Date()),
            "walls": r.walls.map { element($0.identifier, "wall", $0.dimensions, $0.transform) },
            "openings": surfaces.map { element($0.identifier, String(describing: $0.category), $0.dimensions, $0.transform) },
            "objects": r.objects.map { element($0.identifier, String(describing: $0.category), $0.dimensions, $0.transform) },
            "boundary": [], "boundaryComplete": false, "savedDemo": false
        ]
        return try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    }
}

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
            let scale = min((size.width - 30) / CGFloat(max(maxX - minX, 1)), (size.height - 30) / CGFloat(max(maxZ - minZ, 1)))
            func point(_ x: Float, _ z: Float) -> CGPoint {
                CGPoint(x: 15 + CGFloat(x - minX) * scale, y: 15 + CGFloat(z - minZ) * scale)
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
                context.fill(path, with: .color(forestGreen.opacity(0.25)))
            }
        }
        .background(sageBg)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
