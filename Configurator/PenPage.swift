import SwiftUI
import AppKit

// MARK: the curve

struct CurveEditor: View {
    @Binding var points: [CGPoint]
    var live: Float?
    @State private var dragging: Int?

    private func table() -> [Float] { (try? PressureCurve.build(points)) ?? [] }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for step in 1..<4 {
                        let fraction = CGFloat(step) / 4
                        context.stroke(Path { $0.move(to: CGPoint(x: fraction * size.width, y: 0))
                                              $0.addLine(to: CGPoint(x: fraction * size.width, y: size.height)) },
                                       with: .color(Color(white: 0.22)), lineWidth: 1)
                        context.stroke(Path { $0.move(to: CGPoint(x: 0, y: fraction * size.height))
                                              $0.addLine(to: CGPoint(x: size.width, y: fraction * size.height)) },
                                       with: .color(Color(white: 0.22)), lineWidth: 1)
                    }
                    let values = table()
                    guard values.count > 1 else { return }
                    var path = Path()
                    for (index, value) in values.enumerated() {
                        let point = CGPoint(x: CGFloat(index) / CGFloat(values.count - 1) * size.width,
                                            y: (1 - CGFloat(value)) * size.height)
                        index == 0 ? path.move(to: point) : path.addLine(to: point)
                    }
                    var filled = path
                    filled.addLine(to: CGPoint(x: size.width, y: size.height))
                    filled.addLine(to: CGPoint(x: 0, y: size.height))
                    filled.closeSubpath()
                    context.fill(filled, with: .color(accent.opacity(0.22)))
                    context.stroke(path, with: .color(accent), lineWidth: 2)

                    if let live, values.count > 1 {
                        let index = Int((min(max(live, 0), 1) * Float(values.count - 1)).rounded())
                        let x = CGFloat(index) / CGFloat(values.count - 1) * size.width
                        let y = (1 - CGFloat(values[index])) * size.height
                        context.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                                       with: .color(.white.opacity(0.35)), lineWidth: 1)
                        context.fill(Path(ellipseIn: CGRect(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(.white))
                    }
                }
                ForEach(points.indices, id: \.self) { index in
                    handle(index: index, size: size)
                }
            }
            .background(Color(white: 0.1))
            .contentShape(Rectangle())
            .onTapGesture { location in addPoint(at: location, size: size) }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func handle(index: Int, size: CGSize) -> some View {
        let point = points[index]
        let centre = CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
        let isEnd = index == 0 || index == points.count - 1
        return Circle()
            .fill(dragging == index ? Color.white : accent)
            .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 1))
            .frame(width: 13, height: 13)
            .position(centre)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    dragging = index
                    var x = value.location.x / size.width
                    let y = min(max(1 - value.location.y / size.height, 0), 1)
                    if isEnd { x = point.x } else {
                        // Keep the inputs ordered, or the curve stops being a function.
                        let lower = points[index - 1].x + 0.02, upper = points[index + 1].x - 0.02
                        x = min(max(x, lower), max(lower, upper))
                    }
                    points[index] = CGPoint(x: x, y: y)
                }
                .onEnded { _ in dragging = nil })
            .onTapGesture(count: 2) { if !isEnd { points.remove(at: index) } }
            .help(isEnd ? "Ponta fixa da curva — só sobe e desce" : "Arraste para moldar. Dois cliques remove.")
    }

    private func addPoint(at location: CGPoint, size: CGSize) {
        let x = min(max(location.x / size.width, 0.02), 0.98)
        let y = min(max(1 - location.y / size.height, 0), 1)
        guard let slot = points.firstIndex(where: { $0.x > x }), slot > 0 else { return }
        guard x - points[slot - 1].x > 0.02, points[slot].x - x > 0.02 else { return }
        points.insert(CGPoint(x: x, y: y), at: slot)
    }
}

// MARK: live pen readings

struct PenSample: Equatable {
    var pressure: Float = 0
    var tilt: CGPoint = .zero
    var inProximity = false
}

/// A scratch pad that reports what the pen is doing. The tablet events arrive
/// straight from macOS, so this needs no permission and no driver cooperation.
struct PenSketchPad: NSViewRepresentable {
    @Binding var sample: PenSample

    func makeNSView(context: Context) -> SketchView {
        let view = SketchView()
        view.onSample = { sample = $0 }
        return view
    }
    func updateNSView(_ view: SketchView, context: Context) { view.onSample = { sample = $0 } }

    final class SketchView: NSView {
        var onSample: ((PenSample) -> Void)?
        private var strokes: [[(point: CGPoint, width: CGFloat)]] = []
        private var current: [(point: CGPoint, width: CGFloat)] = []

        override var acceptsFirstResponder: Bool { true }
        override var isFlipped: Bool { true }
        override func viewDidMoveToWindow() { window?.acceptsMouseMovedEvents = true }

        private func record(_ event: NSEvent, drawing: Bool) {
            let pressure = event.subtype == .tabletPoint ? event.pressure : Float(event.pressure)
            var reading = PenSample(pressure: pressure, inProximity: true)
            if event.subtype == .tabletPoint { reading.tilt = CGPoint(x: event.tilt.x, y: event.tilt.y) }
            onSample?(reading)
            if drawing {
                current.append((convert(event.locationInWindow, from: nil), CGFloat(pressure) * 7 + 0.6))
                needsDisplay = true
            }
        }

