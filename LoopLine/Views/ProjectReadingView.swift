import SwiftData
import SwiftUI

struct ProjectReadingView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var settings: [AppSettings]
    @Bindable var project: Project

    private var usesLargeControls: Bool {
        settings.first?.largeControls ?? true
    }

    var body: some View {
        GeometryReader { geometry in
            let usesCompactLayout = compactLayout(
                for: geometry.size,
                dynamicTypeSize: dynamicTypeSize
            )

            VStack(spacing: 0) {
                ReadingTrackingControls(
                    project: project,
                    usesLargeControls: usesLargeControls,
                    usesCompactLayout: usesCompactLayout
                )
                .padding(.horizontal, 16)
                .padding(.top, usesCompactLayout ? 6 : 12)
                .padding(.bottom, usesCompactLayout ? 6 : 10)

                sourceContent(usesCompactLayout: usesCompactLayout)
            }
        }
        .background(LoopLineTheme.readingBackground.ignoresSafeArea())
        .navigationTitle("Reading Mode")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LoopLineTheme.readingBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func compactLayout(for size: CGSize, dynamicTypeSize: DynamicTypeSize) -> Bool {
        size.height < 500
            || (size.width < 600 && size.height < 700)
            || (dynamicTypeSize.isAccessibilitySize && size.width < 700)
    }

    @ViewBuilder
    private func sourceContent(usesCompactLayout: Bool) -> some View {
        switch project.sourceType {
        case .pdf:
            PDFReadingView(project: project, usesCompactLayout: usesCompactLayout)
        case .image:
            ImageReadingView(project: project, usesCompactLayout: usesCompactLayout)
        case .text:
            ReadingModeView(project: project)
        }
    }
}
