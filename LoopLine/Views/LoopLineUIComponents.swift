import SwiftData
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

enum LoopLineTheme {
    static let appBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.08, green: 0.08, blue: 0.07, alpha: 1)
            : UIColor(red: 0.97, green: 0.94, blue: 0.90, alpha: 1)
    })

    static let groupedBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.10, blue: 0.09, alpha: 1)
            : UIColor(red: 0.94, green: 0.91, blue: 0.86, alpha: 1)
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.15, green: 0.14, blue: 0.12, alpha: 1)
            : UIColor(red: 1.00, green: 0.99, blue: 0.97, alpha: 1)
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.20, green: 0.19, blue: 0.16, alpha: 1)
            : UIColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 1)
    })

    static let separator = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.33, green: 0.30, blue: 0.26, alpha: 1)
            : UIColor(red: 0.86, green: 0.82, blue: 0.76, alpha: 1)
    })

    static let subtleStroke = separator.opacity(0.72)
    static let mutedFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.18, green: 0.17, blue: 0.15, alpha: 1)
            : UIColor(red: 0.92, green: 0.89, blue: 0.83, alpha: 1)
    })
    static let progressTrack = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.28, green: 0.26, blue: 0.22, alpha: 1)
            : UIColor(red: 0.90, green: 0.87, blue: 0.81, alpha: 1)
    })
    static let progressFill = accent
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.42, green: 0.78, blue: 0.70, alpha: 1)
            : UIColor(red: 0.18, green: 0.48, blue: 0.43, alpha: 1)
    })
    static let accentSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.23, blue: 0.21, alpha: 1)
            : UIColor(red: 0.87, green: 0.94, blue: 0.92, alpha: 1)
    })
    static let primaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.94, green: 0.92, blue: 0.88, alpha: 1)
            : UIColor(red: 0.10, green: 0.10, blue: 0.09, alpha: 1)
    })
    static let secondaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.66, green: 0.62, blue: 0.56, alpha: 1)
            : UIColor(red: 0.52, green: 0.49, blue: 0.44, alpha: 1)
    })
    static let destructive = Color(.systemRed)
    static let shadow = Color.black.opacity(0.06)
    static let cornerRadius: CGFloat = 14
    static let compactCornerRadius: CGFloat = 10

    static let primaryActionBackground = accent

    static let primaryActionForeground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.04, green: 0.06, blue: 0.05, alpha: 1)
            : .white
    })

    static let readingBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.07, green: 0.08, blue: 0.07, alpha: 1)
            : UIColor(red: 0.97, green: 0.94, blue: 0.90, alpha: 1)
    })
    static let readingPanel = surface
    static let readingPrimaryText = primaryText
    static let readingSecondaryText = secondaryText
    static let readingStroke = subtleStroke
    static let readingControlFill = elevatedSurface
    static let readingStripFill = surface
    static let readingGuide = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.70, green: 0.56, blue: 0.23, alpha: 1)
            : UIColor(red: 0.98, green: 0.83, blue: 0.41, alpha: 1)
    })
    static let mediaHintBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.16, blue: 0.15, alpha: 0.92)
            : UIColor(red: 1.00, green: 0.99, blue: 0.97, alpha: 0.92)
    })

    static func badgeForeground(for sourceType: ImportSource) -> Color {
        switch sourceType {
        case .pdf:
            Color(red: 0.73, green: 0.31, blue: 0.04)
        case .image:
            accent
        case .text:
            Color(red: 0.43, green: 0.34, blue: 0.77)
        }
    }

    static func badgeBackground(for sourceType: ImportSource) -> Color {
        switch sourceType {
        case .pdf:
            Color.orange.opacity(0.13)
        case .image:
            accentSoft
        case .text:
            Color.purple.opacity(0.12)
        }
    }
}

