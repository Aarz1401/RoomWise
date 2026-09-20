import SwiftUI
import FitCheckShared

private let forestGreen = Color(red: 0.14, green: 0.29, blue: 0.21)
private let sageSurface = Color(red: 0.94, green: 0.95, blue: 0.94)
private let sageBorder = Color(red: 0.86, green: 0.89, blue: 0.87)
private let openingsAmber = Color(red: 0.73, green: 0.41, blue: 0.13)
private let charcoalText = Color(red: 0.09, green: 0.13, blue: 0.11)

struct FloorPlanCanvas: View {
    let room: Room
    let selectedProduct: Product?
    @Binding var pose: Pose
    let onPoseChange: (Pose) -> Void

    var body: some View {
        VStack(spacing: 12) {
            FloorPlanDrawingView(
                room: room,
                selectedProduct: selectedProduct,
                pose: $pose,
                onPoseChange: onPoseChange
            )
            .frame(height: 280)

            if let product = selectedProduct {
                PlacementControlsView(
                    room: room,
                    product: product,
                    pose: $pose,
                    onPoseChange: onPoseChange
                )
            }
        }
    }
}

struct FloorPlanDrawingView: View {
    let room: Room
    let selectedProduct: Product?
    @Binding var pose: Pose
    let onPoseChange: (Pose) -> Void

    @State private var dragStartPose: Pose? = nil

    var body: some View {
        GeometryReader { geometry in
            let bounds = computeBounds(room: room)
            let minX = bounds.minX
            let maxX = bounds.maxX
            let minZ = bounds.minZ
            let maxZ = bounds.maxZ
            let roomWidth = max(maxX - minX, 1.0)
            let roomHeight = max(maxZ - minZ, 1.0)
            let padding: CGFloat = 20.0
            let scale = min((geometry.size.width - padding * 2) / CGFloat(roomWidth),
                            (geometry.size.height - padding * 2) / CGFloat(roomHeight))

            Canvas { context, size in
                func toScreen(x: Double, z: Double) -> CGPoint {
                    let sx = padding + CGFloat(x - minX) * scale
                    let sz = padding + CGFloat(z - minZ) * scale
                    return CGPoint(x: sx, y: sz)
                }

                // 1. Grid
                var gx = floor(minX * 2) / 2.0
                while gx <= maxX {
                    var p = Path()
                    p.move(to: toScreen(x: gx, z: minZ))
                    p.addLine(to: toScreen(x: gx, z: maxZ))
                    context.stroke(p, with: .color(sageBorder.opacity(0.6)), lineWidth: 0.8)
                    gx += 0.5
                }
                var gz = floor(minZ * 2) / 2.0
                while gz <= maxZ {
                    var p = Path()
                    p.move(to: toScreen(x: minX, z: gz))
                    p.addLine(to: toScreen(x: maxX, z: gz))
                    context.stroke(p, with: .color(sageBorder.opacity(0.6)), lineWidth: 0.8)
                    gz += 0.5
                }

                // 2. Walls
                for wall in room.walls {
                    let ends = GeometryKt.wallEnds(e: wall)
                    if ends.count >= 2 {
                        var p = Path()
                        p.move(to: toScreen(x: ends[0].x, z: ends[0].z))
                        p.addLine(to: toScreen(x: ends[1].x, z: ends[1].z))
                        context.stroke(p, with: .color(forestGreen), lineWidth: 3.5)
                    }
                }

                // 3. Openings
                for opening in room.openings {
                    let ends = GeometryKt.wallEnds(e: opening)
                    if ends.count >= 2 {
                        var p = Path()
                        p.move(to: toScreen(x: ends[0].x, z: ends[0].z))
                        p.addLine(to: toScreen(x: ends[1].x, z: ends[1].z))
                        context.stroke(p, with: .color(openingsAmber), lineWidth: 3.0)
                    }
                }

                // 4. Objects
                for obj in room.objects {
                    let fp = GeometryKt.footprint(d: obj.dimensions, p: obj.pose)
                    if fp.count >= 4 {
                        var p = Path()
                        p.move(to: toScreen(x: fp[0].x, z: fp[0].z))
                        for pt in fp.dropFirst() {
                            p.addLine(to: toScreen(x: pt.x, z: pt.z))
                        }
                        p.closeSubpath()
                        context.fill(p, with: .color(sageSurface.opacity(0.85)))
                        context.stroke(p, with: .color(forestGreen.opacity(0.5)), lineWidth: 1.2)
                    }
                }

                // 5. Selected chair footprint
                if let product = selectedProduct, let dims = product.previewSize() {
                    let fp = GeometryKt.footprint(d: dims, p: pose)
                    if fp.count >= 4 {
                        var p = Path()
                        p.move(to: toScreen(x: fp[0].x, z: fp[0].z))
                        for pt in fp.dropFirst() {
                            p.addLine(to: toScreen(x: pt.x, z: pt.z))
                        }
                        p.closeSubpath()
                        context.fill(p, with: .color(forestGreen.opacity(0.25)))
                        context.stroke(p, with: .color(forestGreen), lineWidth: 2.2)

                        let center = toScreen(x: pose.x, z: pose.z)
                        let wCm = Int(round(dims.width * 100))
                        let dCm = Int(round(dims.depth * 100))
                        context.draw(Text("\(wCm) × \(dCm) cm").font(.system(size: 11, weight: .semibold)), at: center)
                    }
                }

                // 6. 1m scale bar
                let sStart = CGPoint(x: 16, y: geometry.size.height - 16)
                let sEnd = CGPoint(x: 16 + CGFloat(1.0) * scale, y: geometry.size.height - 16)
                var sp = Path()
                sp.move(to: sStart)
                sp.addLine(to: sEnd)
                context.stroke(sp, with: .color(forestGreen), lineWidth: 2.5)
                context.draw(Text("1 m").font(.system(size: 10, weight: .medium)), at: CGPoint(x: 16 + (scale / 2.0), y: geometry.size.height - 26))
            }
            .background(Color(red: 0.97, green: 0.97, blue: 0.96))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(sageBorder, lineWidth: 1))
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard selectedProduct?.previewSize() != nil else { return }
                        if dragStartPose == nil {
                            dragStartPose = pose
                        }
                        if let start = dragStartPose {
                            let dmx = Double(value.translation.width / scale)
                            let dmz = Double(value.translation.height / scale)
                            let newPose = Pose(x: start.x + dmx, z: start.z + dmz, yaw: start.yaw)
                            pose = newPose
                            onPoseChange(newPose)
                        }
                    }
                    .onEnded { _ in
                        dragStartPose = nil
                    }
            )
        }
    }

    private func computeBounds(room: Room) -> (minX: Double, maxX: Double, minZ: Double, maxZ: Double) {
        var allX: [Double] = []
        var allZ: [Double] = []

        for w in room.walls {
            let ends = GeometryKt.wallEnds(e: w)
            for pt in ends {
                allX.append(pt.x)
                allZ.append(pt.z)
            }
        }
        for o in room.objects {
            allX.append(o.pose.x)
            allZ.append(o.pose.z)
        }

        let minX = (allX.min() ?? 0.0) - 0.5
        let maxX = (allX.max() ?? 4.0) + 0.5
        let minZ = (allZ.min() ?? 0.0) - 0.5
        let maxZ = (allZ.max() ?? 4.0) + 0.5

        return (minX, maxX, minZ, maxZ)
    }
}

