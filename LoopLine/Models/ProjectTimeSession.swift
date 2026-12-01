import Foundation
import SwiftData

@Model
final class ProjectTimeSession {
    var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var project: Project?

    init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date? = nil,
        project: Project? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.project = project
    }
}
