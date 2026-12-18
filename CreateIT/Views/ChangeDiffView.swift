import SwiftUI

/// Shows a collaborator's changes side-by-side with the local copy:
/// old content struck through in red, new content in green. Used when a
/// project has remote changes ("red light") so the writer can see exactly
/// what a collaborator changed before accepting or reverting.
struct ChangeDiffView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    /// The remote project to diff against the local copy.
    let remote: APIProject

    @State private var local: SavedTemplate?
    @State private var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if let local {
                diffBody(local: local)
            } else {
                Spacer()
                ProgressView("Loading local copy…")
                Spacer()
            }

            Divider()
            footer
        }
        .padding(20)
        .frame(minWidth: 620, idealWidth: 720, minHeight: 460, idealHeight: 560)
        .task { await load() }
    }

    private var header: some View {
        HStack {
            Image(systemName: "arrow.left.arrow.right")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Collaborator Changes")
                    .font(.title2.weight(.bold))
                Text(remote.title)
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func diffBody(local: SavedTemplate) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Title
                if remote.title != local.projectTitle {
                    diffRow(label: "Title",
                            old: local.projectTitle,
                            new: remote.title)
                }
                // Logline
                if (remote.logline ?? "") != local.logline {
                    diffRow(label: "Logline",
                            old: local.logline,
                            new: remote.logline ?? "")
                }
                // Plot
                if (remote.plot ?? "") != local.plot {
                    diffRow(label: "Plot",
                            old: local.plot,
                            new: remote.plot ?? "")
                }
                // Genres
                let remoteGenres = remote.genres ?? []
                if remoteGenres != local.selectedGenres {
                    diffRow(label: "Genres",
                            old: local.selectedGenres.joined(separator: ", "),
                            new: remoteGenres.joined(separator: ", "))
                }
                // Beats
                diffBeats(local: local)

                if noDifferences {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text("No content differences — metadata only.")
                            .font(.system(size: settings.scaled(11)))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var noDifferences: Bool {
        remote.title == local?.projectTitle
            && (remote.logline ?? "") == local?.logline
            && (remote.plot ?? "") == local?.plot
            && (remote.genres ?? []) == local?.selectedGenres
    }

    @ViewBuilder
    private func diffBeats(local: SavedTemplate) -> some View {
        // Compare beat entries by key. Show added/changed/removed beats.
        let remoteEntries = remoteBeatEntries()
        let localEntries = local.entries

        let allKeys = Set(remoteEntries.keys).union(localEntries.keys).sorted()
        let changedKeys = allKeys.filter { remoteEntries[$0] != localEntries[$0] }

        if !changedKeys.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Beats (\(changedKeys.count) changed)")
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                ForEach(changedKeys, id: \.self) { key in
                    diffRow(label: key,
                            old: localEntries[key] ?? "(new)",
                            new: remoteEntries[key] ?? "(removed)")
                }
            }
        }
    }

    /// One old-vs-new row: old struck through in red, new in green.
    private func diffRow(label: String, old: String, new: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: settings.scaled(10), weight: .bold))
                .foregroundStyle(.secondary)

            if !old.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.red)
                        .padding(.top, 3)
                    Text(old)
                        .font(.system(size: settings.scaled(11)))
                        .strikethrough(color: .red)
                        .foregroundStyle(.red.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.green)
                    .padding(.top, 3)
                Text(new.isEmpty ? "(empty)" : new)
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Keep Mine") {
                // Mark as seen without pulling — reset the last-pulled time
                // so the notification clears.
                if let localID = sync.localID(forRemote: remote.id) {
                    sync.markSeen(localID: localID)
                }
                dismiss()
            }
            .buttonStyle(.bordered)

            Spacer()

            Button {
                Task {
                    await sync.pull(remoteID: remote.id)
                    dismiss()
                }
            } label: {
                Label("Confirm", systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading)
        }
    }

    private func load() async {
        isLoading = true
        // Find the local project linked to this remote id.
        if let localID = sync.localID(forRemote: remote.id) {
            local = library.template(withID: localID)
        }
        isLoading = false
    }

    /// Extracts the beat entries (key → text) from the remote payload blob.
    /// The payload shape is { template: { entries: { key: text } }, entities: [...] }.
    private func remoteBeatEntries() -> [String: String] {
        guard let template = remote.payload?["template"]?.objectValue,
              let entries = template["entries"]?.objectValue else { return [:] }
        var result: [String: String] = [:]
        for (key, value) in entries {
            if case .string(let text) = value { result[key] = text }
        }
        return result
    }
}