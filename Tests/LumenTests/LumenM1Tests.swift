import Foundation
import SwiftData
import Testing
@testable import Lumen
@testable import LumenCore

@Suite("Lumen M1")
struct LumenM1Tests {
    @Test("Plex PIN decodes an unauthorised response")
    func plexPinDecoding() throws {
        let json = """
        {
          "id": 424242,
          "code": "AB12",
          "product": "Lumen",
          "trusted": false,
          "clientIdentifier": "client-fixture",
          "expiresIn": 1800,
          "createdAt": "2026-01-01T00:00:00Z",
          "expiresAt": "2026-01-01T00:30:00Z",
          "authToken": null
        }
        """

        let pin = try JSONDecoder().decode(PlexPin.self, from: Data(json.utf8))

        #expect(pin.id == 424242)
        #expect(pin.code == "AB12")
        #expect(pin.authToken == nil)
        #expect(pin.expiresIn == 1800)
    }

    @Test("Plex PIN decodes an authorised response")
    func plexPinAuthorisedDecoding() throws {
        let json = """
        {
          "id": 424242,
          "code": "AB12",
          "clientIdentifier": "client-fixture",
          "authToken": "plex-account-token"
        }
        """

        let pin = try JSONDecoder().decode(PlexPin.self, from: Data(json.utf8))

        #expect(pin.authToken == "plex-account-token")
    }

    @Test("Plex resources decode and prefer a direct local connection")
    func plexResourcesDecoding() throws {
        let json = """
        [
          {
            "name": "Everfolk Vault",
            "product": "Plex Media Server",
            "productVersion": "1.41.0",
            "platform": "Linux",
            "clientIdentifier": "server-fixture",
            "provides": "server",
            "accessToken": "server-access-token",
            "owned": true,
            "connections": [
              {
                "protocol": "https",
                "address": "198.51.100.5",
                "port": 32400,
                "uri": "https://198.51.100.5:32400",
                "local": false,
                "relay": true,
                "IPv6": false
              },
              {
                "protocol": "https",
                "address": "media.example.plex.direct",
                "port": 32400,
                "uri": "https://media.example.plex.direct:32400",
                "local": true,
                "relay": false,
                "IPv6": false
              }
            ]
          }
        ]
        """

        let resources = try JSONDecoder().decode([PlexResource].self, from: Data(json.utf8))
        let resource = try #require(resources.first)

        #expect(resource.isMediaServer)
        #expect(resource.accessToken == "server-access-token")
        #expect(resource.connections?.count == 2)
        #expect(resource.bestConnection?.uri == "https://media.example.plex.direct:32400")
        #expect(resource.bestConnection?.local == true)
    }

    @Test("Jellyfin auth result decodes")
    func jellyfinAuthDecoding() throws {
        let json = """
        {
          "User": {
            "Id": "user-fixture",
            "Name": "Ada",
            "ServerId": "jellyfin-server-fixture"
          },
          "SessionInfo": {
            "Id": "session-fixture"
          },
          "AccessToken": "jellyfin-access-token",
          "ServerId": "jellyfin-server-fixture"
        }
        """

        let result = try JSONDecoder().decode(JellyfinAuthResult.self, from: Data(json.utf8))

        #expect(result.user.id == "user-fixture")
        #expect(result.user.name == "Ada")
        #expect(result.accessToken == "jellyfin-access-token")
        #expect(result.serverId == "jellyfin-server-fixture")
    }

    @Test("Jellyfin Quick Connect state decodes")
    func jellyfinQuickConnectDecoding() throws {
        let initiateJSON = """
        {
          "Secret": "quick-secret",
          "Code": "123456",
          "Authenticated": false
        }
        """

        let pending = try JSONDecoder().decode(
            JellyfinQuickConnectState.self,
            from: Data(initiateJSON.utf8)
        )
        #expect(pending.secret == "quick-secret")
        #expect(pending.code == "123456")
        #expect(pending.isAuthenticated == false)

        let approvedJSON = """
        {
          "Secret": "quick-secret",
          "Authenticated": true
        }
        """

        let approved = try JSONDecoder().decode(
            JellyfinQuickConnectState.self,
            from: Data(approvedJSON.utf8)
        )
        #expect(approved.isAuthenticated)
    }

    @Test("Audiobookshelf login decodes a JWT and user")
    func audiobookshelfLoginDecoding() throws {
        let json = """
        {
          "user": {
            "id": "abs-user-fixture",
            "username": "ada",
            "type": "admin",
            "token": "abs-jwt-token",
            "isActive": true,
            "mediaProgress": []
          },
          "userDefaultLibraryId": "library-fixture"
        }
        """

        let response = try JSONDecoder().decode(
            AudiobookshelfLoginResponse.self,
            from: Data(json.utf8)
        )

        #expect(response.user.id == "abs-user-fixture")
        #expect(response.user.username == "ada")
        #expect(response.user.token == "abs-jwt-token")
        #expect(response.user.isActive == true)
    }

    @Test("Server URLs gain a default https scheme and lose trailing slashes")
    func serverURLNormalisation() throws {
        let jellyfin = try #require(ServerURL.normalized(" media.example:8096/ "))
        #expect(jellyfin.absoluteString == "https://media.example:8096")

        let explicitHTTP = try #require(ServerURL.normalized("http://127.0.0.1:8096/"))
        #expect(explicitHTTP.absoluteString == "http://127.0.0.1:8096")

        let secure = try #require(ServerURL.normalized("https://media.example/jellyfin/"))
        #expect(secure.absoluteString == "https://media.example/jellyfin")

        #expect(ServerURL.normalized("") == nil)
        #expect(ServerURL.normalized("ftp://media.example") == nil)
    }

    @Test("ServerConnection snapshots persist through an in-memory SwiftData store")
    @MainActor
    func serverConnectionPersistence() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: ServerConnection.self,
            configurations: configuration
        )
        let context = ModelContext(container)

        let connection = ServerConnection(
            kind: .jellyfin,
            name: "Jellyfin de casa",
            baseURLString: "https://media.example:8920",
            username: "ada",
            serverIdentifier: "jellyfin-server-fixture",
            isActive: true
        )
        context.insert(connection)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<ServerConnection>())
        let stored = try #require(fetched.first)
        let snapshot = stored.snapshot

        #expect(fetched.count == 1)
        #expect(snapshot.kind == .jellyfin)
        #expect(snapshot.name == "Jellyfin de casa")
        #expect(snapshot.username == "ada")
        #expect(snapshot.isActive)
        #expect(snapshot.serverIdentifier == "jellyfin-server-fixture")
        #expect(snapshot.hostDisplayName == "media.example:8920")
        #expect(Set([snapshot, snapshot]).count == 1)
    }
}
