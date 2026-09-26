import Foundation
import CoreGraphics

// A photo of a pen, with the parts you can click on it. Coordinates are
// fractions of the image, measured from the artwork itself, so a replacement
// photo only needs its numbers re-measured, not the view rewritten.
struct PenArtwork: Identifiable, Equatable {
    let id: String
    let name: String
    /// Bounding box of the pen inside the image — the rest is transparent margin
    /// that would otherwise shrink the pen to a sliver.
    let content: CGRect
    let tip: CGRect
    let eraser: CGRect?
    let buttons: [CGRect]

    static let catalogue: [PenArtwork] = [
        PenArtwork(id: "x3-pro", name: "X3 Pro",
                   content: CGRect(x: 0.449, y: 0.041, width: 0.083, height: 0.905),
                   tip: CGRect(x: 0.462, y: 0.880, width: 0.076, height: 0.075),
                   eraser: CGRect(x: 0.466, y: 0.041, width: 0.068, height: 0.062),
                   buttons: [CGRect(x: 0.458, y: 0.536, width: 0.072, height: 0.106),
                             CGRect(x: 0.458, y: 0.642, width: 0.072, height: 0.106)]),
        PenArtwork(id: "x3-slim", name: "X3 Slim",
                   content: CGRect(x: 0.479, y: 0.085, width: 0.048, height: 0.843),
                   tip: CGRect(x: 0.484, y: 0.862, width: 0.046, height: 0.070),
                   eraser: nil,
                   buttons: [CGRect(x: 0.482, y: 0.625, width: 0.046, height: 0.038),
                             CGRect(x: 0.482, y: 0.689, width: 0.046, height: 0.038)])
    ]

    static func named(_ id: String?) -> PenArtwork? {
        guard let id else { return nil }
        return catalogue.first { $0.id == id }
    }

    func part(at index: Int) -> String { "PenButtons.\(index)" }
}
