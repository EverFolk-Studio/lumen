import Foundation

/// Merges the same title discovered on several servers into one unified entry.
///
/// Matching order:
/// 1. TMDB identifier, scoped by `MediaKind`.
/// 2. IMDb identifier, scoped by `MediaKind`.
/// 3. Normalised title + year + kind (only when neither identifier exists).
public struct CatalogUnifier: Sendable {
    public init() {}

    public func unify(_ items: [UnifiedMediaItem]) -> [UnifiedMediaItem] {
        guard items.count > 1 else { return items }

        var parent = Array(items.indices)
        func find(_ index: Int) -> Int {
            var current = index
            while parent[current] != current {
                parent[current] = parent[parent[current]]
                current = parent[current]
            }
            return current
        }
        func union(_ lhs: Int, _ rhs: Int) {
            let left = find(lhs)
            let right = find(rhs)
            if left != right {
                parent[right] = left
            }
        }

        var tmdbOwners: [String: Int] = [:]
        var imdbOwners: [String: Int] = [:]
        var fallbackOwners: [String: Int] = [:]

        for (index, item) in items.enumerated() {
            if let key = tmdbKey(for: item) {
                if let owner = tmdbOwners[key] {
                    union(index, owner)
                } else {
                    tmdbOwners[key] = index
                }
            }

            if let key = imdbKey(for: item) {
                if let owner = imdbOwners[key] {
                    union(index, owner)
                } else {
                    imdbOwners[key] = index
                }
            }

            if let key = fallbackKey(for: item) {
                if let owner = fallbackOwners[key] {
                    if !hasConflictingExternalIDs(items[index], items[owner]) {
                        union(index, owner)
                    }
                } else {
                    fallbackOwners[key] = index
                }
            }
        }

        var groups: [Int: [UnifiedMediaItem]] = [:]
        var groupOrder: [Int] = []
        for index in items.indices {
            let root = find(index)
            if groups[root] == nil {
                groupOrder.append(root)
            }
            groups[root, default: []].append(items[index])
        }

        return groupOrder.compactMap { root in
            guard let group = groups[root] else { return nil }
            return merge(group)
        }
    }

    // MARK: - Match keys

    private func hasConflictingExternalIDs(_ lhs: UnifiedMediaItem, _ rhs: UnifiedMediaItem) -> Bool {
        if let l = tmdbKey(for: lhs), let r = tmdbKey(for: rhs), l != r {
            return true
        }
        if let l = imdbKey(for: lhs), let r = imdbKey(for: rhs), l != r {
            return true
        }
        return false
    }

    private func tmdbKey(for item: UnifiedMediaItem) -> String? {
        externalKey(prefix: "tmdb", kind: item.kind, id: item.externalIDs.tmdbID)
    }

    private func imdbKey(for item: UnifiedMediaItem) -> String? {
        externalKey(prefix: "imdb", kind: item.kind, id: item.externalIDs.imdbID)
    }

    private func externalKey(prefix: String, kind: MediaKind, id: String?) -> String? {
        guard let id else { return nil }
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        return "\(prefix)|\(kind.rawValue)|\(trimmed)"
    }

    private func fallbackKey(for item: UnifiedMediaItem) -> String? {
        let title = normalisedTitle(item.title)
        guard !title.isEmpty, title != "sin titulo" else { return nil }
        let year = item.year.map(String.init) ?? "unknown"
        return "title|\(item.kind.rawValue)|\(title)|\(year)"
    }

    private func normalisedTitle(_ title: String) -> String {
        title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
    }

    // MARK: - Merging

    private func merge(_ group: [UnifiedMediaItem]) -> UnifiedMediaItem {
        var base = group[0]
        var baseScore = richness(of: base)
        for item in group.dropFirst() {
            let score = richness(of: item)
            if score > baseScore {
                base = item
                baseScore = score
            }
        }

        let baseIndex = group.firstIndex(of: base) ?? 0
        var ordered: [UnifiedMediaItem] = [group[baseIndex]]
        ordered.append(contentsOf: group.enumerated().compactMap { offset, item in
            offset == baseIndex ? nil : item
        })

        func firstNonEmpty(_ keyPath: KeyPath<UnifiedMediaItem, String?>) -> String? {
            for item in ordered {
                if let value = item[keyPath: keyPath]?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !value.isEmpty {
                    return value
                }
            }
            return nil
        }

        func firstValue<T>(_ keyPath: KeyPath<UnifiedMediaItem, T?>) -> T? {
            for item in ordered {
                if let value = item[keyPath: keyPath] {
                    return value
                }
            }
            return nil
        }

        let title = ordered
            .map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Sin título"
        let year = firstValue(\.year)
        let externalIDs = mergeExternalIDs(ordered)
        let genres = mergeGenres(ordered)
        let playback = mergedPlayback(ordered)
        let sources = mergeSources(ordered)

        return UnifiedMediaItem(
            id: stableID(kind: base.kind, title: title, year: year, externalIDs: externalIDs),
            title: title,
            originalTitle: firstNonEmpty(\.originalTitle),
            year: year,
            kind: base.kind,
            overview: firstNonEmpty(\.overview),
            tagline: firstNonEmpty(\.tagline),
            genres: genres,
            rating: firstValue(\.rating),
            posterURL: firstValue(\.posterURL),
            backdropURL: firstValue(\.backdropURL),
            externalIDs: externalIDs,
            durationSeconds: firstValue(\.durationSeconds),
            playbackPositionSeconds: playback.position,
            lastPlayedAt: playback.lastPlayedAt,
            addedAt: firstValue(\.addedAt),
            studio: firstNonEmpty(\.studio),
            sources: sources
        )
    }

