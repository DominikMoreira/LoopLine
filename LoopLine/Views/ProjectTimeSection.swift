import Foundation
import SwiftData
import SwiftUI

struct ProjectTimeSection: View {
    @Environment(\.modelContext) private var modelContext

    let project: Project
    let viewModel: ProjectDetailViewModel

    @State private var isShowingEndConfirmation = false
    @State private var isShowingResetConfirmation = false
    @State private var isShowingSessionEditor = false

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            if project.timeTrackingState == .running {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    card(at: context.date)
                }
            } else {
                card(at: .now)
            }
        }
        .confirmationDialog(
            "End Time Tracking?",
            isPresented: $isShowingEndConfirmation,
            titleVisibility: .visible
        ) {
            Button("End Time Tracking", role: .destructive) {
                viewModel.finishProjectTime(for: project, in: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This ends time tracking for the entire project. The current session will be closed now, and recorded sessions can still be edited later."
            )
        }
        .confirmationDialog(
            "Reset Time Tracking?",
            isPresented: $isShowingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset Time Tracking", role: .destructive) {
                viewModel.resetProjectTime(for: project, in: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This will permanently delete all recorded time sessions for this project."
            )
        }
        .sheet(isPresented: $isShowingSessionEditor) {
            ProjectTimeSessionEditor(
                drafts: project.projectTimeSessions.compactMap { session in
                    viewModel.completedProjectTimeSessionEnd(for: session, in: project).map {
                        ProjectTimeSessionDraft(session: session, endedAt: $0)
                    }
                }.sorted { $0.startedAt < $1.startedAt },
                saveSessions: { edits, deletedSessions in
                    try viewModel.saveProjectTimeSessions(
                        edits,
                        deleting: deletedSessions,
                        for: project,
                        in: modelContext
                    )
                }
            )
        }
        .alert(item: $viewModel.projectTimeError) { error in
            Alert(
                title: Text(error.title),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    @ViewBuilder
    private func card(at date: Date) -> some View {
        ProjectTimeCard(
            state: project.timeTrackingState,
            totalDuration: viewModel.totalProjectTime(for: project, at: date),
            currentSessionDuration: viewModel.currentProjectSessionTime(
                for: project,
                at: date
            ),
            hasCompletedSessions: project.projectTimeSessions.contains {
                viewModel.completedProjectTimeSessionEnd(for: $0, in: project) != nil
            },
            startAction: {
                viewModel.startProjectTime(for: project, in: modelContext)
            },
            pauseAction: {
                viewModel.pauseProjectTime(for: project, in: modelContext)
            },
            continueAction: {
                viewModel.startProjectTime(for: project, in: modelContext)
            },
            endAction: {
                isShowingEndConfirmation = true
            },
            editAction: {
                isShowingSessionEditor = true
            },
            resetAction: {
                isShowingResetConfirmation = true
            }
        )
    }
}

private struct ProjectTimeCard: View {
    let state: ProjectTimeTrackingState
    let totalDuration: TimeInterval
    let currentSessionDuration: TimeInterval?
    let hasCompletedSessions: Bool
    let startAction: () -> Void
    let pauseAction: () -> Void
    let continueAction: () -> Void
    let endAction: () -> Void
    let editAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            ProjectTimeHeader(state: state)

            ProjectTimeValue(
                totalDuration: totalDuration,
                currentSessionDuration: currentSessionDuration
            )

            ProjectTimeActionControls(
                state: state,
                startAction: startAction,
                pauseAction: pauseAction,
                continueAction: continueAction,
                hasCompletedSessions: hasCompletedSessions,
                endAction: endAction,
                editAction: editAction,
                resetAction: resetAction
            )
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .background(
            LoopLineTheme.surface,
            in: RoundedRectangle(
                cornerRadius: LoopLineTheme.cornerRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: LoopLineTheme.cornerRadius,
                style: .continuous
            )
            .stroke(LoopLineTheme.subtleStroke, lineWidth: 1)
        }
        .animation(.easeInOut(duration: 0.2), value: state)
        .sensoryFeedback(.selection, trigger: state)
        .accessibilityElement(children: .contain)
    }
}

private struct ProjectTimeHeader: View {
    let state: ProjectTimeTrackingState

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Project Time")
                .font(.headline)
                .foregroundStyle(LoopLineTheme.primaryText)

            Spacer(minLength: 12)

            ProjectTimeStatusBadge(state: state)
        }
    }
}

