import Foundation
import Testing
@testable import Lumen
@testable import LumenCore

@Suite("Lumen M2")
struct LumenM2Tests {
    private let plexServer = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let jellyfinServer = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let audiobookshelfServer = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    // MARK: - CatalogUnifier

    @Test("Unifier merges copies by TMDB and keeps the richest metadata")
    func unifierMergesByTMDB() throws {
        let poster = URL(string: "https://images.example/dune-poster.jpg")
        let backdrop = URL(string: "https://images.example/dune-backdrop.jpg")

        let plex = makeItem(
            title: "Dune: Part Two",
            tmdb: "693134",
            poster: poster,
            serverID: plexServer,
            serverName: "Salón",
            itemID: "1001"
        )
        let jellyfin = makeItem(
            title: "Dune: Part Two",
            tmdb: "693134",
            overview: "Paul Atreides se une a los Fremen.",
            tagline: "Larga vida a los elegidos.",
            genres: ["Ciencia ficción", "Aventura"],
            rating: 8.5,
            backdrop: backdrop,
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-42"
        )

        let unified = CatalogUnifier().unify([plex, jellyfin])

        #expect(unified.count == 1)
        let item = try #require(unified.first)
        #expect(item.id == "tmdb-movie-693134")
        #expect(item.title == "Dune: Part Two")
        #expect(item.overview == "Paul Atreides se une a los Fremen.")
        #expect(item.genres.count == 2)
        #expect(item.rating == 8.5)
        #expect(item.posterURL == poster)
        #expect(item.backdropURL == backdrop)
        #expect(item.sources.count == 2)
        #expect(item.serverKinds.contains(.plex))
        #expect(item.serverKinds.contains(.jellyfin))
    }

    @Test("Unifier merges copies by IMDb when TMDB is missing")
    func unifierMergesByIMDb() throws {
        let first = makeItem(
            title: "Poor Things",
            tmdb: nil,
            imdb: "tt14230458",
            serverID: plexServer,
            serverName: "Salón",
            itemID: "2001"
        )
        let second = makeItem(
            title: "Pobres criaturas",
            tmdb: nil,
            imdb: "tt14230458",
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-77"
        )

        let unified = CatalogUnifier().unify([first, second])

        #expect(unified.count == 1)
        let item = try #require(unified.first)
        #expect(item.id == "imdb-movie-tt14230458")
        #expect(item.sources.count == 2)
        #expect(item.originalTitle == nil)
    }

    @Test("Unifier falls back to normalised title plus year")
    func unifierFallsBackToTitleAndYear() {
        let first = makeItem(
            title: "  Dune: Part Two ",
            year: 2024,
            serverID: plexServer,
            serverName: "Salón",
            itemID: "3001"
        )
        let sameTitleSameYear = makeItem(
            title: "dune: part two",
            year: 2024,
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-88"
        )
        let sameTitleOtherYear = makeItem(
            title: "Dune",
            year: 2021,
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-89"
        )

        let unified = CatalogUnifier().unify([first, sameTitleSameYear, sameTitleOtherYear])

        #expect(unified.count == 2)
        #expect(unified.contains { $0.year == 2024 && $0.sources.count == 2 })
        #expect(unified.contains { $0.year == 2021 && $0.sources.count == 1 })
    }

    @Test("Unifier scopes identifiers by media kind")
    func unifierScopesIdentifiersByKind() {
        let movie = makeItem(
            title: "Fargo",
            kind: .movie,
            tmdb: "275",
            serverID: plexServer,
            serverName: "Salón",
            itemID: "4001"
        )
        let series = makeItem(
            title: "Fargo",
            kind: .series,
            tmdb: "275",
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-90"
        )

        let unified = CatalogUnifier().unify([movie, series])

        #expect(unified.count == 2)
        #expect(unified.allSatisfy { $0.sources.count == 1 })
    }

    @Test("Unifier keeps the most recent playback progress")
    func unifierKeepsMostRecentProgress() throws {
        let oldDate = Date(timeIntervalSince1970: 1_760_000_000)
        let newDate = Date(timeIntervalSince1970: 1_765_000_000)

        let plex = makeItem(
            title: "Seguir viendo",
            tmdb: "555",
            position: 100,
            lastPlayed: oldDate,
            serverID: plexServer,
            serverName: "Salón",
            itemID: "5001"
        )
        let jellyfin = makeItem(
            title: "Seguir viendo",
            tmdb: "555",
            position: 300,
            lastPlayed: newDate,
            serverID: jellyfinServer,
            serverName: "Estudio",
            itemID: "jf-91"
        )

        let unified = CatalogUnifier().unify([plex, jellyfin])

        let item = try #require(unified.first)
        #expect(unified.count == 1)
        #expect(item.playbackPositionSeconds == 300)
        #expect(item.lastPlayedAt == newDate)
    }

