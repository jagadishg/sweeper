import SwiftUI
import SweeperCore

/// Radial map of a folder: each ring is one level deeper, arc length is proportional to size.
struct SunburstView: View {
    let focus: FileNode
    var maxDepth = 4
    var canGoUp = false
    var onOpen: (FileNode) -> Void
    var onSelect: (FileNode) -> Void
    var onUp: () -> Void

    @State private var hovered: FileNode?

    struct Arc {
        let node: FileNode
        let depth: Int
        let start: Double
        let end: Double
        let color: Color
    }

    private var arcs: [Arc] { Self.layout(focus, maxDepth: maxDepth) }

    var body: some View {
        GeometryReader { geo in
            let arcs = arcs
            let geometry = RingGeometry(size: geo.size, maxDepth: maxDepth)
            ZStack {
                Canvas { context, _ in
                    for arc in arcs {
                        let path = geometry.path(for: arc)
                        let isHovered = hovered === arc.node
                        context.fill(path, with: .color(isHovered ? arc.color.opacity(0.75) : arc.color))
                        context.stroke(path, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 1)
                    }
                    let hub = Path(ellipseIn: CGRect(x: geometry.center.x - geometry.hubRadius,
                                                     y: geometry.center.y - geometry.hubRadius,
                                                     width: geometry.hubRadius * 2, height: geometry.hubRadius * 2))
                    context.fill(hub, with: .color(Color(nsColor: .controlBackgroundColor)))
                }
                hubLabel
                    .frame(width: geometry.hubRadius * 1.6)
                    .position(geometry.center)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(point): hovered = geometry.hit(point, in: arcs)?.node
                case .ended: hovered = nil
                }
            }
            .gesture(SpatialTapGesture().onEnded { value in
                if geometry.isInHub(value.location), canGoUp {
                    onUp()
                } else if let arc = geometry.hit(value.location, in: arcs) {
                    if arc.node.isDirectory && !arc.node.children.isEmpty { onOpen(arc.node) } else { onSelect(arc.node) }
                }
            })
            .help(hovered.map { "\($0.name) — \($0.size.formattedBytes)" } ?? "")
        }
    }

    private var hubLabel: some View {
        let node = hovered ?? focus
        return VStack(spacing: 4) {
            Text(node.name)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(node.size.formattedBytes)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
            if node.isDirectory {
                Text("\(node.fileCount.formatted()) files")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if hovered == nil && canGoUp {
                Text("Click to go up")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Layout

    static func layout(_ focus: FileNode, maxDepth: Int) -> [Arc] {
        var arcs: [Arc] = []
        guard focus.size > 0 else { return arcs }
        let total = Double(focus.size)
        let minFraction = 0.003

        func visit(_ node: FileNode, depth: Int, start: Double, hue: Double) {
            guard depth <= maxDepth, node.isDirectory else { return }
            var cursor = start
            for child in node.children {
                let span = Double(child.size) / total
                guard span >= minFraction else { break } // children are sorted, the rest are smaller
                arcs.append(Arc(node: child, depth: depth, start: cursor, end: cursor + span,
                                color: color(for: child, hue: hue, depth: depth)))
                visit(child, depth: depth + 1, start: cursor, hue: hue)
                cursor += span
            }
        }

        var cursor = 0.0
        for (index, child) in focus.children.enumerated() {
            let span = Double(child.size) / total
            guard span >= minFraction else { break }
            let hue = (Double(index) * 0.618_034).truncatingRemainder(dividingBy: 1)
            arcs.append(Arc(node: child, depth: 1, start: cursor, end: cursor + span,
                            color: color(for: child, hue: hue, depth: 1)))
            visit(child, depth: 2, start: cursor, hue: hue)
            cursor += span
        }
        return arcs
    }

    static func color(for node: FileNode, hue: Double, depth: Int) -> Color {
        if node.isAggregate { return Color(white: 0.6) }
        let shade = Double(depth - 1) * 0.08
        if node.isDirectory {
            return Color(hue: hue, saturation: 0.62 - shade, brightness: 0.86 + shade * 0.5)
        }
        return Color(hue: hue, saturation: 0.25, brightness: 0.8)
    }
}

private struct RingGeometry {
    let center: CGPoint
    let hubRadius: CGFloat
    let ringWidth: CGFloat

    init(size: CGSize, maxDepth: Int) {
        let radius = min(size.width, size.height) / 2 - 8
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        hubRadius = radius * 0.3
        ringWidth = (radius - hubRadius) / CGFloat(maxDepth)
    }

    func radii(depth: Int) -> (inner: CGFloat, outer: CGFloat) {
        let inner = hubRadius + CGFloat(depth - 1) * ringWidth
        return (inner, inner + ringWidth)
    }

    func path(for arc: SunburstView.Arc) -> Path {
        let (inner, outer) = radii(depth: arc.depth)
        let a0 = Angle.radians(arc.start * 2 * .pi - .pi / 2)
        let a1 = Angle.radians(arc.end * 2 * .pi - .pi / 2)
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: a0, endAngle: a1, clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
        path.closeSubpath()
        return path
    }

    func isInHub(_ point: CGPoint) -> Bool {
        hypot(point.x - center.x, point.y - center.y) < hubRadius
    }

    func hit(_ point: CGPoint, in arcs: [SunburstView.Arc]) -> SunburstView.Arc? {
        let dx = point.x - center.x, dy = point.y - center.y
        let distance = hypot(dx, dy)
        guard distance >= hubRadius else { return nil }
        let depth = Int((distance - hubRadius) / ringWidth) + 1
        var fraction = (atan2(dy, dx) + .pi / 2) / (2 * .pi)
        if fraction < 0 { fraction += 1 }
        return arcs.first { $0.depth == depth && fraction >= $0.start && fraction < $0.end }
    }
}
