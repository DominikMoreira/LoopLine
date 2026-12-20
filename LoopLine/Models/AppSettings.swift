import Foundation
import SwiftData

@Model
final class AppSettings {
    var largeControls: Bool = false
    var guideOpacity: Double = 0.35

    init(
        largeControls: Bool = false,
        guideOpacity: Double = 0.35
    ) {
        self.largeControls = largeControls
        self.guideOpacity = guideOpacity
    }
}