        override func mouseDown(with event: NSEvent) { current = []; record(event, drawing: true) }
        override func mouseDragged(with event: NSEvent) { record(event, drawing: true) }
        override func mouseUp(with event: NSEvent) {
            record(event, drawing: true)
            if current.count > 1 { strokes.append(current) }
            if strokes.count > 40 { strokes.removeFirst() }
            current = []
            onSample?(PenSample(pressure: 0, tilt: .zero, inProximity: true))
            needsDisplay = true
        }
        override func tabletPoint(with event: NSEvent) { record(event, drawing: false) }
        override func tabletProximity(with event: NSEvent) {
            onSample?(PenSample(pressure: 0, tilt: .zero, inProximity: event.isEnteringProximity))
        }

        func clear() { strokes = []; current = []; needsDisplay = true }

        override func draw(_ dirtyRect: NSRect) {
            NSColor(white: 0.1, alpha: 1).setFill()
            dirtyRect.fill()
            NSColor(calibratedRed: 0.38, green: 0.90, blue: 0.75, alpha: 0.95).setStroke()
            for stroke in strokes + [current] where stroke.count > 1 {
                for index in 1..<stroke.count {
                    let path = NSBezierPath()
                    path.move(to: stroke[index - 1].point)
                    path.line(to: stroke[index].point)
                    path.lineWidth = stroke[index].width
                    path.lineCapStyle = .round
                    path.stroke()
                }
            }
        }
    }
}

struct PressureGauge: View {
    let pressure: Float
    var fullScale: Float = PressureCurve.fullScale

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().trim(from: 0, to: 0.5)
                    .stroke(Color(white: 0.2), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                Circle().trim(from: 0, to: 0.5 * CGFloat(min(max(pressure, 0), 1)))
                    .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                Text("\(Int((pressure * fullScale).rounded()))")
                    .font(.system(size: 22, weight: .semibold, design: .monospaced))
                    .offset(y: -14)
            }
            .rotationEffect(.degrees(180))
            .frame(width: 150, height: 150)
            .padding(.bottom, -72)
            .clipped()
            HStack {
                Text("0").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(fullScale))").font(.caption2).foregroundStyle(.secondary)
            }.frame(width: 150)
        }
    }
}

struct PenDiagram: View {
    @Binding var selected: String
    let names: [String]

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.18)],
                                          startPoint: .leading, endPoint: .trailing))
                .frame(width: 34, height: 250)
                .overlay(alignment: .top) {
                    Capsule().fill(accent.opacity(0.75)).frame(width: 22, height: 16).padding(.top, 8)
                }
                .overlay(alignment: .top) {
                    VStack(spacing: 10) {
                        ForEach(Array(names.enumerated()), id: \.offset) { index, title in
                            Button { selected = "PenButtons.\(index)" } label: {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(selected == "PenButtons.\(index)" ? accent : Color(white: 0.28))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(accent.opacity(0.7), lineWidth: 1))
                                    .frame(width: 22, height: 26)
                            }.buttonStyle(.plain).help(title)
                        }
                    }.padding(.top, 96)
                }
            Triangle().fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.45)],
                                           startPoint: .top, endPoint: .bottom))
                .frame(width: 34, height: 54)
            Button { selected = "TipButton" } label: {
                Circle().fill(selected == "TipButton" ? accent : Color(white: 0.55))
                    .frame(width: 9, height: 9)
            }.buttonStyle(.plain).help("Ponta").padding(.top, 2)
        }
    }

    struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}

extension PenArtwork {
    var image: NSImage? {
        guard let url = Bundle.main.url(forResource: id, withExtension: "png", subdirectory: "pens")
            ?? Bundle.main.url(forResource: id, withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }
}

/// The pen, drawn from its photo, with the clickable parts on top of it.
struct PenArtworkView: View {
    let artwork: PenArtwork
    @Binding var selected: String

    var body: some View {
        GeometryReader { geometry in
            // Scale so the pen itself fills the height, not the transparent square.
            let scale = geometry.size.height / artwork.content.height
            let offsetX = geometry.size.width / 2 - artwork.content.midX * scale
            let offsetY = geometry.size.height / 2 - artwork.content.midY * scale
            ZStack(alignment: .topLeading) {
                if let image = artwork.image {
                    Image(nsImage: image).resizable().interpolation(.high)
                        .frame(width: scale, height: scale)
                        .offset(x: offsetX, y: offsetY)
                } else {
                    Text("imagem \(artwork.id).png não encontrada no app")
                        .font(.caption).foregroundStyle(.orange).frame(maxWidth: .infinity)
                }
                hotspot(artwork.tip, key: "TipButton", label: "Ponta", scale: scale, dx: offsetX, dy: offsetY)
                if let eraser = artwork.eraser {
                    hotspot(eraser, key: "EraserButton", label: "Borracha", scale: scale, dx: offsetX, dy: offsetY)
                }
                ForEach(Array(artwork.buttons.enumerated()), id: \.offset) { index, rect in
                    hotspot(rect, key: artwork.part(at: index), label: "Botão \(index + 1)",
                            scale: scale, dx: offsetX, dy: offsetY)
                }
            }
        }
    }

    private func hotspot(_ rect: CGRect, key: String, label: String,
                         scale: CGFloat, dx: CGFloat, dy: CGFloat) -> some View {
        let chosen = selected == key
        return Button { selected = key } label: {
            RoundedRectangle(cornerRadius: 4)
                .fill(chosen ? accent.opacity(0.45) : Color.clear)
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(chosen ? accent : accent.opacity(0.35), lineWidth: chosen ? 2 : 1))
        }
        .buttonStyle(.plain)
        .frame(width: rect.width * scale, height: rect.height * scale)
        .offset(x: dx + rect.minX * scale, y: dy + rect.minY * scale)
        .help(label)
        .accessibilityLabel(label)
    }
}
