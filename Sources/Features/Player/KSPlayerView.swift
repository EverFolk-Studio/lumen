import LumenCore
import AVKit
import SwiftUI
import UIKit

/// SwiftUI bridge for the KSPlayer layer owned by `LumenPlayerController`.
struct LumenPlayerSurface: UIViewRepresentable {
    let controller: LumenPlayerController

    func makeCoordinator() -> LumenPlayerController {
        controller
    }

    func makeUIView(context: Context) -> UIView {
        controller.makePlayerView()
    }

    func updateUIView(_ view: UIView, context: Context) {
        controller.updatePlayerView(view)
    }

    static func dismantleUIView(_ view: UIView, coordinator: LumenPlayerController) {
        coordinator.dismantlePlayerView()
    }
}

/// Clean AirPlay route picker that matches the OLED HUD.
struct AirPlayRoutePicker: UIViewRepresentable {
    var tint: Color = LumenTheme.Colors.accent
    var prioritizesVideoDevices: Bool = true

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = UIColor(tint)
        picker.activeTintColor = UIColor(tint)
        picker.prioritizesVideoDevices = prioritizesVideoDevices
        picker.accessibilityLabel = "AirPlay"
        return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {
        picker.tintColor = UIColor(tint)
        picker.activeTintColor = UIColor(tint)
        picker.prioritizesVideoDevices = prioritizesVideoDevices
    }
}
