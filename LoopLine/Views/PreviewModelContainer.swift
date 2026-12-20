import SwiftData

enum PreviewModelContainer {
    static func make() -> ModelContainer {
        let schema = Schema([
            Project.self,
            ProjectNote.self,
            ProjectTimeSession.self,
            ProjectFile.self,
            ProjectDrawing.self,
            AppSettings.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to create preview model container: \(error)")
        }
    }
}