struct LoopLinePrimaryButtonStyle: ButtonStyle {
    var isFullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(LoopLineTheme.primaryActionForeground)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .frame(minHeight: 54)
            .padding(.horizontal, 20)
            .background(LoopLineTheme.primaryActionBackground, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct LoopLineSecondaryButtonStyle: ButtonStyle {
    var tint: Color = .primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .padding(.horizontal, 16)
            .background(LoopLineTheme.surface, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous)
                    .stroke(tint.opacity(0.22), lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct LoopLineDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .padding(.horizontal, 16)
            .background(LoopLineTheme.destructive, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct LoopLineIconButtonStyle: ButtonStyle {
    var size: CGFloat = 56
    var foregroundColor: Color = .primary
    var backgroundColor: Color = LoopLineTheme.surface

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title2.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .frame(width: size, height: size)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct LoopLineSectionHeader: View {
    let title: LocalizedStringResource
    var actionTitle: LocalizedStringResource?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .textCase(.uppercase)
                .font(.caption.weight(.semibold))
                .foregroundStyle(LoopLineTheme.secondaryText)

            Spacer()

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoopLineTheme.accent)
            }
        }
    }
}

struct LoopLineSourceBadge: View {
    let sourceType: ImportSource

    var body: some View {
        Text(shortLabel)
            .font(.caption.weight(.semibold))
            .foregroundStyle(LoopLineTheme.badgeForeground(for: sourceType))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(LoopLineTheme.badgeBackground(for: sourceType), in: Capsule())
    }

    private var shortLabel: LocalizedStringResource {
        switch sourceType {
        case .pdf:
            "PDF"
        case .image:
            "Image"
        case .text:
            "Text"
        }
    }
}

struct LoopLineSourcePlaceholder: View {
    let sourceType: ImportSource
    var label: LocalizedStringResource? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.title2.weight(.medium))
                .foregroundStyle(LoopLineTheme.accent)

            Text(label ?? sourceTypeShortName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(LoopLineTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LoopLineTheme.accentSoft, in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous)
                .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
        }
    }

    private var iconName: String {
        switch sourceType {
        case .pdf:
            "doc.richtext"
        case .image:
            "photo"
        case .text:
            "text.alignleft"
        }
    }

    private var sourceTypeShortName: LocalizedStringResource {
        switch sourceType {
        case .pdf:
            "PDF"
        case .image:
            "IMG"
        case .text:
            "TEXT"
        }
    }
}

struct LoopLineProgressBar: View {
    let progress: Double?

    var body: some View {
        GeometryReader { geometry in
            let clampedProgress = min(max(progress ?? 0, 0), 1)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LoopLineTheme.progressTrack)
                Capsule()
                    .fill(LoopLineTheme.progressFill)
                    .frame(width: max(geometry.size.width * clampedProgress, clampedProgress > 0 ? 12 : 0))
            }
        }
        .frame(height: 8)
    }
}

struct LoopLineStatTile: View {
    let value: String
    let label: LocalizedStringResource

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(LoopLineTheme.primaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption)
                .foregroundStyle(LoopLineTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct LoopLineFieldLabel: View {
    let text: LocalizedStringResource

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(LoopLineTheme.secondaryText)
    }
}

struct LastCounterChangeLabel: View {
    let change: LastCounterChange

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    var body: some View {
        let statusText = LastCounterChangeFormatter.statusText(
            for: change,
            calendar: calendar,
            locale: locale
        )

        Text(statusText)
            .font(.footnote)
            .foregroundStyle(LoopLineTheme.readingSecondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(statusText)
            .accessibilityIdentifier("lastCounterChange")
    }
}

struct ResettableCounterButton: View {
    let isEnabled: Bool
    let decrease: () -> Void
    let reset: () -> Void
    @State private var didLongPress = false

    var body: some View {
        Button {
            if !didLongPress { decrease() }
        } label: {
            Image(systemName: "minus")
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5)
                .onEnded { _ in
                    didLongPress = true
                    reset()
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isPressing) { _, state, _ in state = true }
        )
        .onChange(of: isPressing) { _, _ in
            didLongPress = false
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { didLongPress = false }
        }
        .accessibilityAction(named: Text("Reset to zero"), reset)
        .disabled(!isEnabled)
    }

    @GestureState private var isPressing = false
}

struct ReadingTrackingControls: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var project: Project
    let usesLargeControls: Bool
    let usesCompactLayout: Bool
    @State private var viewModel = PDFReadingViewModel()

    var body: some View {
        Group {
            if usesCompactLayout {
                compactControls
            } else {
                standardControls
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, usesCompactLayout ? 6 : 10)
        .background(
            LoopLineTheme.readingPanel,
            in: RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LoopLineTheme.cornerRadius, style: .continuous)
                .stroke(LoopLineTheme.readingStroke, lineWidth: 1)
        }
        .onAppear {
            viewModel.restoreSelectedMetric(for: project)
            viewModel.normalizeTrackingValues(for: project, in: modelContext)
        }
    }

