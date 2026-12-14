import LumenCore
import Foundation
import Observation

/// Per-server live TV preferences persisted in `UserDefaults`.
@MainActor
@Observable
final class LiveTVPreferencesStore {
    static let recentLimit = 20

    private let defaults: UserDefaults
    private let keyPrefix: String

    private(set) var favoritesByServer: [String: [Int]] = [:]
    private(set) var recentsByServer: [String: [Int]] = [:]
    private(set) var hiddenCategoriesByServer: [String: [String]] = [:]

    init(defaults: UserDefaults = .standard, keyPrefix: String = "lumen.livetv") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        load()
    }

    // MARK: - Favorites

    func isFavorite(channelID: Int, serverID: UUID) -> Bool {
        favoritesByServer[serverID.uuidString]?.contains(channelID) ?? false
    }

    func toggleFavorite(channelID: Int, serverID: UUID) {
        let key = serverID.uuidString
        var values = favoritesByServer[key] ?? []
        if let index = values.firstIndex(of: channelID) {
            values.remove(at: index)
        } else {
            values.append(channelID)
            values.sort()
        }
        favoritesByServer[key] = values.isEmpty ? nil : values
        persist(favoritesByServer, forKey: favoritesKey)
    }

    // MARK: - Recents

    func recentChannelIDs(for serverID: UUID) -> [Int] {
        recentsByServer[serverID.uuidString] ?? []
    }

    func recordRecent(channelID: Int, serverID: UUID) {
        let key = serverID.uuidString
        var values = recentsByServer[key] ?? []
        values.removeAll { $0 == channelID }
        values.insert(channelID, at: 0)
        if values.count > Self.recentLimit {
            values = Array(values.prefix(Self.recentLimit))
        }
        recentsByServer[key] = values
        persist(recentsByServer, forKey: recentsKey)
    }

    // MARK: - Hidden categories

    func isCategoryHidden(_ categoryID: String, serverID: UUID) -> Bool {
        hiddenCategoriesByServer[serverID.uuidString]?.contains(categoryID) ?? false
    }

    func hiddenCategoryIDs(for serverID: UUID) -> Set<String> {
        Set(hiddenCategoriesByServer[serverID.uuidString] ?? [])
    }

    func setCategoryHidden(_ categoryID: String, serverID: UUID, hidden: Bool) {
        let key = serverID.uuidString
        var values = Set(hiddenCategoriesByServer[key] ?? [])
        if hidden {
            values.insert(categoryID)
        } else {
            values.remove(categoryID)
        }
        hiddenCategoriesByServer[key] = values.isEmpty ? nil : values.sorted()
        persist(hiddenCategoriesByServer, forKey: hiddenCategoriesKey)
    }

    func clearPreferences(for serverID: UUID) {
        let key = serverID.uuidString
        favoritesByServer[key] = nil
        recentsByServer[key] = nil
        hiddenCategoriesByServer[key] = nil
        persist(favoritesByServer, forKey: favoritesKey)
        persist(recentsByServer, forKey: recentsKey)
        persist(hiddenCategoriesByServer, forKey: hiddenCategoriesKey)
    }

    // MARK: - Storage

    private var favoritesKey: String { "\(keyPrefix).favorites" }
    private var recentsKey: String { "\(keyPrefix).recents" }
    private var hiddenCategoriesKey: String { "\(keyPrefix).hiddenCategories" }

    private func load() {
        favoritesByServer = decode([String: [Int]].self, forKey: favoritesKey) ?? [:]
        recentsByServer = decode([String: [Int]].self, forKey: recentsKey) ?? [:]
        hiddenCategoriesByServer = decode([String: [String]].self, forKey: hiddenCategoriesKey) ?? [:]
    }

    private func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func persist<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
