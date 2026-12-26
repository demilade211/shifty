import Foundation

/// A 3D model the model builds from simple shapes, such as an engine, a molecule or a building, for the user to
/// turn and click. Untrusted until `clean` has kept it small and inside its box.
public struct Model3D: Decodable, Equatable, Sendable {
    public enum Shape: String, Decodable, CaseIterable, Sendable { case box, sphere, cylinder, cone, torus, capsule, pyramid }

    public struct Part: Decodable, Equatable, Sendable {
        /// Middle of the part; y points up. The whole model fits inside -5 to 5.
        public var name: String, shape: Shape, x: Double, y: Double, z: Double
        /// The size along each axis before turning.
        public var width: Double, height: Double, depth: Double
        /// Turns in degrees about each axis, applied x, then y, then z.
        public var turn_x: Double, turn_y: Double, turn_z: Double
        /// "#RRGGBB".
        public var color: String

        public init(name: String, shape: Shape, x: Double = 0, y: Double = 0, z: Double = 0, width: Double = 1, height: Double = 1, depth: Double = 1,
                    turn_x: Double = 0, turn_y: Double = 0, turn_z: Double = 0, color: String = "#888888") {
            self.name = name; self.shape = shape; self.x = x; self.y = y; self.z = z
            self.width = width; self.height = height; self.depth = depth
            self.turn_x = turn_x; self.turn_y = turn_y; self.turn_z = turn_z; self.color = color
        }
    }

    public var title: String
    public var parts: [Part]

    public init(title: String, parts: [Part]) {
        self.title = title
        self.parts = parts
    }

    public static let maxParts = 40
    static let reach = 6.0, smallest = 0.02, largest = 10.0

    /// Nil when nothing is left to show.
    public static func clean(_ raw: Model3D?) -> Model3D? {
        guard let raw else { return nil }
        let parts = raw.parts.prefix(maxParts).compactMap { part -> Part? in
            let values = [part.x, part.y, part.z, part.width, part.height, part.depth, part.turn_x, part.turn_y, part.turn_z]
            guard values.allSatisfy(\.isFinite) else { return nil }
            var part = part
            part.name = String(part.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            if part.name.isEmpty { part.name = part.shape.rawValue }
            part.x = clamp(part.x, -reach, reach); part.y = clamp(part.y, -reach, reach); part.z = clamp(part.z, -reach, reach)
            part.width = clamp(part.width, smallest, largest); part.height = clamp(part.height, smallest, largest); part.depth = clamp(part.depth, smallest, largest)
            part.turn_x = part.turn_x.truncatingRemainder(dividingBy: 360)
            part.turn_y = part.turn_y.truncatingRemainder(dividingBy: 360)
            part.turn_z = part.turn_z.truncatingRemainder(dividingBy: 360)
            if rgb(part.color) == nil { part.color = "#8A8F99" }
            return part
        }
        guard !parts.isEmpty else { return nil }
        let title = raw.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)
        return Model3D(title: title.isEmpty ? "3D model" : String(title), parts: parts)
    }

    /// Red, green and blue from 0 to 1, from "#RRGGBB".
    public static func rgb(_ hex: String) -> (Double, Double, Double)? {
        let digits = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        return (Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    /// What clicking a part asks.
    public func question(about part: String) -> String { "Tell me about the \(part) in this \(title.lowercased()) and what it does." }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(max(value, low), high) }
}
