import Foundation
import SwiftUI
import RoomPlan
import AVFoundation
import simd
import FitCheckShared

enum CapturePhase: Equatable {
    case idle
    case scanning
    case processing(startedAt: Date)
    case reviewing(room: CapturedRoom)
    case failed(message: String)

    static func == (lhs: CapturePhase, rhs: CapturePhase) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.scanning, .scanning): return true
        case (.processing, .processing): return true
        case (.reviewing(let a), .reviewing(let b)): return a.identifier == b.identifier
        case (.failed(let a), .failed(let b)): return a == b
        default: return false
        }
    }
}

final class RoomCaptureController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    @Published var phase: CapturePhase = .idle
    @Published var message: String = "LiDAR capture stays on your phone. Share the room file to your Mac."
    @Published var exportURL: URL?
    @Published var isProcessingLongerThanExpected: Bool = false

    private var currentScanId: UUID = UUID()
    private var processingTimer: Timer?

    lazy var captureView: RoomCaptureView = {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = self
        return view
    }()

    override init() {
        super.init()
    }

    required init?(coder: NSCoder) {
        super.init()
    }

    func encode(with coder: NSCoder) {
        // Capture sessions are transient.
    }

    func startScan() {
        guard RoomCaptureSession.isSupported else {
            phase = .failed(message: "RoomPlan requires a LiDAR-equipped iPhone (Pro model). Simulator is not supported.")
            return
        }
        currentScanId = UUID()
        exportURL = nil
        isProcessingLongerThanExpected = false
        processingTimer?.invalidate()
        processingTimer = nil

        AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self else { return }
                if allowed {
                    NSLog("[RoomPlan Lifecycle] Starting scan session \(self.currentScanId)")
                    self.phase = .scanning
                    self.message = "Move slowly and scan all walls, openings, and furniture."
                    self.captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
                } else {
                    self.phase = .failed(message: "Camera permission is required. Enable in Settings → RoomWise → Camera.")
                }
            }
        }
    }

    func finishScan() {
        guard case .scanning = phase else { return }
        NSLog("[RoomPlan Lifecycle] Finishing scan session \(currentScanId); awaiting post-processing")
        phase = .processing(startedAt: Date())
        message = "Processing room geometry…"
        isProcessingLongerThanExpected = false

        // Start a 15-second recovery timer to inform the user if processing takes long
        processingTimer?.invalidate()
        processingTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, case .processing = self.phase else { return }
                NSLog("[RoomPlan Lifecycle] Processing session \(self.currentScanId) taking longer than 15s; offering recovery")
                self.isProcessingLongerThanExpected = true
            }
        }

        captureView.captureSession.stop()
    }

    func cancelScan() {
        NSLog("[RoomPlan Lifecycle] Cancelling scan session \(currentScanId)")
        processingTimer?.invalidate()
        processingTimer = nil
        captureView.captureSession.stop()
        phase = .idle
        message = "Scan cancelled. Existing room preserved."
        isProcessingLongerThanExpected = false
    }

    func discardReview() {
        NSLog("[RoomPlan Lifecycle] Discarded candidate scan \(currentScanId); preserving previous room")
        phase = .idle
        message = "Scan discarded. Previous room preserved."
    }

    // MARK: - RoomCaptureViewDelegate

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        let scanId = currentScanId
        if let error = error {
            NSLog("[RoomPlan Lifecycle] Scan \(scanId) shouldPresent error: \(error.localizedDescription)")
            DispatchQueue.main.async {
                guard self.currentScanId == scanId else { return }
                self.processingTimer?.invalidate()
                self.phase = .failed(message: "Scan processing failed: \(error.localizedDescription)")
            }
            return false
        }
        NSLog("[RoomPlan Lifecycle] Scan \(scanId) presenting post-processing view")
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        let scanId = currentScanId
        DispatchQueue.main.async {
            guard self.currentScanId == scanId else {
                NSLog("[RoomPlan Lifecycle] Ignored late callback for superseded scan \(scanId)")
                return
            }
            self.processingTimer?.invalidate()
            self.processingTimer = nil
            self.isProcessingLongerThanExpected = false

            if let error = error {
                NSLog("[RoomPlan Lifecycle] Scan \(scanId) didPresent error: \(error.localizedDescription)")
                self.phase = .failed(message: "Scan post-processing failed: \(error.localizedDescription)")
            } else {
                NSLog("[RoomPlan Lifecycle] Scan \(scanId) completed successfully: \(processedResult.walls.count) walls, \(processedResult.objects.count) objects")
                self.phase = .reviewing(room: processedResult)
                self.message = "Scan ready. Review room geometry and tap 'Accept scan'."
            }
        }
    }

    func exportCurrentRoom(_ room: CapturedRoom) {
        exportURL = nil
        do {
            let raw = try RoomExporter.data(room)
            let validated = RoomBridge().validate(text: String(decoding: raw, as: UTF8.self))
            guard !validated.isEmpty, let data = validated.data(using: .utf8) else {
                message = "Room geometry failed validation. Please scan again."
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("RoomWise-room.json")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            message = "Could not export room file. Please try again."
        }
    }
}

struct CaptureViewRepresentable: UIViewRepresentable {
    let controller: RoomCaptureController

    func makeUIView(context: Context) -> RoomCaptureView {
        return controller.captureView
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

enum RoomExporter {
    static func element(_ id: UUID, _ kind: String, _ d: SIMD3<Float>, _ t: simd_float4x4) -> [String: Any] {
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
