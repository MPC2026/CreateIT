import SwiftUI

/// A small "Refresh" button placed on editable pages (Plot, Beats, Scenes)
/// and on individual cards. Tapping it fetches the collaborator's latest
/// remote content immediately — no waiting for the 30s poll — so any
/// pending changes show up right away with their badges and Accept/Decline
/// strips.
struct CollabRefreshButton: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore

    /// Compact style for use inside cards (icon only).
    var compact: Bool = false

    var body: some View {
        Button {
            Task { await sync.refreshNow() }
        } label: {
            Group {
                if sync.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: compact ? 14 : nil, height: compact ? 14 : nil)
                } else if compact {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: settings.scaled(9)))
                } else {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.system(size: settings.scaled(10)))
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(sync.isRefreshing)
        .tint(sync.updateAvailable ? .orange : nil)
        .overlay(alignment: .topTrailing) {
            // Quiet "update waiting" dot — the background check found a
            // newer server timestamp. Pressing Refresh pulls the content.
            if sync.updateAvailable && !sync.isRefreshing {
                Circle()
                    .fill(.orange)
                    .frame(width: 8, height: 8)
                    .offset(x: 4, y: -4)
            }
        }
        .help(sync.updateAvailable
              ? "Update available — press Refresh to load the latest version"
              : "Check for collaborator changes now")
    }
}