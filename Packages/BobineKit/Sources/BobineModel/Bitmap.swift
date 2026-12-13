/// Image 1 bit prête pour la tête d'impression : bit de poids fort à gauche, 1 = noir.
public struct Bitmap: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let data: [UInt8]

    public var widthBytes: Int { (width + 7) / 8 }

    public init(width: Int, height: Int, data: [UInt8]) {
        precondition(data.count == ((width + 7) / 8) * height, "Taille des données incohérente")
        self.width = width
        self.height = height
        self.data = data
    }

    /// Image entièrement blanche.
    public init(blankWidth width: Int, height: Int) {
        self.init(width: width, height: height, data: [UInt8](repeating: 0, count: ((width + 7) / 8) * height))
    }

    public func isBlack(x: Int, y: Int) -> Bool {
        data[y * widthBytes + x / 8] & (UInt8(0x80) >> UInt8(x % 8)) != 0
    }

    /// Met bout à bout plusieurs images de même largeur (image de toute la bande).
    public static func stacked(_ parts: [Bitmap]) -> Bitmap? {
        guard let width = parts.first?.width, parts.allSatisfy({ $0.width == width }) else { return nil }
        return Bitmap(width: width, height: parts.reduce(0) { $0 + $1.height }, data: parts.flatMap(\.data))
    }
}

public enum PrintHead {
    /// Largeur de la tête : 384 points (48 mm à 203 dpi).
    public static let width = 384
    public static let dpi = 203
}