struct PlacementControlsView: View {
    let room: Room
    let product: Product
    @Binding var pose: Pose
    let onPoseChange: (Pose) -> Void

    @State private var showDetails: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            if let dims = product.previewSize() {
                HStack {
                    Text(product.title)
                        .font(.subheadline.bold())
                        .foregroundColor(charcoalText)
                        .lineLimit(1)
                    Spacer()
                    let wCm = Int(round(dims.width * 100))
                    let dCm = Int(round(dims.depth * 100))
                    let hCm = Int(round(dims.height * 100))
                    Text("\(wCm) × \(dCm) × \(hCm) cm")
                        .font(.caption.monospaced())
                        .foregroundColor(charcoalText)
                }

                // Rotation slider & buttons
                HStack(spacing: 12) {
                    let degValue = (Int(round(pose.yaw * 180.0 / .pi).truncatingRemainder(dividingBy: 360.0)) + 360) % 360
                    Text("Rotation \(degValue)°")
                        .font(.caption)
                        .foregroundColor(charcoalText)
                        .frame(width: 84, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: {
                                let deg = (pose.yaw * 180.0 / .pi).truncatingRemainder(dividingBy: 360.0)
                                return deg < 0 ? deg + 360.0 : deg
                            },
                            set: { newDeg in
                                let newPose = Pose(x: pose.x, z: pose.z, yaw: newDeg * .pi / 180.0)
                                pose = newPose
                                onPoseChange(newPose)
                            }
                        ),
                        in: 0...360
                    )
                    .tint(forestGreen)

                    Button("+90°") {
                        let newDeg = ((pose.yaw * 180.0 / .pi) + 90.0).truncatingRemainder(dividingBy: 360.0)
                        let newPose = Pose(x: pose.x, z: pose.z, yaw: newDeg * .pi / 180.0)
                        pose = newPose
                        onPoseChange(newPose)
                    }
                    .buttonStyle(.bordered)
                    .tint(forestGreen)
                    .controlSize(.small)

                    Button("Reset") {
                        let newPose = Pose(x: 2.0, z: 2.0, yaw: 0.0)
                        pose = newPose
                        onPoseChange(newPose)
                    }
                    .buttonStyle(.bordered)
                    .tint(forestGreen)
                    .controlSize(.small)
                }

                // Geometry Check Banner
                let result = GeometryKt.checkPlacement(room: room, d: dims, p: pose)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Circle()
                            .fill(result.fits ? forestGreen : openingsAmber)
                            .frame(width: 8, height: 8)
                        Text(conciseStatus(result))
                            .font(.caption.bold())
                            .foregroundColor(result.fits ? forestGreen : openingsAmber)
                        Spacer()
                        Button(showDetails ? "Hide details" : "Details") {
                            showDetails.toggle()
                        }
                        .font(.caption)
                        .foregroundColor(forestGreen)
                    }
                    if showDetails {
                        Text(result.explanation())
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .padding(.top, 2)
                    }
                }
                .padding(10)
                .background(sageSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(product.title)
                            .font(.subheadline.bold())
                            .foregroundColor(charcoalText)
                            .lineLimit(1)
                        Text("Dimensions unavailable. Add them to preview this chair.")
                            .font(.caption)
                            .foregroundColor(openingsAmber)
                    }
                    Spacer()
                }
                .padding(10)
                .background(sageSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func conciseStatus(_ r: PlacementResult) -> String {
        if !r.collisions.isEmpty {
            return "Overlaps: \(r.collisions.joined(separator: ", "))"
        }
        if r.boundary == "Outside scanned boundary" {
            return "Outside scanned boundary"
        }
        if !r.complete {
            return "Boundary check incomplete"
        }
        if r.fits {
            return "Fits captured geometry"
        }
        return "Fit not confirmed"
    }
}
