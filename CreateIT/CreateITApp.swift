import SwiftUI
import AppKit

@main
struct CreateITApp: App {
    @StateObject private var wizard = WizardState()
    @StateObject private var ai = AIAssistant()
    @StateObject private var updates = GitHubUpdateService()
    @StateObject private var templateLibrary = TemplateLibraryStore()
    @StateObject private var appSettings = AppSettings()

    // Track unsaved changes for window close interception.
    @State private var showUnsavedChangesAlert = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(wizard)
                .environmentObject(ai)
                .environmentObject(updates)
                .environmentObject(templateLibrary)
                .environmentObject(appSettings)
                .sheet(isPresented: $showUnsavedChangesAlert) {
                    UnsavedChangesSheet(isPresented: $showUnsavedChangesAlert)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    if wizard.hasUnsavedChanges {
                        // Prevent termination and show alert.
                        DispatchQueue.main.async {
                            showUnsavedChangesAlert = true
                        }
                    }
                }
                .task {
                    // Proactively check for updates in the background so the
                    // writer is told when a new release exists.
                    updates.startBackgroundChecks()
                }
        }
        .defaultSize(width: 860, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Script") { templateLibrary.startNewDraft(with: wizard) }
                    .keyboardShortcut("n", modifiers: [.command])
            }
        }
    }
}

/// AppDelegate to intercept window close events.
class AppDelegate: NSObject, NSApplicationDelegate {
    var onWindowClose: (() -> Bool)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let handler = onWindowClose, !handler() {
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}