    private var standardControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if usesLargeControls {
                VStack(alignment: .leading, spacing: 12) {
                    metricPicker

                    HStack(spacing: 20) {
                        decreaseButton

                        metricValue
                            .frame(minWidth: 90)

                        increaseButton
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                HStack(spacing: 16) {
                    metricPicker

                    Spacer(minLength: 0)

                    decreaseButton

                    metricValue
                        .frame(minWidth: 70)

                    increaseButton
                }
            }

            if let change = project.lastCounterChange {
                LastCounterChangeLabel(change: change)
            }
        }
    }

    private var compactControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            compactTrackingActions

            if let change = project.lastCounterChange {
                LastCounterChangeLabel(change: change)
            }
        }
    }

    @ViewBuilder
    private var compactTrackingActions: some View {
        if dynamicTypeSize.isAccessibilitySize {
            verticalCompactTrackingActions
        } else {
            horizontalCompactTrackingActions
        }
    }

    private var horizontalCompactTrackingActions: some View {
        HStack(spacing: 12) {
            metricPicker
                .accessibilityIdentifier("landscapeTrackingActions")

            Spacer(minLength: 0)

            decreaseButton

            metricValue
                .frame(minWidth: 56)

            increaseButton
        }
    }

    private var verticalCompactTrackingActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                metricPicker
                    .accessibilityIdentifier("landscapeTrackingActions")

                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                decreaseButton

                Spacer(minLength: 0)

                metricValue
                    .frame(minWidth: 56)

                Spacer(minLength: 0)

                increaseButton
            }
        }
    }

    private var metricPicker: some View {
        Menu {
            ForEach(ReadingTrackingMetric.allCases) { metric in
                Button(metric.title) {
                    viewModel.selectMetric(metric, for: project, in: modelContext)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(viewModel.selectedMetric.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(LoopLineTheme.readingPrimaryText)
            .frame(minWidth: 92, alignment: .leading)
            .padding(.horizontal, 12)
            .frame(minHeight: controlSize)
            .background(
                LoopLineTheme.readingControlFill,
                in: RoundedRectangle(cornerRadius: LoopLineTheme.compactCornerRadius, style: .continuous)
            )
        }
        .accessibilityLabel("Tracking metric")
        .accessibilityValue(viewModel.selectedMetric.title)
    }

    private var decreaseButton: some View {
        ResettableCounterButton(
            isEnabled: viewModel.canDecreaseSelectedMetric(for: project),
            decrease: { viewModel.decrementSelectedMetric(for: project, in: modelContext) },
            reset: { project.resetCounter(viewModel.selectedMetric, in: modelContext) }
        )
        .buttonStyle(LoopLineIconButtonStyle(
            size: controlSize,
            foregroundColor: LoopLineTheme.readingPrimaryText,
            backgroundColor: LoopLineTheme.readingControlFill
        ))
        .disabled(!viewModel.canDecreaseSelectedMetric(for: project))
        .opacity(viewModel.canDecreaseSelectedMetric(for: project) ? 1 : 0.38)
        .accessibilityLabel("Decrease \(viewModel.selectedMetric.title)")
    }

    private var metricValue: some View {
        Text(String(viewModel.selectedMetricValue(for: project)))
            .font(metricValueFont)
            .foregroundStyle(LoopLineTheme.readingPrimaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel("\(viewModel.selectedMetric.title) \(viewModel.selectedMetricValue(for: project))")
    }

    private var increaseButton: some View {
        Button {
            viewModel.incrementSelectedMetric(for: project, in: modelContext)
        } label: {
            Image(systemName: "plus")
        }
        .buttonStyle(LoopLineIconButtonStyle(
            size: controlSize,
            foregroundColor: LoopLineTheme.primaryActionForeground,
            backgroundColor: LoopLineTheme.primaryActionBackground
        ))
        .accessibilityLabel("Increase \(viewModel.selectedMetric.title)")
        .accessibilityIdentifier("increaseTrackingMetric")
    }

    private var controlSize: CGFloat {
        if usesCompactLayout {
            return usesLargeControls ? 56 : 44
        }
        return usesLargeControls ? 70 : 48
    }

    private var metricValueFont: Font {
        if usesCompactLayout {
            return usesLargeControls
                ? .title2.weight(.bold).monospacedDigit()
                : .title3.weight(.bold).monospacedDigit()
        }
        if usesLargeControls {
            return .title.weight(.bold).monospacedDigit()
        }
        return .system(size: 34, weight: .bold).monospacedDigit()
    }
}
