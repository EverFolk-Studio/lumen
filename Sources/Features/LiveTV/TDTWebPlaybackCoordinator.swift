import Foundation
import LumenCore
import Observation

/// Holds the active web-only TDT playback session at the root ZStack level
/// so the underlying WKWebView stays alive when minimizing to the 112x64 mini-player.
@MainActor
@Observable
final class TDTWebPlaybackCoordinator {
    var activeChannel: TDTChannel?
    var webChannels: [TDTChannel] = []
    var isMinimized = false

    func present(channel: TDTChannel, webChannels: [TDTChannel]) {
        self.webChannels = webChannels
        self.activeChannel = channel
        self.isMinimized = false
    }

    func minimize() {
        isMinimized = true
    }

    func expand() {
        isMinimized = false
    }

    func close() {
        activeChannel = nil
        isMinimized = false
    }
}