    private func richness(of item: UnifiedMediaItem) -> Int {
        var score = 0
        if let overview = item.overview, !overview.isEmpty { score += 3 }
        if item.posterURL != nil { score += 2 }
        if item.backdropURL != nil { score += 2 }
        if item.rating != nil { score += 1 }
        if !item.genres.isEmpty { score += 2 }
        if let tagline = item.tagline, !tagline.isEmpty { score += 1 }
        if item.externalIDs.hasAnyID { score += 2 }
        if item.durationSeconds != nil { score += 1 }
        return score
    }

    private func mergeExternalIDs(_ items: [UnifiedMediaItem]) -> MediaExternalIDs {
        var tmdb: String?
        var imdb: String?
        var tvdb: String?
        for item in items {
            tmdb = tmdb ?? item.externalIDs.tmdbID
            imdb = imdb ?? item.externalIDs.imdbID
            tvdb = tvdb ?? item.externalIDs.tvdbID
        }
        return MediaExternalIDs(tmdbID: tmdb, imdbID: imdb, tvdbID: tvdb)
    }

    private func mergeGenres(_ items: [UnifiedMediaItem]) -> [String] {
        var seen: Set<String> = []
        var genres: [String] = []
        for item in items {
            for genre in item.genres {
                let trimmed = genre.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let key = trimmed.lowercased()
                if seen.insert(key).inserted {
                    genres.append(trimmed)
                }
            }
        }
        return genres
    }

    private func mergedPlayback(
        _ items: [UnifiedMediaItem]
    ) -> (position: TimeInterval?, lastPlayedAt: Date?) {
        let played = items.filter { item in
            item.lastPlayedAt != nil || (item.playbackPositionSeconds ?? 0) > 0
        }
        guard let latest = played.max(by: { lhs, rhs in
            let left = lhs.lastPlayedAt ?? .distantPast
            let right = rhs.lastPlayedAt ?? .distantPast
            if left != right { return left < right }
            return (lhs.playbackPositionSeconds ?? 0) < (rhs.playbackPositionSeconds ?? 0)
        }) else {
            return (nil, nil)
        }

        let position = latest.playbackPositionSeconds
            ?? items.compactMap(\.playbackPositionSeconds).max()
        return (position, latest.lastPlayedAt)
    }

    private func mergeSources(_ items: [UnifiedMediaItem]) -> [MediaSourceCopy] {
        var seen: Set<String> = []
        var sources: [MediaSourceCopy] = []
        for item in items {
            for source in item.sources {
                let key = "\(source.serverID.uuidString)|\(source.itemID)"
                if seen.insert(key).inserted {
                    sources.append(source)
                }
            }
        }
        return sources.sorted { lhs, rhs in
            if lhs.serverName != rhs.serverName {
                return lhs.serverName.localizedStandardCompare(rhs.serverName) == .orderedAscending
            }
            return lhs.itemID < rhs.itemID
        }
    }

    private func stableID(
        kind: MediaKind,
        title: String,
        year: Int?,
        externalIDs: MediaExternalIDs
    ) -> String {
        if let tmdb = externalIDs.tmdbID?.trimmingCharacters(in: .whitespacesAndNewlines), !tmdb.isEmpty {
            return "tmdb-\(kind.rawValue)-\(tmdb.lowercased())"
        }
        if let imdb = externalIDs.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines), !imdb.isEmpty {
            return "imdb-\(kind.rawValue)-\(imdb.lowercased())"
        }
        let slug = normalisedTitle(title)
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let fallbackSlug = slug.isEmpty ? "sin-titulo" : slug
        return "local-\(kind.rawValue)-\(fallbackSlug)-\(year.map(String.init) ?? "sin-anio")"
    }
}
