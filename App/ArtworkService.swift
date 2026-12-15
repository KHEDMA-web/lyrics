import UIKit

/// Une pochette prête à l'emploi : l'image en grand pour l'app, une miniature pour CarPlay,
/// et les couleurs pour le fond en dégradé.
struct ProcessedArtwork {
    let image: UIImage
    let thumbnail: Data?
    let palette: ArtworkPalette
}

enum ArtworkService {
    /// Télécharge la pochette depuis l'API publique d'iTunes (si Apple Music ne la fournit pas).
    static func download(for track: Track) async -> UIImage? {
        guard let url = await artworkURL(for: track),
              let response = try? await URLSession.shared.data(from: url)
        else { return nil }
        return UIImage(data: response.0)
    }

    private static func artworkURL(for track: Track) async -> URL? {
        var candidates: [URLComponents] = []
        if !track.storeID.isEmpty {
            for country in ["dz", "fr", "us"] {
                var c = URLComponents(string: "https://itunes.apple.com/lookup")!
                c.queryItems = [URLQueryItem(name: "id", value: track.storeID), URLQueryItem(name: "country", value: country)]
                candidates.append(c)
            }
        }
        if !track.title.isEmpty {
            var c = URLComponents(string: "https://itunes.apple.com/search")!
            c.queryItems = [
                URLQueryItem(name: "term", value: "\(track.artist) \(track.title)"),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "limit", value: "1"),
            ]
            candidates.append(c)
        }
        for components in candidates {
            guard let url = components.url,
                  let fetched = try? await URLSession.shared.data(from: url),
                  let response = try? JSONDecoder().decode(Lookup.self, from: fetched.0),
                  let small = response.results.compactMap(\.artworkUrl100).first
            else { continue }
            return URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
        }
        return nil
    }

    private struct Lookup: Decodable {
        struct Result: Decodable { let artworkUrl100: String? }
        let results: [Result]
    }

    // MARK: - Traitement

    static func process(_ image: UIImage) -> ProcessedArtwork {
        ProcessedArtwork(image: image, thumbnail: thumbnail(of: image), palette: palette(of: image))
    }

    /// Plus petite qualité acceptable pour rester sous ~2 200 octets (limite de 4 Ko des Live Activities).
    static func thumbnail(of image: UIImage, maxBytes: Int = 2_200) -> Data? {
        for side in [88.0, 76.0, 64.0, 56.0, 48.0] {
            let resized = render(image, side: side)
            for quality in [0.62, 0.48, 0.36, 0.26] {
                if let data = resized.jpegData(compressionQuality: quality), data.count <= maxBytes {
                    return data
                }
            }
        }
        return nil
    }

    private static func render(_ image: UIImage, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Couleurs du fond : moyenne du haut et du bas de la pochette (assombries) + la teinte la plus vive.
    static func palette(of image: UIImage) -> ArtworkPalette {
        let side = 12
        guard let cg = render(image, side: CGFloat(side)).cgImage else { return .default }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return .default }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

        var topSum = (0.0, 0.0, 0.0), bottomSum = (0.0, 0.0, 0.0)
        var best: (CGFloat, UIColor)? = nil
        for y in 0..<side {
            for x in 0..<side {
                let i = (y * side + x) * 4
                let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
                // Les lignes du tampon vont du haut de l'image vers le bas.
                if y < side / 2 { topSum.0 += r; topSum.1 += g; topSum.2 += b }
                else { bottomSum.0 += r; bottomSum.1 += g; bottomSum.2 += b }
                let color = UIColor(red: r, green: g, blue: b, alpha: 1)
                var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
                color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
                let score = s * v
                if v > 0.35, best == nil || score > best!.0 { best = (score, color) }
            }
        }
        let n = Double(side * side / 2)
        let top = UIColor(red: topSum.0 / n, green: topSum.1 / n, blue: topSum.2 / n, alpha: 1)
        let bottom = UIColor(red: bottomSum.0 / n, green: bottomSum.1 / n, blue: bottomSum.2 / n, alpha: 1)
        let accent = best?.1 ?? UIColor(red: 1, green: 0.42, blue: 0.55, alpha: 1)
        return ArtworkPalette(
            top: hex(adjust(top, maxBrightness: 0.55, minSaturation: 0.25)),
            bottom: hex(adjust(bottom, maxBrightness: 0.28, minSaturation: 0.2)),
            accent: hex(adjust(accent, maxBrightness: 1, minSaturation: 0.45, minBrightness: 0.75))
        )
    }

    private static func adjust(_ color: UIColor, maxBrightness: CGFloat, minSaturation: CGFloat, minBrightness: CGFloat = 0) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        // Une pochette grise reste grise : on ne sature que si elle a déjà une teinte.
        let saturation = s > 0.08 ? max(s, minSaturation) : s
        return UIColor(hue: h, saturation: saturation, brightness: min(max(v, minBrightness), maxBrightness), alpha: 1)
    }

    private static func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    // MARK: - Pochette du mode démo (dessinée, aucune vraie pochette)

    static func demoCover() -> UIImage {
        let size = CGSize(width: 600, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.98, green: 0.45, blue: 0.32, alpha: 1).cgColor,
                          UIColor(red: 0.55, green: 0.16, blue: 0.52, alpha: 1).cgColor,
                          UIColor(red: 0.08, green: 0.10, blue: 0.30, alpha: 1).cgColor]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.55, 1])!
            cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor(red: 1, green: 0.85, blue: 0.55, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 200, y: 150, width: 200, height: 200))
            UIColor(red: 0.05, green: 0.06, blue: 0.18, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 380, width: 600, height: 220))
            UIColor(white: 1, alpha: 0.25).setFill()
            for i in 0..<6 { cg.fill(CGRect(x: 40 + i * 95, y: 400 + (i % 3) * 18, width: 50, height: 4)) }
        }
    }
}
