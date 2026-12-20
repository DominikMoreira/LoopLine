#if DEBUG
import CoreData
#endif
import SwiftData
import SwiftUI

@main
struct LoopLineApp: App {
    private let persistence = LoopLineModelContainer.make()

    var body: some Scene {
        WindowGroup {
            ContentView(isCloudSyncConfigured: persistence.isCloudSyncConfigured)
        }
        .modelContainer(persistence.container)
    }
}

@MainActor
enum LoopLineModelContainer {
    static let cloudContainerID = "iCloud.com.DominikMoreira.LoopLine"
    static let projectSchema = Schema([
        Project.self, ProjectNote.self, ProjectTimeSession.self,
        ProjectFile.self, ProjectDrawing.self
    ])
    static let schema = Schema([
        Project.self, ProjectNote.self, ProjectTimeSession.self,
        ProjectFile.self, ProjectDrawing.self, AppSettings.self
    ])

    static func make() -> (container: ModelContainer, isCloudSyncConfigured: Bool) {
        do {
            if CommandLine.arguments.contains("-uiTesting") || NSClassFromString("XCTestCase") != nil {
                let configuration = ModelConfiguration(
                    schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
                )
                return (try ModelContainer(for: schema, configurations: configuration), false)
            }

            #if DEBUG
            if CommandLine.arguments.contains("-initializeCloudKitSchema") {
                try initializeDevelopmentSchema()
            }
            #endif

            let localProjects = ModelConfiguration(schema: projectSchema, cloudKitDatabase: .none)
            let localSettings = ModelConfiguration(
                "Settings", schema: Schema([AppSettings.self]), cloudKitDatabase: .none
            )
            try migrateSettings(from: localProjects.url, to: localSettings)

            let cloudProjects = ModelConfiguration(
                schema: projectSchema, url: localProjects.url,
                cloudKitDatabase: .private(cloudContainerID)
            )
            if let container = try? ModelContainer(
                for: schema, configurations: cloudProjects, localSettings
            ) {
                ProjectFileStorage.migrateExistingFiles(in: container)
                return (container, true)
            }

            let container = try ModelContainer(for: schema, configurations: localProjects, localSettings)
            ProjectFileStorage.migrateExistingFiles(in: container)
            return (container, false)
        } catch {
            fatalError("Failed to open LoopLine's local database: \(error)")
        }
    }

    static func migrateSettings(from url: URL, to configuration: ModelConfiguration) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }

        let settingsSchema = Schema([AppSettings.self])
        let newContainer = try ModelContainer(for: settingsSchema, configurations: configuration)
        guard try newContainer.mainContext.fetchCount(FetchDescriptor<AppSettings>()) == 0 else { return }

        let previous = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: previous)
        guard let settings = try oldContainer.mainContext.fetch(FetchDescriptor<AppSettings>()).first
        else { return }

        newContainer.mainContext.insert(
            AppSettings(largeControls: settings.largeControls, guideOpacity: settings.guideOpacity)
        )
        try newContainer.mainContext.save()
    }

    #if DEBUG
    private static func initializeDevelopmentSchema() throws {
        guard #available(iOS 26, *) else {
            throw CocoaError(.featureUnsupported)
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        try autoreleasepool {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: projectSchema) else {
                throw CocoaError(.persistentStoreInvalidType)
            }
            let description = NSPersistentStoreDescription(url: directory.appendingPathComponent("Schema.sqlite"))
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudContainerID)
            description.shouldAddStoreAsynchronously = false
            let container = NSPersistentCloudKitContainer(name: "LoopLine", managedObjectModel: model)
            container.persistentStoreDescriptions = [description]
            var loadError: Error?
            container.loadPersistentStores { _, error in
                loadError = error
            }
            if let loadError { throw loadError }
            try container.initializeCloudKitSchema()
            for store in container.persistentStoreCoordinator.persistentStores {
                try container.persistentStoreCoordinator.remove(store)
            }
        }
    }
    #endif
}