private struct ProjectTimeStatusBadge: View {
    let state: ProjectTimeTrackingState

    var body: some View {
        Label(state.statusTitle, systemImage: state.statusSymbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(state.statusColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(state.statusColor.opacity(0.14), in: Capsule())
            .accessibilityLabel("Time tracking status: \(Text(state.statusTitle))")
    }
}

private struct ProjectTimeValue: View {
    let totalDuration: TimeInterval
    let currentSessionDuration: TimeInterval?

    var body: some View {
        VStack(spacing: 6) {
            Text(ProjectTimeTextFormatter.stopwatchString(from: totalDuration))
            .font(.system(.largeTitle, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(LoopLineTheme.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel("Total project time")
            .accessibilityValue(
                ProjectTimeTextFormatter.accessibilityString(from: totalDuration)
            )

            if let currentSessionDuration {
                Text(
                    "This session \(ProjectTimeTextFormatter.stopwatchString(from: currentSessionDuration))"
                )
                .font(.subheadline)
                .foregroundStyle(LoopLineTheme.secondaryText)
                .accessibilityLabel("Current session")
                .accessibilityValue(
                    ProjectTimeTextFormatter.accessibilityString(
                        from: currentSessionDuration
                    )
                )
            }
        }
    }
}

private struct ProjectTimeActionControls: View {
    let state: ProjectTimeTrackingState
    let startAction: () -> Void
    let pauseAction: () -> Void
    let continueAction: () -> Void
    let hasCompletedSessions: Bool
    let endAction: () -> Void
    let editAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            switch state {
            case .idle:
                Button("Start Time Tracking", action: startAction)
                    .buttonStyle(LoopLinePrimaryButtonStyle())
            case .running:
                Button("Pause", action: pauseAction)
                    .buttonStyle(LoopLinePrimaryButtonStyle())
            case .paused:
                Button("Continue", action: continueAction)
                    .buttonStyle(LoopLinePrimaryButtonStyle())
            case .finished:
                EmptyView()
            }

            if state != .idle {
                Spacer(minLength: 0)
                ProjectTimeMoreActions(
                    state: state,
                    hasCompletedSessions: hasCompletedSessions,
                    endAction: endAction,
                    editAction: editAction,
                    resetAction: resetAction
                )
            }
        }
        .frame(minHeight: 54)
    }
}

private struct ProjectTimeMoreActions: View {
    let state: ProjectTimeTrackingState
    let hasCompletedSessions: Bool
    let endAction: () -> Void
    let editAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        Menu {
            if hasCompletedSessions {
                Button(action: editAction) {
                    Label("Edit Time", systemImage: "pencil")
                }
            }

            if state == .running || state == .paused {
                Button(action: endAction) {
                    Label("End Time Tracking", systemImage: "stop.circle")
                }
            }

            Button(role: .destructive, action: resetAction) {
                Label("Reset Time Tracking", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .accessibilityHidden(true)
        }
        .buttonStyle(
            LoopLineIconButtonStyle(
                size: 48,
                foregroundColor: LoopLineTheme.primaryText,
                backgroundColor: LoopLineTheme.mutedFill
            )
        )
        .accessibilityLabel("More time options")
    }
}

@MainActor
private struct ProjectTimeSessionEditor: View {
    @Environment(\.dismiss) private var dismiss

    let saveSessions: ([ProjectTimeSessionEdit], [ProjectTimeSession]) throws -> Void

    @State private var drafts: [ProjectTimeSessionDraft]
    @State private var initialDrafts: [ProjectTimeSessionDraft]
    @State private var deletedSessions: [ProjectTimeSession] = []
    @State private var saveError: ProjectTimeTrackingError?
    @State private var isShowingLongSessionWarning = false

    init(
        drafts: [ProjectTimeSessionDraft],
        saveSessions: @escaping ([ProjectTimeSessionEdit], [ProjectTimeSession]) throws -> Void
    ) {
        self.saveSessions = saveSessions
        _drafts = State(initialValue: drafts)
        _initialDrafts = State(initialValue: drafts)
    }

    private var hasValidDates: Bool {
        drafts.allSatisfy { $0.endedAt > $0.startedAt }
    }

    private var hasChanges: Bool {
        drafts != initialDrafts || !deletedSessions.isEmpty
    }

    private var hasLongSession: Bool {
        drafts.contains {
            $0.endedAt.timeIntervalSince($0.startedAt) > 24 * 60 * 60
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach($drafts) { $draft in
                    ProjectTimeSessionEditorRow(draft: $draft)
                }
                .onDelete(perform: delete)
            }
            .navigationTitle("Edit Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if hasLongSession {
                            isShowingLongSessionWarning = true
                        } else {
                            save()
                        }
                    }
                    .disabled(!hasValidDates || !hasChanges)
                }
            }
        }
        .confirmationDialog(
            "Review Long Session",
            isPresented: $isShowingLongSessionWarning,
            titleVisibility: .visible
        ) {
            Button("Save Time") {
                save()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "One or more sessions are longer than 24 hours. Check the times before saving."
            )
        }
        .alert(item: $saveError) { error in
            Alert(
                title: Text(error.title),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private func delete(at offsets: IndexSet) {
        let sessions = offsets.map { drafts[$0].session }
        deletedSessions.append(contentsOf: sessions)
        drafts.remove(atOffsets: offsets)
    }

    private func save() {
        let edits = drafts.map {
            ProjectTimeSessionEdit(
                session: $0.session,
                startedAt: $0.startedAt,
                endedAt: $0.endedAt
            )
        }

        do {
            try saveSessions(edits, deletedSessions)
            dismiss()
        } catch {
            saveError = ProjectTimeTrackingError.from(error)
        }
    }
}

private struct ProjectTimeSessionEditorRow: View {
    @Binding var draft: ProjectTimeSessionDraft

    var body: some View {
        Section {
            DatePicker(
                "Start Time",
                selection: $draft.startedAt,
                displayedComponents: [.date, .hourAndMinute]
            )
            DatePicker(
                "End Time",
                selection: $draft.endedAt,
                displayedComponents: [.date, .hourAndMinute]
            )

            if draft.endedAt <= draft.startedAt {
                Label(
                    "The end time must be after the start time.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.red)
            }
        } header: {
            HStack {
                Text(draft.startedAt, format: .dateTime.day().month().year())
                Spacer()
                Text(
                    ProjectTimeTextFormatter.compactString(
                        from: draft.endedAt.timeIntervalSince(draft.startedAt)
                    )
                )
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Session")
            .accessibilityValue(
                "\(draft.startedAt.formatted(date: .abbreviated, time: .shortened)), \(ProjectTimeTextFormatter.compactString(from: draft.endedAt.timeIntervalSince(draft.startedAt)))"
            )
        }
    }
}

private struct ProjectTimeSessionDraft: Identifiable, Equatable {
    let session: ProjectTimeSession
    let id: UUID
    var startedAt: Date
    var endedAt: Date

    init(session: ProjectTimeSession, endedAt: Date) {
        self.session = session
        id = session.id
        startedAt = session.startedAt
        self.endedAt = endedAt
    }

    static func == (
        lhs: ProjectTimeSessionDraft,
        rhs: ProjectTimeSessionDraft
    ) -> Bool {
        lhs.id == rhs.id
            && lhs.startedAt == rhs.startedAt
            && lhs.endedAt == rhs.endedAt
    }
}

private extension ProjectTimeTrackingState {
    var statusTitle: LocalizedStringResource {
        switch self {
        case .idle:
            "Ready"
        case .running:
            "Running"
        case .paused:
            "Paused"
        case .finished:
            "Completed"
        }
    }

    var statusSymbol: String {
        switch self {
        case .idle:
            "clock"
        case .running:
            "play.circle.fill"
        case .paused:
            "pause.circle.fill"
        case .finished:
            "checkmark.circle.fill"
        }
    }

    var statusColor: Color {
        switch self {
        case .idle:
            LoopLineTheme.secondaryText
        case .running:
            .green
        case .paused:
            .orange
        case .finished:
            LoopLineTheme.accent
        }
    }
}

private enum ProjectTimeTextFormatter {
    static func compactString(from duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.zeroFormattingBehavior = [.dropLeading]

        return formatter.string(from: max(duration, 0))
            ?? String(localized: "0 min")
    }

    static func stopwatchString(from duration: TimeInterval) -> String {
        let totalSeconds = max(Int(duration.rounded(.down)), 0)
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60

        return "\(hours):\(String(format: "%02d", minutes)):\(String(format: "%02d", seconds))"
    }

    static func accessibilityString(from duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = [.dropLeading]

        return formatter.string(from: max(duration, 0))
            ?? String(localized: "0 seconds")
    }
}
