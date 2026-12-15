import Foundation
import Observation

public enum WatchPartyAction: String, Codable, Sendable {
    case play
    case pause
    case seek
}

public struct WatchPartySyncEvent: Sendable {
    public let action: WatchPartyAction
    public let positionSeconds: TimeInterval
    public let isPlaying: Bool
    public let sender: String?
}

@MainActor
@Observable
public final class WatchPartySession {
    public static let shared = WatchPartySession()

    private static let serverURLDefaultsKey = "lumen.watchparty.serverURL"
    private static let displayNameDefaultsKey = "lumen.watchparty.displayName"

    public var serverURLString: String {
        didSet {
            UserDefaults.standard.set(serverURLString, forKey: Self.serverURLDefaultsKey)
        }
    }

    public var displayName: String {
        didSet {
            UserDefaults.standard.set(displayName, forKey: Self.displayNameDefaultsKey)
        }
    }

    public private(set) var roomCode: String?
    public private(set) var participants: [String] = []
    public private(set) var isConnected = false
    public private(set) var isConnecting = false
    public private(set) var lastStatus: String?
    public var errorMessage: String?

    @ObservationIgnored public var onRemoteSync: (@MainActor (WatchPartySyncEvent) -> Void)?
    @ObservationIgnored private var webSocketTask: URLSessionWebSocketTask?
    @ObservationIgnored private var receiveTask: Task<Void, Never>?

    public init() {
        self.serverURLString = UserDefaults.standard.string(forKey: Self.serverURLDefaultsKey) ?? ""
        self.displayName = UserDefaults.standard.string(forKey: Self.displayNameDefaultsKey) ?? ""
    }

    public static func generateRoomCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let suffix = (0..<6).compactMap { _ in chars.randomElement() }
        return String(suffix)
    }

    public func join(code: String, mediaKey: String, title: String) {
        let normalizedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalizedCode.isEmpty else {
            errorMessage = "Introduce un código de sala válido."
            return
        }
        guard let wsURL = normalizedWebSocketURL() else {
            errorMessage = "Configura una URL válida para el servidor Watch Party (ej. wss://party.tudominio.com)."
            return
        }

        leave()
        errorMessage = nil
        isConnecting = true
        roomCode = normalizedCode

        let task = URLSession.shared.webSocketTask(with: wsURL)
        webSocketTask = task
        task.resume()

        let joinName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Invitado"
            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        let payload = JoinPayload(
            type: "join",
            room: normalizedCode,
            name: joinName,
            mediaKey: mediaKey,
            title: title
        )
        sendJSON(payload, on: task)
        startReceiveLoop(on: task)
    }

    public func sendSync(action: WatchPartyAction, positionSeconds: TimeInterval) {
        guard isConnected, let task = webSocketTask else { return }
        let payload = SyncPayload(
            type: "sync",
            action: action.rawValue,
            positionSeconds: max(0, positionSeconds)
        )
        sendJSON(payload, on: task)
    }

    public func leave() {
        receiveTask?.cancel()
        receiveTask = nil
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        roomCode = nil
        participants = []
        isConnected = false
        isConnecting = false
        lastStatus = nil
    }

    // MARK: - Private

    private func normalizedWebSocketURL() -> URL? {
        var raw = serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if raw.hasPrefix("https://") {
            raw = "wss://" + raw.dropFirst("https://".count)
        } else if raw.hasPrefix("http://") {
            raw = "ws://" + raw.dropFirst("http://".count)
        } else if !raw.hasPrefix("wss://") && !raw.hasPrefix("ws://") {
            raw = "wss://" + raw
        }
        return URL(string: raw)
    }

    private func sendJSON<T: Encodable>(_ value: T, on task: URLSessionWebSocketTask) {
        guard let data = try? JSONEncoder().encode(value),
              let text = String(data: data, encoding: .utf8) else {
            return
        }
        Task {
            try? await task.send(.string(text))
        }
    }

    private func startReceiveLoop(on task: URLSessionWebSocketTask) {
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard let self else { return }
                    self.isConnecting = false
                    self.isConnected = true
                    self.handleMessage(message)
                } catch {
                    guard let self, !Task.isCancelled else { return }
                    self.isConnecting = false
                    self.isConnected = false
                    self.errorMessage = "Desconectado de la sala: \(error.localizedDescription)"
                    return
                }
            }
        }
    }

    private func handleMessage(_ message: URLSessionWebSocketTask.Message) {
        let data: Data?
        switch message {
        case .string(let text):
            data = text.data(using: .utf8)
        case .data(let raw):
            data = raw
        @unknown default:
            data = nil
        }
        guard let data,
              let incoming = try? JSONDecoder().decode(IncomingMessage.self, from: data) else {
            return
        }

        switch incoming.type {
        case "state":
            if let list = incoming.participants {
                participants = list
            }
            let pos = incoming.positionSeconds ?? 0
            let playing = incoming.isPlaying ?? false
            lastStatus = "En sala \(incoming.room ?? roomCode ?? "")"
            onRemoteSync?(
                WatchPartySyncEvent(
                    action: playing ? .play : .pause,
                    positionSeconds: pos,
                    isPlaying: playing,
                    sender: nil
                )
            )
        case "participants":
            if let list = incoming.participants {
                participants = list
            }
        case "sync":
            guard let actionRaw = incoming.action,
                  let action = WatchPartyAction(rawValue: actionRaw) else {
                return
            }
            let pos = incoming.positionSeconds ?? 0
            let playing = incoming.isPlaying ?? (action == .play)
            if let sender = incoming.sender {
                lastStatus = "\(sender): \(actionLabel(action))"
            }
            onRemoteSync?(
                WatchPartySyncEvent(
                    action: action,
                    positionSeconds: pos,
                    isPlaying: playing,
                    sender: incoming.sender
                )
            )
        default:
            break
        }
    }

    private func actionLabel(_ action: WatchPartyAction) -> String {
        switch action {
        case .play: return "reproduciendo"
        case .pause: return "en pausa"
        case .seek: return "saltó de posición"
        }
    }
}

private struct JoinPayload: Encodable {
    let type: String
    let room: String
    let name: String
    let mediaKey: String
    let title: String
}

private struct SyncPayload: Encodable {
    let type: String
    let action: String
    let positionSeconds: Double
}

private struct IncomingMessage: Decodable {
    let type: String
    let room: String?
    let action: String?
    let positionSeconds: Double?
    let isPlaying: Bool?
    let participants: [String]?
    let sender: String?
}