    @Test("Unifier removes duplicate source copies")
    func unifierRemovesDuplicateSources() throws {
        let first = makeItem(
            title: "Copia única",
            tmdb: "777",
            serverID: plexServer,
            serverName: "Salón",
            itemID: "6001"
        )
        let duplicate = makeItem(
            title: "Copia única",
            tmdb: "777",
            serverID: plexServer,
            serverName: "Salón",
            itemID: "6001"
        )

        let unified = CatalogUnifier().unify([first, duplicate])

        let item = try #require(unified.first)
        #expect(item.sources.count == 1)
    }

    // MARK: - Plex fixtures

    @Test("Plex continue watching decodes and maps to a unified item")
    func plexContinueWatchingFixture() throws {
        let json = """
        {
          "MediaContainer": {
            "size": 1,
            "Hub": [
              {
                "type": "movie",
                "title": "Continue Watching",
                "Metadata": [
                  {
                    "ratingKey": "1001",
                    "key": "/library/metadata/1001",
                    "guid": "plex://movie/5d776",
                    "type": "movie",
                    "title": "Dune: Part Two",
                    "summary": "Paul Atreides se une a los Fremen.",
                    "year": 2024,
                    "duration": 9900000,
                    "viewOffset": 1200000,
                    "lastViewedAt": 1765000000,
                    "addedAt": 1764000000,
                    "thumb": "/library/metadata/1001/thumb/1764000000",
                    "art": "/library/metadata/1001/art/1764000000",
                    "Guid": [
                      { "id": "tmdb://693134" },
                      { "id": "imdb://tt15239678" }
                    ],
                    "Genre": [{ "tag": "Ciencia ficción" }],
                    "Media": [
                      {
                        "videoResolution": "4k",
                        "videoCodec": "hevc",
                        "audioCodec": "eac3",
                        "audioChannels": 6,
                        "videoDynamicRange": "HDR10",
                        "duration": 9900000,
                        "Part": [{ "key": "/library/parts/9001/file.mkv" }]
                      }
                    ]
                  }
                ]
              }
            ]
          }
        }
        """

        let baseURL = try #require(URL(string: "https://plex.example:32400"))
        let metadata = try PlexMediaClient.decodeMediaItems(from: Data(json.utf8))
        let items = PlexMediaClient.mediaItems(
            from: metadata,
            serverID: plexServer,
            serverName: "Salón",
            baseURL: baseURL,
            token: "plex-token"
        )

        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item.title == "Dune: Part Two")
        #expect(item.kind == .movie)
        #expect(item.year == 2024)
        #expect(item.externalIDs.tmdbID == "693134")
        #expect(item.externalIDs.imdbID == "tt15239678")
        #expect(item.playbackPositionSeconds == 1200)
        #expect(item.durationSeconds == 9900)
        #expect(item.lastPlayedAt == Date(timeIntervalSince1970: 1_765_000_000))
        #expect(item.sources.count == 1)

