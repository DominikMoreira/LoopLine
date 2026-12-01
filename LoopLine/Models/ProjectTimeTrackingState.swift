import Foundation

enum ProjectTimeTrackingState: String, Codable {
    case idle
    case running
    case paused
    case finished
}
