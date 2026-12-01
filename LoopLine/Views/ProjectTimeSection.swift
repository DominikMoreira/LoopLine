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
            Button("End Time Tracking") {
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
                sessions: project.timeSessions
                    .filter { $0.endedAt != nil }
                    .sorted { $0.startedAt < $1.startedAt },
                saveSession: { session, startedAt, endedAt in
                    viewModel.updateProjectTimeSession(
                        session,
                        startedAt: startedAt,
                        endedAt: endedAt,
                        in: modelContext
                    )
                },
                deleteSession: { session in
                    viewModel.deleteProjectTimeSession(session, in: modelContext)
                }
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
            sessionCount: project.timeSessions.count,
            hasCompletedSessions: project.timeSessions.contains { $0.endedAt != nil },
            lastSessionDuration: viewModel.lastProjectTimeSession(
                for: project
            ).flatMap { session in
                guard let endedAt = session.endedAt else { return nil }
                return endedAt.timeIntervalSince(session.startedAt)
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
    let sessionCount: Int
    let hasCompletedSessions: Bool
    let lastSessionDuration: TimeInterval?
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
                state: state,
                totalDuration: totalDuration,
                currentSessionDuration: currentSessionDuration,
                sessionCount: sessionCount,
                lastSessionDuration: lastSessionDuration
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
        .padding(18)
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
    let state: ProjectTimeTrackingState
    let totalDuration: TimeInterval
    let currentSessionDuration: TimeInterval?
    let sessionCount: Int
    let lastSessionDuration: TimeInterval?

    var body: some View {
        VStack(spacing: 6) {
            Text(
                state == .running
                    ? ProjectTimeTextFormatter.runningString(from: totalDuration)
                    : ProjectTimeTextFormatter.compactString(from: totalDuration)
            )
            .font(.system(.largeTitle, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(LoopLineTheme.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel("Total project time")
            .accessibilityValue(
                ProjectTimeTextFormatter.compactString(from: totalDuration)
            )

            if let currentSessionDuration {
                Text(
                    "This session \(ProjectTimeTextFormatter.compactString(from: currentSessionDuration))"
                )
                .font(.subheadline)
                .foregroundStyle(LoopLineTheme.secondaryText)
                .accessibilityLabel("Current session")
                .accessibilityValue(
                    ProjectTimeTextFormatter.compactString(from: currentSessionDuration)
                )
            } else if state == .finished {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        Text("\(sessionCount) sessions")
                        Text("•")
                        Text(
                            "Last session \(ProjectTimeTextFormatter.compactString(from: lastSessionDuration ?? 0))"
                        )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(sessionCount) sessions")
                        Text(
                            "Last session \(ProjectTimeTextFormatter.compactString(from: lastSessionDuration ?? 0))"
                        )
                    }
                }
                .font(.subheadline)
                .foregroundStyle(LoopLineTheme.secondaryText)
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
            if state == .running || state == .paused {
                Button("End Time Tracking", action: endAction)
            }

            if hasCompletedSessions {
                Button("Edit Time", action: editAction)
            }

            Button("Reset Time Tracking", role: .destructive, action: resetAction)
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

    let saveSession: (ProjectTimeSession, Date, Date) -> Void
    let deleteSession: (ProjectTimeSession) -> Void

    @State private var drafts: [ProjectTimeSessionDraft]

    init(
        sessions: [ProjectTimeSession],
        saveSession: @escaping (ProjectTimeSession, Date, Date) -> Void,
        deleteSession: @escaping (ProjectTimeSession) -> Void
    ) {
        self.saveSession = saveSession
        self.deleteSession = deleteSession
        _drafts = State(
            initialValue: sessions.map(ProjectTimeSessionDraft.init(session:))
        )
    }

    private var hasValidDates: Bool {
        drafts.allSatisfy { $0.endedAt >= $0.startedAt }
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
                        for draft in drafts {
                            saveSession(
                                draft.session,
                                draft.startedAt,
                                draft.endedAt
                            )
                        }
                        dismiss()
                    }
                    .disabled(!hasValidDates)
                }
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        let sessions = offsets.map { drafts[$0].session }

        for session in sessions {
            deleteSession(session)
        }

        drafts.remove(atOffsets: offsets)

        if drafts.isEmpty {
            dismiss()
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

            if draft.endedAt < draft.startedAt {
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

private struct ProjectTimeSessionDraft: Identifiable {
    let session: ProjectTimeSession
    let id: UUID
    var startedAt: Date
    var endedAt: Date

    init(session: ProjectTimeSession) {
        self.session = session
        id = session.id
        startedAt = session.startedAt
        endedAt = session.endedAt ?? session.startedAt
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

    static func runningString(from duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .positional
        formatter.zeroFormattingBehavior = [.pad]

        return formatter.string(from: max(duration, 0))
            ?? "0:00:00"
    }
}
