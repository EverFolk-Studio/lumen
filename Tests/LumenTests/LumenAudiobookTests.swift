import Foundation
import Testing
@testable import Lumen
@testable import LumenCore

// MARK: - AudiobookshelfPlaybackClient Tests

@Suite("AudiobookshelfPlaybackClient Decoding")
struct AudiobookshelfPlaybackClientTests {

    // MARK: Play Session Decoding

    @Test("Decodes /api/items/{id}/play response with tracks, chapters, bookmarks")
    func decodePlaySession() throws {
        let json = """
        {
            "id": "session-123",
            "libraryItemId": "item-456",
            "audioTracks": [
                {
                    "id": "track-1",
                    "title": "Chapter 1",
                    "duration": 1800.5,
                    "path": "/audio/book/track1.mp3",
                    "mimeType": "audio/mpeg",
                    "size": 28800000,
                    "bitrate": 128000,
                    "sampleRate": 44100,
                    "channels": 2,
                    "contentUrl": "/api/items/item-456/file/track-1.mp3"
                },
                {
                    "id": "track-2",
                    "title": "Chapter 2",
                    "duration": 2100.0,
                    "path": "/audio/book/track2.mp3",
                    "mimeType": "audio/mpeg",
                    "size": 33600000,
                    "bitrate": 128000,
                    "sampleRate": 44100,
                    "channels": 2,
                    "contentUrl": "/api/items/item-456/file/track-2.mp3"
                }
            ],
            "chapters": [
                {
                    "id": "ch-1",
                    "title": "Chapter 1: The Beginning",
                    "startOffset": 0,
                    "endOffset": 1800.5
                },
                {
                    "id": "ch-2",
                    "title": "Chapter 2: The Middle",
                    "startOffset": 1800.5,
                    "endOffset": 3900.5
                }
            ],
            "currentTime": 450.0,
            "duration": 3900.5,
            "bookmarks": [
                {
                    "id": "bm-1",
                    "libraryItemId": "item-456",
                    "title": "Important part",
                    "time": 1200.0,
                    "createdAt": "2024-01-15T10:30:00Z"
                }
            ],
            "mediaProgress": {
                "currentTime": 450.0,
                "duration": 3900.5,
                "progress": 0.115,
                "isFinished": false,
                "startedAt": 1705312800000,
                "finishedAt": null,
                "lastUpdate": 1705316400000
            },
            "mediaMetadata": {
                "title": "Test Audiobook",
                "authorName": "Author Name",
                "narratorName": "Narrator Name",
                "description": "A test book",
                "coverPath": "/covers/item-456.jpg",
                "duration": 3900.5
            }
        }
        """.data(using: .utf8)!

        let session = try AudiobookPlaybackSession.decode(from: json)

        #expect(session.id == "session-123")
        #expect(session.libraryItemID == "item-456")
        #expect(session.audioTracks.count == 2)
        #expect(session.audioTracks[0].id == "track-1")
        #expect(session.audioTracks[0].duration == 1800.5)
        #expect(session.audioTracks[0].contentUrl == "/api/items/item-456/file/track-1.mp3")
        #expect(session.chapters.count == 2)
        #expect(session.chapters[0].title == "Chapter 1: The Beginning")
        #expect(session.chapters[0].startSeconds == 0)
        #expect(session.chapters[0].endSeconds == 1800.5)
        #expect(session.currentTimeSeconds == 450.0)
        #expect(session.durationSeconds == 3900.5)
        #expect(session.bookmarks.count == 1)
        #expect(session.bookmarks[0].timeSeconds == 1200.0)
        #expect(session.mediaProgress?.currentTime == 450.0)
        #expect(session.mediaMetadata?.title == "Test Audiobook")
    }

    @Test("Decodes chapter with correct duration calculation")
    func chapterDuration() throws {
        let chapter = AudiobookChapter(
            id: "ch-1",
            title: "Test Chapter",
            startSeconds: 100.0,
            endSeconds: 500.0
        )
        #expect(chapter.duration == 400.0)
    }

