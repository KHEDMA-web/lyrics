import Foundation

struct LyricLine: Identifiable, Equatable, Codable {
    /// Index de la ligne (0, 1, 2…), sert aussi d'identifiant.
    let id: Int
    /// Moment où la ligne commence, en secondes.
    let time: TimeInterval
    let text: String

    var display: String { text.isEmpty ? "♪" : text }
}

enum LyricsResult {
    case synced([LyricLine])
    case unsynced
    case instrumental
    case notFound
}

/// Trouve les paroles synchronisées sur LRCLIB (gratuit, sans clé) et les garde en cache.
actor LyricsService {
    private let session: URLSession
    private let cacheDirectory: URL

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = ["User-Agent": "Paroles/1.0 (app perso iOS)"]
        session = URLSession(configuration: config)
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        cacheDirectory = caches.appendingPathComponent("lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Métadonnées

    /// Complète titre, artiste et durée via l'API publique d'iTunes
    /// quand Apple Music ne les donne pas (morceaux écoutés en streaming).
    func resolve(_ track: Track) async -> Track {
        guard !track.hasMetadata, !track.storeID.isEmpty else { return track }
        for country in ["dz", "fr", "us"] {
            var components = URLComponents(string: "https://itunes.apple.com/lookup")!
            components.queryItems = [
                URLQueryItem(name: "id", value: track.storeID),
                URLQueryItem(name: "country", value: country),
            ]
            guard let url = components.url,
                  let data = try? await fetch(url),
                  let response = try? JSONDecoder().decode(ITunesLookup.self, from: data),
                  let result = response.results.first(where: { $0.trackName != nil })
            else { continue }
            var resolved = track
            if resolved.title.isEmpty { resolved.title = result.trackName ?? "" }
            if resolved.artist.isEmpty { resolved.artist = result.artistName ?? "" }
            if resolved.album.isEmpty { resolved.album = result.collectionName ?? "" }
            if resolved.duration <= 0, let ms = result.trackTimeMillis { resolved.duration = Double(ms) / 1000 }
            return resolved
        }
        return track
    }

    // MARK: - Paroles

    func lyrics(for track: Track) async -> LyricsResult {
        if let cached = loadCache(for: track) { return .synced(cached) }

        var candidates: [LRCLibTrack] = []

        // 1. Recherche exacte (titre + artiste + album + durée).
        if let exact = await getExact(track) { candidates.append(exact) }

        // 2. Recherches plus souples avec un titre et un artiste nettoyés.
        if !candidates.contains(where: { $0.syncedLyrics?.isEmpty == false }) {
            let title = Self.cleanTitle(track.title)
            let artist = Self.mainArtist(track.artist)
            candidates += await search(["track_name": title, "artist_name": artist])
            if !candidates.contains(where: { $0.syncedLyrics?.isEmpty == false }) {
                candidates += await search(["q": "\(artist) \(title)"])
            }
        }

        if let best = pickBest(candidates, duration: track.duration), let synced = best.syncedLyrics {
            let lines = Self.parseLRC(synced)
            if !lines.isEmpty {
                saveCache(lines, for: track)
                return .synced(lines)
            }
        }
        if candidates.contains(where: { $0.instrumental == true }) { return .instrumental }
        if candidates.contains(where: { $0.plainLyrics?.isEmpty == false }) { return .unsynced }
        return .notFound
    }

    func clearCache(for track: Track) {
        try? FileManager.default.removeItem(at: cacheURL(for: track))
    }

    private func getExact(_ track: Track) async -> LRCLibTrack? {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
        ]
        if !track.album.isEmpty { items.append(URLQueryItem(name: "album_name", value: track.album)) }
        if track.duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))) }
        components.queryItems = items
        guard let url = components.url, let data = try? await fetch(url) else { return nil }
        return try? JSONDecoder().decode(LRCLibTrack.self, from: data)
    }

    private func search(_ params: [String: String]) async -> [LRCLibTrack] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url, let data = try? await fetch(url) else { return [] }
        return (try? JSONDecoder().decode([LRCLibTrack].self, from: data)) ?? []
    }

    /// Préfère les paroles synchronisées dont la durée colle au morceau (±3 s).
    private func pickBest(_ candidates: [LRCLibTrack], duration: TimeInterval) -> LRCLibTrack? {
        let synced = candidates.filter { $0.syncedLyrics?.isEmpty == false }
        guard !synced.isEmpty else { return nil }
        guard duration > 0 else { return synced.first }
        let sorted = synced.sorted { abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration) }
        if let first = sorted.first, abs((first.duration ?? 0) - duration) <= 3 { return first }
        // Aucune durée ne colle : on prend quand même la plus proche, dans une limite raisonnable.
        if let first = sorted.first, abs((first.duration ?? 0) - duration) <= 15 { return first }
        return nil
    }

    private func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    // MARK: - Cache

    private func cacheURL(for track: Track) -> URL {
        let raw = "\(track.artist)-\(track.title)-\(Int(track.duration))"
        let safe = raw.unicodeScalars
            .map { CharacterSet.alphanumerics.contains($0) ? String($0) : "_" }
            .joined()
            .prefix(150)
        return cacheDirectory.appendingPathComponent("\(safe).json")
    }

    private func loadCache(for track: Track) -> [LyricLine]? {
        guard let data = try? Data(contentsOf: cacheURL(for: track)) else { return nil }
        return try? JSONDecoder().decode([LyricLine].self, from: data)
    }

    private func saveCache(_ lines: [LyricLine], for track: Track) {
        guard let data = try? JSONEncoder().encode(lines) else { return }
        try? data.write(to: cacheURL(for: track), options: .atomic)
    }

    // MARK: - Nettoyage et lecture du format LRC

    static func cleanTitle(_ title: String) -> String {
        var t = title
        let patterns = [
            #"\s*[\(\[][^\)\]]*(feat\.?|ft\.?|with|remaster|version|edit|live|mono|stereo|deluxe)[^\)\]]*[\)\]]"#,
            #"\s+-\s+.*(remaster|version|edit|live|mono|stereo).*$"#,
        ]
        for pattern in patterns {
            t = t.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    static func mainArtist(_ artist: String) -> String {
        let separators = [" & ", ", ", " feat. ", " feat ", " ft. ", " x ", " X "]
        var a = artist
        for sep in separators {
            if let range = a.range(of: sep) { a = String(a[..<range.lowerBound]) }
        }
        return a.trimmingCharacters(in: .whitespaces)
    }

    static func parseLRC(_ lrc: String) -> [LyricLine] {
        guard let tagRegex = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#),
              let wordRegex = try? NSRegularExpression(pattern: #"<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>"#)
        else { return [] }

        var globalOffset: TimeInterval = 0
        var entries: [(TimeInterval, String)] = []

        for rawLine in lrc.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.lowercased().hasPrefix("[offset:") {
                let value = line.dropFirst(8).dropLast().trimmingCharacters(in: .whitespaces)
                if let ms = Double(value) { globalOffset = ms / 1000 }
                continue
            }
            let ns = line as NSString
            let matches = tagRegex.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }

            var text = ns.substring(from: last.range.location + last.range.length)
            text = wordRegex.stringByReplacingMatches(
                in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
            text = text.trimmingCharacters(in: .whitespaces)

            for match in matches {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                entries.append((max(0, minutes * 60 + seconds - globalOffset), text))
            }
        }

        return entries
            .sorted { $0.0 < $1.0 }
            .enumerated()
            .map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }
}

// MARK: - Réponses des API

private struct LRCLibTrack: Decodable {
    let trackName: String?
    let artistName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

private struct ITunesLookup: Decodable {
    struct Result: Decodable {
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Int?
    }
    let results: [Result]
}
