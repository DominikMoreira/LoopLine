import SwiftData
import SwiftUI

struct ImageReadingView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var project: Project
    let usesCompactLayout: Bool
    private let viewModel = ImageReadingViewModel()
    @State private var isMarkupActive = false
    @State private var markupError: MarkupError?

    var body: some View {
        let imageReferences = viewModel.imageReferences(for: project)
        Group {
            if !imageReferences.isEmpty {
                ZoomableImagePagesView(
                    imageReferences: imageReferences,
                    isMarkupActive: isMarkupActive,
                    onMarkupError: { message in markupError = MarkupError(message: message) },
                    readingPosition: viewModel.restoreReadingPosition(for: project),
                    onReadingPositionChanged: { position in
                        viewModel.saveReadingPosition(position, for: project, in: modelContext)
                    }
                )
                .overlay(alignment: .bottomLeading) {
                    if !usesCompactLayout {
                        Label(isMarkupActive ? String(localized: "Choose a tool from the palette, then draw with finger or Apple Pencil") : String(localized: "Pinch to zoom - drag to pan"), systemImage: isMarkupActive ? "pencil.tip.crop.circle.fill" : "arrow.up.left.and.arrow.down.right")
                            .font(.caption.monospaced())
                            .foregroundStyle(LoopLineTheme.readingSecondaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(LoopLineTheme.mediaHintBackground, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
                            .padding(18)
                            .accessibilityIdentifier("mediaReadingHint")
                    }
                }
                    .accessibilityIdentifier("imageReadingMode")
            } else {
                ContentUnavailableView(
                    "Image Unavailable",
                    systemImage: "photo",
                    description: Text("The imported images could not be found.")
                )
                .foregroundStyle(LoopLineTheme.primaryText, LoopLineTheme.accent, LoopLineTheme.secondaryText)
            }
        }
        .toolbar {
            Button {
                isMarkupActive.toggle()
            } label: {
                Label("Markup", systemImage: isMarkupActive ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
            }
            .accessibilityLabel(isMarkupActive ? "Turn Markup Off" : "Turn Markup On")
        }
        .alert(item: $markupError) { error in
            Alert(title: Text("Markup"), message: Text(error.message), dismissButton: .default(Text("OK")))
        }
    }
}

#Preview("Image Missing") {
    NavigationStack {
        ImageReadingView(project: Project(
            name: "Image Pattern",
            sourceType: .image,
            sourceFilePath: "/missing/pattern.jpg"
        ), usesCompactLayout: false)
    }
}