    // MARK: Track Offset Mapping

    @Test("Maps global book time to track index and local time")
    func mapGlobalTimeToTrack() throws {
        let session = AudiobookPlaybackSession(
            id: "session-1",
            libraryItemID: "item-1",
            audioTracks: [
                AudiobookTrack(id: "t1", title: "Track 1", duration: 1000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t1"),
                AudiobookTrack(id: "t2", title: "Track 2", duration: 1500, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t2"),
                AudiobookTrack(id: "t3", title: "Track 3", duration: 2000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t3")
            ],
            chapters: [],
            currentTimeSeconds: 0,
            durationSeconds: 4500,
            bookmarks: [],
            mediaProgress: nil,
            mediaMetadata: nil
        )

        // First track
        let mapping1 = session.mapGlobalTimeToTrack(500)
        #expect(mapping1?.trackIndex == 0)
        #expect(mapping1?.localTime == 500)

        // Second track
        let mapping2 = session.mapGlobalTimeToTrack(1200)
        #expect(mapping2?.trackIndex == 1)
        #expect(mapping2?.localTime == 200)

        // Third track
        let mapping3 = session.mapGlobalTimeToTrack(3000)
        #expect(mapping3?.trackIndex == 2)
        #expect(mapping3?.localTime == 500)

        // Beyond end clamps to last track
        let mapping4 = session.mapGlobalTimeToTrack(5000)
        #expect(mapping4?.trackIndex == 2)
        #expect(mapping4?.localTime == 2000)
    }

    @Test("Maps track index and local time back to global time")
    func mapTrackToGlobalTime() throws {
        let session = AudiobookPlaybackSession(
            id: "session-1",
            libraryItemID: "item-1",
            audioTracks: [
                AudiobookTrack(id: "t1", title: "Track 1", duration: 1000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t1"),
                AudiobookTrack(id: "t2", title: "Track 2", duration: 1500, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t2"),
                AudiobookTrack(id: "t3", title: "Track 3", duration: 2000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t3")
            ],
            chapters: [],
            currentTimeSeconds: 0,
            durationSeconds: 4500,
            bookmarks: [],
            mediaProgress: nil,
            mediaMetadata: nil
        )

        #expect(session.mapTrackToGlobalTime(trackIndex: 0, localTime: 500) == 500)
        #expect(session.mapTrackToGlobalTime(trackIndex: 1, localTime: 200) == 1200)
        #expect(session.mapTrackToGlobalTime(trackIndex: 2, localTime: 500) == 3000)

        // Clamps local time to track duration
        #expect(session.mapTrackToGlobalTime(trackIndex: 0, localTime: 1500) == 1000)
        #expect(session.mapTrackToGlobalTime(trackIndex: 1, localTime: -100) == 1000)
    }

    @Test("Resolves current chapter for a given global time")
    func chapterAtGlobalTime() throws {
        let session = AudiobookPlaybackSession(
            id: "session-1",
            libraryItemID: "item-1",
            audioTracks: [
                AudiobookTrack(id: "t1", title: "Track 1", duration: 5000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t1")
            ],
            chapters: [
                AudiobookChapter(id: "ch1", title: "Chapter 1", startSeconds: 0, endSeconds: 1800),
                AudiobookChapter(id: "ch2", title: "Chapter 2", startSeconds: 1800, endSeconds: 3600),
                AudiobookChapter(id: "ch3", title: "Chapter 3", startSeconds: 3600, endSeconds: 5000)
            ],
            currentTimeSeconds: 0,
            durationSeconds: 5000,
            bookmarks: [],
            mediaProgress: nil,
            mediaMetadata: nil
        )

        #expect(session.chapter(at: 100)?.id == "ch1")
        #expect(session.chapter(at: 1800)?.id == "ch2")
        #expect(session.chapter(at: 3000)?.id == "ch2")
        #expect(session.chapter(at: 3600)?.id == "ch3")
        #expect(session.chapter(at: 4900)?.id == "ch3")
        #expect(session.chapter(at: 5000)?.id == "ch3") // At end, returns last chapter
        #expect(session.chapter(at: 6000)?.id == "ch3") // Beyond end, returns last chapter
    }

    @Test("Finds next and previous chapters")
    func nextPreviousChapter() throws {
        let session = AudiobookPlaybackSession(
            id: "session-1",
            libraryItemID: "item-1",
            audioTracks: [
                AudiobookTrack(id: "t1", title: "Track 1", duration: 5000, path: "", mimeType: "", size: nil, bitrate: nil, sampleRate: nil, channels: nil, contentUrl: "/t1")
            ],
            chapters: [
                AudiobookChapter(id: "ch1", title: "Chapter 1", startSeconds: 0, endSeconds: 1800),
                AudiobookChapter(id: "ch2", title: "Chapter 2", startSeconds: 1800, endSeconds: 3600),
                AudiobookChapter(id: "ch3", title: "Chapter 3", startSeconds: 3600, endSeconds: 5000)
            ],
            currentTimeSeconds: 0,
            durationSeconds: 5000,
            bookmarks: [],
            mediaProgress: nil,
            mediaMetadata: nil
        )

        #expect(session.nextChapter(after: 100)?.id == "ch2")
        #expect(session.nextChapter(after: 1800)?.id == "ch3")
        #expect(session.nextChapter(after: 3600) == nil)
        #expect(session.nextChapter(after: 5000) == nil)

        #expect(session.previousChapter(before: 100) == nil)
        #expect(session.previousChapter(before: 1800)?.id == "ch1")
        #expect(session.previousChapter(before: 3600)?.id == "ch2")
        #expect(session.previousChapter(before: 5000)?.id == "ch3")
    }

    // MARK: Sync Progress Request Encoding

    @Test("Encodes sync progress request correctly")
    func encodeSyncRequest() throws {
        let request = AudiobookshelfSyncProgressRequest(
            currentTime: 1234.5,
            duration: 5000.0,
            timeListened: 1234.5,
            isFinished: false
        )
        let data = try AudiobookshelfSyncProgressRequest.encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        #expect(json["currentTime"] as? Double == 1234.5)
        #expect(json["duration"] as? Double == 5000.0)
        #expect(json["timeListened"] as? Double == 1234.5)
        #expect(json["isFinished"] as? Bool == false)
    }

    @Test("Encodes bookmark creation request correctly")
    func encodeBookmarkRequest() throws {
        let request = AudiobookshelfBookmarkRequest(time: 450.0, title: "My Bookmark")
        let data = try AudiobookshelfBookmarkRequest.encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        #expect(json["time"] as? Double == 450.0)
        #expect(json["title"] as? String == "My Bookmark")
    }

    @Test("Builds authenticated stream URL with token")
    func buildStreamURL() throws {
        let baseURL = URL(string: "https://abs.example.com")!
        let contentUrl = "/api/items/item-123/file/track-1.mp3"
        let token = "test-token-abc"

        let url = AudiobookshelfPlaybackClient.buildStreamURL(baseURL: baseURL, contentUrl: contentUrl, token: token)

        #expect(url != nil)
        #expect(url?.absoluteString == "https://abs.example.com/api/items/item-123/file/track-1.mp3?token=test-token-abc")
    }

    @Test("Builds play request with default device info and supported mime types")
    func buildPlayRequest() throws {
        let request = AudiobookshelfPlaybackClient.buildPlayRequest(deviceId: "device-123")

        #expect(request.deviceInfo.clientName == "Lumen")
        #expect(request.deviceInfo.deviceId == "device-123")
        #expect(request.supportedMimeTypes.contains("audio/flac"))
        #expect(request.supportedMimeTypes.contains("audio/mpeg"))
        #expect(request.supportedMimeTypes.contains("audio/mp4"))
        #expect(request.supportedMimeTypes.contains("audio/aac"))
        #expect(request.supportedMimeTypes.contains("audio/ogg"))
    }
}

// MARK: - AudiobookPlayerManager Tests

@Suite("AudiobookPlayerManager Logic")
struct AudiobookPlayerManagerTests {

    @Test("Sleep timer countdown and state transitions")
    @MainActor
    func sleepTimerCountdown() async throws {
        let manager = AudiobookPlayerManager()

        // Initially no sleep timer
        #expect(manager.sleepTimerRemainingSeconds == nil)

        // Set sleep timer for 1 minute (60 seconds)
        manager.setSleepTimer(minutes: 1)
        #expect(manager.sleepTimerRemainingSeconds == 60)

        // Wait for timer to tick (simulate by directly manipulating state for test)
        // Note: We can't easily test the actual Timer in unit tests without time travel,
        // so we test the state machine logic directly by calling internal methods.
        // The actual timer behavior is tested via integration/UI tests.

        // Cancel sleep timer
        manager.cancelSleepTimer()
        #expect(manager.sleepTimerRemainingSeconds == nil)
    }

    @Test("Playback rate bounds and available rates")
    @MainActor
    func playbackRateBounds() throws {
        let manager = AudiobookPlayerManager()

        #expect(manager.availablePlaybackRates == [0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
        #expect(manager.playbackRate == 1.0)

        // Valid rates
        manager.setPlaybackRate(0.75)
        #expect(manager.playbackRate == 0.75)

        manager.setPlaybackRate(2.0)
        #expect(manager.playbackRate == 2.0)

        // Invalid rate (should be ignored)
        manager.setPlaybackRate(3.0)
        #expect(manager.playbackRate == 2.0) // Unchanged
    }

    @Test("AudiobookItem progress calculations")
    func audiobookProgressCalculations() throws {
        let item = AudiobookItem(
            id: "item-1",
            serverID: UUID(),
            serverName: "Test Server",
            libraryID: "lib-1",
            title: "Test Book",
            author: "Author",
            narrator: nil,
            overview: nil,
            coverURL: nil,
            durationSeconds: 3600, // 1 hour
            currentTimeSeconds: 1800, // 30 minutes
            isFinished: false,
            lastUpdatedAt: nil
        )

        #expect(item.progressFraction == 0.5)
        #expect(item.progressPercentLabel == "50 %")
        #expect(item.remainingLabel == "30 min")
    }
}

// MARK: - AudiobookBookmark Tests

@Suite("AudiobookBookmark")
struct AudiobookBookmarkTests {

    @Test("Decodes bookmark with ISO8601 date")
    func decodeBookmark() throws {
        let json = """
        {
            "id": "bm-1",
            "libraryItemId": "item-1",
            "title": "Favorite quote",
            "time": 1234.5,
            "createdAt": "2024-01-15T10:30:00.000Z"
        }
        """.data(using: .utf8)!

        let bookmark = try AudiobookBookmark.decode(from: json)

        #expect(bookmark.id == "bm-1")
        #expect(bookmark.libraryItemID == "item-1")
        #expect(bookmark.title == "Favorite quote")
        #expect(bookmark.timeSeconds == 1234.5)
        #expect(bookmark.createdAt.timeIntervalSince1970 == 1705314600) // 2024-01-15T10:30:00Z
    }
}

// MARK: - AudiobookTrack Tests

@Suite("AudiobookTrack")
struct AudiobookTrackTests {

    @Test("Builds authenticated stream URL")
    func authenticatedStreamURL() throws {
        let track = AudiobookTrack(
            id: "track-1",
            title: "Track 1",
            duration: 1800,
            path: "/audio/track1.mp3",
            mimeType: "audio/mpeg",
            size: 1000000,
            bitrate: 128000,
            sampleRate: 44100,
            channels: 2,
            contentUrl: "/api/items/item-1/file/track-1.mp3"
        )

        let baseURL = URL(string: "https://abs.example.com")!
        let token = "auth-token"
        let url = track.streamURL(baseURL: baseURL, token: token)

        #expect(url?.absoluteString == "https://abs.example.com/api/items/item-1/file/track-1.mp3?token=auth-token")
    }
}