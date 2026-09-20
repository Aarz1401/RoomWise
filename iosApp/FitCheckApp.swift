import SwiftUI
import RoomPlan
import AVFoundation
import simd
import FitCheckShared

@main struct FitCheckApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var capture = CaptureController()
    @State private var scanning = false
    @State private var sharing = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Your room. The right fit.").font(.title2.bold())
                Text("Scan → Review → Export").foregroundStyle(.secondary)
                if scanning {
                    CaptureView(controller: capture).frame(maxHeight: .infinity)
                    Button("Finish scan") { capture.view.captureSession.stop(); scanning = false }
                        .buttonStyle(.borderedProminent)
                } else if let room = capture.room {
                    Text("Review your scan").font(.headline)
                    Text("\(room.walls.count) walls · \(room.doors.count + room.windows.count + room.openings.count) openings · \(room.objects.count) objects")
                    RoomReview(room: room).frame(height: 300)
                    Text("Boundary checks remain incomplete until a closed wall loop is verified on desktop. Objects are dimension boxes, not exact replicas.").font(.caption)
                    Button("Export room JSON") { capture.export(); sharing = capture.exportURL != nil }.buttonStyle(.borderedProminent)
                    Button("Scan again") { capture.room = nil }
                } else {
                    Image(systemName: "viewfinder").font(.system(size: 80)).padding()
                    Text("Capture the actual room using your iPhone’s LiDAR scanner.").multilineTextAlignment(.center)
                    Button("Start room scan") {
                        guard RoomCaptureSession.isSupported else { capture.message = "RoomPlan requires a LiDAR-equipped iPhone or iPad. Simulator capture is unavailable."; return }
                        AVCaptureDevice.requestAccess(for: .video) { allowed in
                            DispatchQueue.main.async {
                                if allowed { scanning = true; capture.message = "Move slowly and capture all walls and furniture." }
                                else { capture.message = "Camera access is required. Enable it in Settings → FitCheck → Camera." }
                            }
                        }
                    }.buttonStyle(.borderedProminent)
                }
                Text(capture.message).font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }.padding().navigationTitle("FitCheck")
                .sheet(isPresented: $sharing) { if let url = capture.exportURL { ShareSheet(url: url) } }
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
    @Published var message = "LiDAR capture stays on your phone. Share the JSON file to your desktop."
    @Published var exportURL: URL?
    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) { /* Capture sessions are transient and are not archived. */ }
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if error != nil { DispatchQueue.main.async { self.message = "Scan processing failed. Please scan again." }; return false }
        return true
    }
    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            if error == nil { self.room = processedResult; self.message = "Scan ready. Review the geometry before exporting." }
            else { self.message = "Scan failed. Please try again." }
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
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("FitCheck-room.json")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch { message = "Could not export this scan. Please try again." }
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
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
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
            let scale = min((size.width - 30) / CGFloat(max(maxX-minX, 1)), (size.height - 30) / CGFloat(max(maxZ-minZ, 1)))
            func point(_ x: Float, _ z: Float) -> CGPoint { CGPoint(x: 15 + CGFloat(x-minX)*scale, y: 15 + CGFloat(z-minZ)*scale) }
            for i in stride(from: 0, to: points.count, by: 2) {
                var path = Path(); path.move(to: point(points[i].x, points[i].z)); path.addLine(to: point(points[i+1].x, points[i+1].z))
                context.stroke(path, with: .color(.primary), lineWidth: 3)
            }
            for o in room.objects {
                var path = Path()
                for (i, pair) in [(-1, -1), (1, -1), (1, 1), (-1, 1)].enumerated() {
                    let p = o.transform * SIMD4<Float>(Float(pair.0)*o.dimensions.x/2, 0, Float(pair.1)*o.dimensions.z/2, 1)
                    if i == 0 { path.move(to: point(p.x, p.z)) } else { path.addLine(to: point(p.x, p.z)) }
                }
                path.closeSubpath(); context.fill(path, with: .color(.teal.opacity(0.3)))
            }
        }.background(Color.gray.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
