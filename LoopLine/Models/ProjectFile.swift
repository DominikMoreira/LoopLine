import Foundation
import SwiftData

@Model
final class ProjectFile {
    var id: UUID = UUID()
    var fileName: String = ""
    @Attribute(.externalStorage) var data: Data?
    var project: Project?

    @Relationship(deleteRule: .cascade, inverse: \ProjectDrawing.file)
    var drawings: [ProjectDrawing]?

    init(fileName: String, data: Data) {
        self.fileName = fileName
        self.data = data
    }
}

@Model
final class ProjectDrawing {
    var id: UUID = UUID()
    var pageIndex: Int = 0
    var modifiedAt: Date = Date()
    @Attribute(.externalStorage) var data: Data?
    var file: ProjectFile?

    init(pageIndex: Int, data: Data, file: ProjectFile) {
        self.pageIndex = pageIndex
        self.data = data
        self.file = file
    }
}
