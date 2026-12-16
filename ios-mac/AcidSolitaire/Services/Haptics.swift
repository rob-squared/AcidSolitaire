import UIKit

/// The light tap you feel when touching a card (iPhone only; Settings › Haptic Feedback turns it off).
@MainActor
enum Haptics {
    private static let generator = UIImpactFeedbackGenerator(style: .light)

    /// Whether this device can give haptic feedback at all (iPhones can; iPads and Macs can't).
    static var isAvailable: Bool {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        return UIDevice.current.userInterfaceIdiom == .phone
        #endif
    }

    static func cardTouched() {
        guard isAvailable, AppSettings.shared.haptics else { return }
        generator.impactOccurred(intensity: 0.5)   // low intensity
        generator.prepare()                         // keeps the next tap instant
    }
}
