import Foundation
import PencilKit
import SwiftData

@MainActor
enum ProjectFileStorage {
    enum FileError: Error {
        case missingFile
    }

    static func migrateExistingFiles(in container: ModelContainer) {
        let context = ModelContext(container)
        guard let projects = try? context.fetch(FetchDescriptor<Project>()) else { return }
        for project in projects {
            do {
                let pdfReference = project.sourceType == .pdf ? project.sourceFilePath : nil
                let imageReferences = project.imageReferences
                let coverReference = project.coverImagePath
                try storeLegacyFiles(for: project, in: context)
                if context.hasChanges {
                    try context.save()
                    ProjectCleanupService.deleteDraftFiles(
                        pdfReference: pdfReference, imageReferences: imageReferences
                    )
                    if project.coverFileID != nil {
                        ImportedImageStorage.delete(storedReference: coverReference)
                    }
                }
            } catch {
                context.rollback()
            }
        }
    }

    static func storeLegacyFiles(for project: Project, in context: ModelContext) throws {
        if project.sourceFileIDs == nil {
            let files: [ProjectFile]
            switch project.sourceType {
            case .pdf:
                guard let url = ImportedPDFStorage.fileURL(for: project) else { throw FileError.missingFile }
                let file = try makeFile(from: url, for: project, in: context)
                try file.updateDrawings(PDFMarkupStorage(pdfURL: url).load())
                files = [file]
            case .image:
                files = try project.imageReferences.map { reference in
                    guard let url = ImportedImageStorage.fileURL(for: reference) else { throw FileError.missingFile }
                    let file = try makeFile(from: url, for: project, in: context)
                    let drawing = try ImageMarkupStorage(imageURL: url).load()
                    try file.updateDrawings([0: drawing])
                    return file
                }
            case .text:
                files = []
            }
            project.sourceFileIDs = files.map(\.id)
            project.sourceFilePath = nil
            project.imageFilePaths = []
        }

        if project.coverFileID == nil, let path = project.coverImagePath,
           let url = ImportedImageStorage.fileURL(for: path) {
            project.coverFileID = try makeFile(from: url, for: project, in: context).id
            project.coverImagePath = nil
        }
    }

    private static func makeFile(from url: URL, for project: Project, in context: ModelContext) throws -> ProjectFile {
        let file = ProjectFile(fileName: url.lastPathComponent, data: try Data(contentsOf: url, options: .mappedIfSafe))
        context.insert(file)
        file.project = project
        return file
    }
}

extension Project {
    var orderedSourceFiles: [ProjectFile] {
        (sourceFileIDs ?? []).compactMap { id in files?.first { $0.id == id } }
    }

    var isWaitingForSourceFiles: Bool {
        guard let sourceFileIDs else { return false }
        let available = orderedSourceFiles
        return available.count != sourceFileIDs.count || available.contains { $0.data == nil }
    }
}

extension ProjectFile {
    func readerURL() -> URL? {
        guard let data else { return nil }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LoopLineProjectFiles", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        let url = directory.appendingPathComponent(URL(fileURLWithPath: fileName).lastPathComponent)

        do {
            if !FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            }
            return url
        } catch {
            return nil
        }
    }

    var drawingRevision: [UUID: Date] {
        Dictionary(currentDrawings.values.map { ($0.id, $0.modifiedAt) }, uniquingKeysWith: max)
    }

    func loadDrawings() throws -> [Int: PKDrawing] {
        var result: [Int: PKDrawing] = [:]
        for drawing in currentDrawings.values {
            guard let data = drawing.data else { continue }
            result[drawing.pageIndex] = try PKDrawing(data: data)
        }
        return result
    }

    private var currentDrawings: [Int: ProjectDrawing] {
        Dictionary((drawings ?? []).map { ($0.pageIndex, $0) }, uniquingKeysWith: { first, second in
            if first.modifiedAt == second.modifiedAt {
                return first.id.uuidString > second.id.uuidString ? first : second
            }
            return first.modifiedAt > second.modifiedAt ? first : second
        })
    }

    func updateDrawings(_ changes: [Int: PKDrawing]) throws {
        guard let modelContext, !isDeleted else { throw ProjectFileStorage.FileError.missingFile }
        let existingDrawings = currentDrawings
        for (pageIndex, drawing) in changes {
            let data = drawing.dataRepresentation()
            if let existing = existingDrawings[pageIndex] {
                if existing.data != data {
                    existing.data = data
                    existing.modifiedAt = .now
                }
            } else if !drawing.strokes.isEmpty {
                modelContext.insert(ProjectDrawing(pageIndex: pageIndex, data: data, file: self))
            }
        }
    }
}
