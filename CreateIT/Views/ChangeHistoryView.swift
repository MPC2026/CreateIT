import SwiftUI

/// Shows the tracked changes for ONE project (or all projects when
/// `projectID` is nil) — local edits AND live updates pulled in from
/// collaborators — with the option to revert to any recorded snapshot,
/// lock the current state in (clears the saved change list), or just
/// clear the list.
struct ChangeHistoryView: View {
    /// When set, only this project's changes are shown and the footer
    /// actions (Clear / Lock In) apply to this project alone.
    var projectID: UUID? = nil

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var tracker: ChangeTracker
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirm = false
    @State private var showLockConfirm = false
    @State private var revertCandidate: ChangeRecord?

    /// The changes shown — filtered to one project when projectID is set.
    private var visibleChanges: [ChangeRecord] {
        guard let projectID else { return tracker.changes }
        return tracker.changes(for: projectID)
    }

    /// The project title for the header, when scoped to one project.
    private var scopedTitle: String? {
        guard let projectID,
              let template = library.template(withID: projectID) else { return nil }
        return template.displayTitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Text("Every change to your projects is recorded here — your own edits " +
                 "and live updates from collaborators. Revert to any point, or " +
                 "lock the current state in to clear the saved change list.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if visibleChanges.isEmpty {
                Spacer()
                emptyState
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(visibleChanges) { record in
                            changeRow(record)
                        }
                    }
                }
            }

            Divider()

            footer
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 420, idealHeight: 520)
        .confirmationDialog(
            "Clear the saved change list?",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Changes", role: .destructive) {
                if let projectID {
                    tracker.clearChanges(projectID: projectID)
                } else {
                    tracker.clearChanges()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The change list is emptied. Project content is NOT touched — " +
                 "the next save that differs will record a new change.")
        }
        .confirmationDialog(
            "Lock in the current state?",
            isPresented: $showLockConfirm,
            titleVisibility: .visible
        ) {
            Button("Lock In (SAFE)") {
                if let projectID {
                    tracker.lockIn(projectID: projectID)
                } else {
                    tracker.lockInAll()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current content becomes the new baseline " +
                 "and the saved change list is cleared. Nothing is lost — " +
                 "only the change history.")
        }
        .confirmationDialog(
            "Revert to this version?",
            isPresented: Binding(
                get: { revertCandidate != nil },
                set: { if !$0 { revertCandidate = nil } }
            ),
            presenting: revertCandidate
        ) { record in
            Button("Revert", role: .destructive) {
                revert(to: record)
                revertCandidate = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in
            Text("\"\(record.projectTitle)\" goes back to the state recorded " +
                 "\(record.date.formatted(date: .abbreviated, time: .shortened)). " +
                 "The current content is saved as a new change first, so you " +
                 "can revert back if needed.")
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "clock.arrow.circlepath")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Change History")
                    .font(.title2.weight(.bold))
                if let scopedTitle {
                    Text(scopedTitle)
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !visibleChanges.isEmpty {
                Text("\(visibleChanges.count) pending")
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                    .foregroundStyle(.orange)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: settings.scaled(28)))
                .foregroundStyle(.secondary)
            Text("No pending changes")
                .font(.system(size: settings.scaled(13), weight: .semibold))
            Text("Everything is locked in. New edits or collaborator updates " +
                 "will appear here automatically.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Rows

    private func changeRow(_ record: ChangeRecord) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: record.kind == .created ? "sparkles" : "pencil.circle.fill")
                .font(.system(size: settings.scaled(14)))
                .foregroundStyle(record.kind == .created ? .green : .orange)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.projectTitle)
                        .font(.system(size: settings.scaled(13), weight: .semibold))
                    if record.source == .collaborator {
                        Text("COLLABORATOR")
                            .font(.system(size: settings.scaled(8), weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.purple.opacity(0.18)))
                            .foregroundStyle(.purple)
                    }
                }
                Text(record.summary)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            Button {
                revertCandidate = record
            } label: {
                Label("Revert", systemImage: "arrow.uturn.backward")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Go back to this version")
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(visibleChanges.count) saved change\(visibleChanges.count == 1 ? "" : "s")")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)

            Spacer()

            Button("Clear Changes") {
                showClearConfirm = true
            }
            .buttonStyle(.bordered)
            .disabled(visibleChanges.isEmpty)

            Button {
                showLockConfirm = true
            } label: {
                Label("Lock In", systemImage: "lock.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(visibleChanges.isEmpty)
            .help("Lock the current state in — clears the saved change list (SAFE)")

            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
        }
    }

    // MARK: - Actions

    /// Reverts a project to a recorded snapshot. The CURRENT content is
    /// saved as a new change first so the revert itself can be undone.
    private func revert(to record: ChangeRecord) {
        // Snapshot the current state as a change before overwriting it.
        if let index = library.templates.firstIndex(where: { $0.id == record.projectID }) {
            let current = library.templates[index]
            library.changeTracker?.recordChange(for: current, source: .local)
        }

        // Apply the recorded snapshot back into the library.
        library.replaceTemplate(record.snapshot)

        // If it's the open project, load it into the wizard.
        if library.selectedTemplateID == record.projectID {
            library.open(record.snapshot, into: wizard)
        }
    }
}