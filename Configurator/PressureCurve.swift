import Foundation

// The same curve the PressureCurve filter applies inside the driver. Kept in
// Float, like the plugin, so what the app draws is what the pen will do — a
// Double version here would drift from the C# one in the last digits.
enum PressureCurve {
    static let resolution = 1024
    static let fullScale: Float = 16383
    static let identity: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]

    struct Invalid: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func validate(_ points: [CGPoint]) throws {
        guard points.count >= 2 else { throw Invalid(message: "A curva precisa de pelo menos dois pontos.") }
        for (index, point) in points.enumerated() {
            guard (0...1).contains(point.x), (0...1).contains(point.y) else {
                throw Invalid(message: "Os pontos têm de ficar entre 0 e 1.")
            }
            if index > 0, point.x <= points[index - 1].x {
                throw Invalid(message: "A entrada tem de crescer ponto a ponto.")
            }
        }
        guard abs(points[0].x) < 1e-6, abs(points[points.count - 1].x - 1) < 1e-6 else {
            throw Invalid(message: "A curva tem de começar na entrada 0 e terminar na entrada 1.")
        }
    }

    /// Fritsch-Carlson monotone cubic: the curve can only move the way the points
    /// move, so a steep ramp never dips on the way up.
    static func build(_ points: [CGPoint]) throws -> [Float] {
        try validate(points)
        let n = points.count
        let x = points.map { Float($0.x) }, y = points.map { Float($0.y) }

        var slope = [Float](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) { slope[i] = (y[i + 1] - y[i]) / (x[i + 1] - x[i]) }

        var tangent = [Float](repeating: 0, count: n)
        tangent[0] = slope[0]
        tangent[n - 1] = slope[n - 2]
        for i in 1..<(n - 1) { tangent[i] = (slope[i - 1] + slope[i]) / 2 }

        for i in 0..<(n - 1) {
            if slope[i] == 0 { tangent[i] = 0; tangent[i + 1] = 0; continue }
            let a = tangent[i] / slope[i], b = tangent[i + 1] / slope[i]
            let sum = a * a + b * b
            if sum > 9 {
                let scale = 3 / sum.squareRoot()
                tangent[i] = scale * a * slope[i]
                tangent[i + 1] = scale * b * slope[i]
            }
        }

        var table = [Float](repeating: 0, count: resolution)
        var segment = 0
        for step in 0..<resolution {
            let t = Float(step) / Float(resolution - 1)
            while segment < n - 2 && t > x[segment + 1] { segment += 1 }
            let h = x[segment + 1] - x[segment]
            let s = (t - x[segment]) / h
            let s2 = s * s, s3 = s2 * s
            let value = (2 * s3 - 3 * s2 + 1) * y[segment]
                      + (s3 - 2 * s2 + s) * h * tangent[segment]
                      + (-2 * s3 + 3 * s2) * y[segment + 1]
                      + (s3 - s2) * h * tangent[segment + 1]
            table[step] = min(max(value, 0), 1)
        }
        return table
    }

    static func json(_ points: [CGPoint]) -> String {
        let rows = points.map { "[\(trimmed($0.x)),\(trimmed($0.y))]" }.joined(separator: ",")
        return "[\(rows)]"
    }

    static func points(fromJSON text: String) -> [CGPoint]? {
        guard let data = text.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[Double]] else { return nil }
        let parsed = rows.compactMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        return parsed.count == rows.count && parsed.count >= 2 ? parsed : nil
    }

    private static func trimmed(_ value: CGFloat) -> String {
        let rounded = (value * 10000).rounded() / 10000
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%g", rounded)
    }
}
