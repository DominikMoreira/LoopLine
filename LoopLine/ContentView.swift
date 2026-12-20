import CloudKit
import SwiftData
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]

    @Environment(\.scenePhase) private var scenePhase
    @State private var accountStatus: CKAccountStatus?
    var isCloudSyncConfigured = false

    var body: some View {
        TabView {
            ProjectListView()
                .tabItem {
                    Label("Projects", systemImage: "folder")
                }

            SettingsView(syncMessage: syncMessage)
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
        .tint(LoopLineTheme.accent)
        .onAppear(perform: prepareAppData)
        .task(id: scenePhase) {
            guard scenePhase == .active, isCloudSyncConfigured else { return }
            await checkAccount()
            for await _ in NotificationCenter.default.notifications(named: .CKAccountChanged) {
                await checkAccount()
            }
        }
    }

    private func checkAccount() async {
        let status = try? await CKContainer(identifier: LoopLineModelContainer.cloudContainerID).accountStatus()
        guard !Task.isCancelled else { return }
        accountStatus = status ?? .couldNotDetermine
    }

    private var syncMessage: LocalizedStringResource {
        guard isCloudSyncConfigured else { return "iCloud sync is unavailable. Projects are saved on this device." }
        switch accountStatus {
        case .available:
            return "iCloud is available for project sync."
        case .noAccount:
            return "Projects are saved on this device. Sign in to iCloud and enable LoopLine in Settings to sync."
        case nil:
            return "Checking iCloud availability…"
        default:
            return "iCloud sync is unavailable. Projects are saved on this device."
        }
    }

    private func prepareAppData() {
        ensureDefaultSettings()
        ensureUITestProjectIfNeeded()
    }

    private func ensureDefaultSettings() {
        guard settings.isEmpty else { return }
        modelContext.insert(AppSettings())
        try? modelContext.save()
    }

    private func ensureUITestProjectIfNeeded() {
        guard CommandLine.arguments.contains("-uiTesting") else { return }

        do {
            let descriptor = FetchDescriptor<Project>()
            let existingProjects = try modelContext.fetch(descriptor)
            guard existingProjects.isEmpty else { return }

            let pdfURL = try makeUITestPDFURL()
            let imageURLs = try makeUITestImageURLs()
            modelContext.insert(
                Project(
                    name: "UI Test PDF Project",
                    subtitleSize: "Prepared UI test project",
                    detailMeta: "PDF",
                    sourceType: .pdf,
                    currentRow: 1,
                    repeatCurrent: 0,
                    repeatTotal: 1,
                    rows: ["Row 1: Knit all stitches."],
                    sourceFilePath: pdfURL.path
                )
            )
            modelContext.insert(
                Project(
                    name: "UI Test Image Project",
                    subtitleSize: "Prepared UI test image project",
                    detailMeta: "Images",
                    sourceType: .image,
                    currentRow: 1,
                    repeatCurrent: 0,
                    repeatTotal: 1,
                    sourceFilePath: imageURLs[0].path,
                    imageFilePaths: imageURLs.map(\.path)
                )
            )
            modelContext.insert(
                Project(
                    name: "UI Test Text Project",
                    subtitleSize: "Prepared UI test text project",
                    detailMeta: "Text",
                    sourceType: .text,
                    currentRow: 1,
                    repeatCurrent: 0,
                    repeatTotal: 1,
                    rows: [
                        "Row 1: Knit all stitches.",
                        "Row 2: Purl all stitches."
                    ],
                    sourceText: "Row 1: Knit all stitches.\nRow 2: Purl all stitches."
                )
            )
            try modelContext.save()
        } catch {
            fatalError("Failed to prepare UI test projects: \(error)")
        }
    }

    private func makeUITestPDFURL() throws -> URL {
        let pdfURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LoopLine-UITest-Pattern.pdf")
        let renderer = UIGraphicsPDFRenderer(
            bounds: CGRect(x: 0, y: 0, width: 612, height: 792)
        )
        try renderer.writePDF(to: pdfURL) { context in
            context.beginPage()

            let text = "LoopLine UI Test Pattern\n\nRow 1: Knit all stitches."
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .semibold),
                .foregroundColor: UIColor.label,
            ]
            text.draw(at: CGPoint(x: 72, y: 72), withAttributes: attributes)

            context.beginPage()
            "LoopLine UI Test Pattern\n\nRow 2: Purl all stitches."
                .draw(at: CGPoint(x: 72, y: 72), withAttributes: attributes)
        }

        return pdfURL
    }

    private func makeUITestImageURLs() throws -> [URL] {
        let imageURLs = [
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "LoopLine-UITest-Pattern-1.png"
            ),
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "LoopLine-UITest-Pattern-2.png"
            ),
        ]

        for (index, imageURL) in imageURLs.enumerated()
        where !FileManager.default.fileExists(atPath: imageURL.path) {
            let renderer = UIGraphicsImageRenderer(
                size: CGSize(width: 600, height: 900)
            )
            let image = renderer.image { context in
                UIColor.systemBackground.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 600, height: 900))

                let text = "LoopLine UI Test Image \(index + 1)"
                text.draw(
                    at: CGPoint(x: 48, y: 72),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 32, weight: .semibold),
                        .foregroundColor: UIColor.label,
                    ]
                )
            }
            guard let data = image.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            try data.write(to: imageURL)
        }

        return imageURLs
    }
}

#Preview {
    ContentView()
        .modelContainer(PreviewModelContainer.make())
}