        let source = try #require(item.sources.first)
        #expect(source.serverKind == .plex)
        #expect(source.resolutionLabel == "4K")
        #expect(source.videoCodecLabel == "HEVC")
        #expect(source.audioCodecLabel == "E-AC3 5.1")
        #expect(source.isHDR)
        #expect(source.streamURL?.absoluteString.contains("X-Plex-Token=plex-token") == true)
        #expect(item.posterURL?.absoluteString.contains("X-Plex-Token=plex-token") == true)
    }

    @Test("Plex libraries decode and map by section type")
    func plexLibrariesFixture() throws {
        let json = """
        {
          "MediaContainer": {
            "Directory": [
              { "key": "1", "title": "Películas", "type": "movie" },
              { "key": "2", "title": "Series", "type": "show" },
              { "key": "3", "title": "Fotos", "type": "photo" }
            ]
          }
        }
        """

        let directories = try PlexMediaClient.decodeLibraries(from: Data(json.utf8))
        let libraries = PlexMediaClient.libraries(
            from: directories,
            serverID: plexServer,
            serverName: "Salón"
        )

        #expect(directories.count == 3)
        #expect(libraries.count == 2)
        #expect(libraries[0].title == "Películas")
        #expect(libraries[0].kind == .movie)
        #expect(libraries[1].kind == .series)
        #expect(libraries.allSatisfy { $0.serverKind == .plex })
    }

    // MARK: - Jellyfin fixtures

    @Test("Jellyfin resume decodes ticks and builds authenticated URLs")
    func jellyfinResumeFixture() throws {
        let json = """
        {
          "Items": [
            {
              "Id": "jf-item-1",
              "Name": "Pobres criaturas",
              "OriginalTitle": "Poor Things",
              "Overview": "Bella Baxter vuelve a la vida.",
              "ProductionYear": 2023,
              "CommunityRating": 8.1,
              "RunTimeTicks": 84600000000,
              "Type": "Movie",
              "ProviderIds": { "Tmdb": "792307", "Imdb": "tt14230458" },
              "UserData": {
                "PlaybackPositionTicks": 12600000000,
                "Played": false,
                "LastPlayedDate": "2026-12-01T20:15:00.0000000Z"
              },
              "ImageTags": { "Primary": "tag-primary" },
              "BackdropImageTags": ["tag-backdrop"],
              "MediaSources": [
                {
                  "MediaStreams": [
                    { "Type": "Video", "Codec": "hevc", "Height": 2160, "VideoRange": "HDR" },
                    { "Type": "Audio", "Codec": "eac3", "Channels": 6 }
                  ]
                }
              ]
            }
          ],
          "TotalRecordCount": 1
        }
        """

        let baseURL = try #require(URL(string: "https://jellyfin.example:8920"))
        let jellyfinItems = try JellyfinMediaClient.decodeItems(from: Data(json.utf8))
        let items = JellyfinMediaClient.mediaItems(
            from: jellyfinItems,
            serverID: jellyfinServer,
            serverName: "Estudio",
            baseURL: baseURL,
            token: "jellyfin-token"
        )

        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item.title == "Pobres criaturas")
        #expect(item.originalTitle == "Poor Things")
        #expect(item.kind == .movie)
        #expect(item.externalIDs.tmdbID == "792307")
        #expect(item.externalIDs.imdbID == "tt14230458")
        #expect(item.durationSeconds == 8460)
        #expect(item.playbackPositionSeconds == 1260)
        #expect(item.lastPlayedAt != nil)
        #expect(item.posterURL?.absoluteString.contains("/Items/jf-item-1/Images/Primary") == true)
        #expect(item.posterURL?.absoluteString.contains("api_key=jellyfin-token") == true)

        let source = try #require(item.sources.first)
        #expect(source.serverKind == .jellyfin)
        #expect(source.resolutionLabel == "4K")
        #expect(source.isHDR)
        #expect(source.videoCodecLabel == "HEVC")
        #expect(source.audioCodecLabel == "E-AC3 5.1")
        #expect(source.streamURL?.absoluteString.contains("/Videos/jf-item-1/stream") == true)
        #expect(source.streamURL?.absoluteString.contains("static=true") == true)
        #expect(source.streamURL?.absoluteString.contains("api_key=jellyfin-token") == true)
    }

    @Test("Jellyfin views decode to media libraries")
    func jellyfinViewsFixture() throws {
        let json = """
        {
          "Items": [
            { "Id": "views-movies", "Name": "Películas", "CollectionType": "movies" },
            { "Id": "views-tv", "Name": "Series", "CollectionType": "tvshows" },
            { "Id": "views-music", "Name": "Música", "CollectionType": "music" }
          ],
          "TotalRecordCount": 3
        }
        """

        let views = try JellyfinMediaClient.decodeViews(from: Data(json.utf8))
        let libraries = JellyfinMediaClient.libraries(
            from: views,
            serverID: jellyfinServer,
            serverName: "Estudio"
        )

        #expect(views.count == 3)
        #expect(libraries.count == 2)
        #expect(libraries[0].id == "views-movies")
        #expect(libraries[0].kind == .movie)
        #expect(libraries[1].kind == .series)
    }

    // MARK: - Audiobookshelf fixtures

    @Test("Audiobookshelf libraries decode with their media kind")
    func audiobookshelfLibrariesFixture() throws {
        let json = """
        {
          "libraries": [
            { "id": "abs-lib-1", "name": "Audiolibros", "mediaType": "book" },
            { "id": "abs-lib-2", "name": "Pódcasts", "mediaType": "podcast" }
          ],
          "total": 2
        }
        """

        let descriptors = try AudiobookshelfMediaClient.decodeLibraries(from: Data(json.utf8))
        let libraries = AudiobookshelfMediaClient.libraries(
            from: descriptors,
            serverID: audiobookshelfServer,
            serverName: "Biblioteca"
        )

        #expect(descriptors.count == 2)
        #expect(libraries.count == 2)
        #expect(libraries[0].kind == .audiobook)
        #expect(libraries[1].kind == .podcast)
        #expect(libraries.allSatisfy { $0.serverKind == .audiobookshelf })
    }

    @Test("Audiobookshelf items in progress decode with cover and progress")
    func audiobookshelfProgressFixture() throws {
        let json = """
        {
          "libraryItems": [
            {
              "id": "abs-item-1",
              "libraryId": "abs-lib-1",
              "mediaType": "book",
              "media": {
                "id": "abs-media-1",
                "duration": 45000,
                "metadata": {
                  "title": "El nombre del viento",
                  "authorName": "Patrick Rothfuss",
                  "narratorName": "Raúl Llorens",
                  "description": "Kvothe cuenta su historia.",
                  "genres": ["Fantasía"]
                },
                "coverPath": "/metadata/items/abs-item-1/cover.jpg"
              },
              "userMediaProgress": {
                "duration": 45000,
                "currentTime": 11250,
                "progress": 0.25,
                "isFinished": false,
                "lastUpdate": 1765000000000
              }
            }
          ]
        }
        """

        let baseURL = try #require(URL(string: "http://abs.example:13378"))
        let libraryItems = try AudiobookshelfMediaClient.decodeItemsInProgress(from: Data(json.utf8))
        let audiobooks = AudiobookshelfMediaClient.audiobooks(
            from: libraryItems,
            serverID: audiobookshelfServer,
            serverName: "Biblioteca",
            baseURL: baseURL,
            token: "abs-token"
        )

        #expect(audiobooks.count == 1)
        let audiobook = try #require(audiobooks.first)
        #expect(audiobook.id == "abs-item-1")
        #expect(audiobook.libraryID == "abs-lib-1")
        #expect(audiobook.title == "El nombre del viento")
        #expect(audiobook.author == "Patrick Rothfuss")
        #expect(audiobook.narrator == "Raúl Llorens")
        #expect(audiobook.durationSeconds == 45000)
        #expect(audiobook.currentTimeSeconds == 11250)
        #expect(audiobook.isFinished == false)
        #expect(audiobook.progressFraction == 0.25)
        #expect(audiobook.coverURL?.absoluteString.contains("/api/items/abs-item-1/cover") == true)
        #expect(audiobook.coverURL?.absoluteString.contains("token=abs-token") == true)
        #expect(audiobook.lastUpdatedAt == Date(timeIntervalSince1970: 1_765_000_000))
    }

    // MARK: - Helpers

    private func makeItem(
        title: String,
        kind: MediaKind = .movie,
        year: Int? = 2024,
        tmdb: String? = nil,
        imdb: String? = nil,
        overview: String? = nil,
        tagline: String? = nil,
        genres: [String] = [],
        rating: Double? = nil,
        poster: URL? = nil,
        backdrop: URL? = nil,
        duration: TimeInterval? = 7200,
        position: TimeInterval? = nil,
        lastPlayed: Date? = nil,
        addedAt: Date? = nil,
        serverID: UUID,
        serverName: String,
        itemID: String
    ) -> UnifiedMediaItem {
        let source = MediaSourceCopy(
            id: "\(serverName)-\(itemID)",
            serverID: serverID,
            serverName: serverName,
            serverKind: serverID == jellyfinServer ? .jellyfin : .plex,
            itemID: itemID,
            streamURL: URL(string: "https://media.example/\(itemID)"),
            resolutionLabel: "1080p",
            audioCodecLabel: "AAC 5.1",
            videoCodecLabel: "H.264",
            isHDR: false,
            durationSeconds: duration,
            playbackPositionSeconds: position
        )

        return UnifiedMediaItem(
            id: "\(serverName)-\(itemID)",
            title: title,
            year: year,
            kind: kind,
            overview: overview,
            tagline: tagline,
            genres: genres,
            rating: rating,
            posterURL: poster,
            backdropURL: backdrop,
            externalIDs: MediaExternalIDs(tmdbID: tmdb, imdbID: imdb),
            durationSeconds: duration,
            playbackPositionSeconds: position,
            lastPlayedAt: lastPlayed,
            addedAt: addedAt,
            sources: [source]
        )
    }
}
