import Foundation
import AppKit

@MainActor
final class GitHubUpdateService: ObservableObject {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case downloading(Double)
        case installing
        case failed(String)
    }

    struct DownloadProgress {
        let totalBytes: Int64
        let downloadedBytes: Int64
        
        var fractionCompleted: Double {
            guard totalBytes > 0 else { return 0 }
            return Double(downloadedBytes) / Double(totalBytes)
        }
    }

    struct ReleaseAsset: Decodable, Equatable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    struct Release: Decodable, Identifiable, Equatable {
        let id: Int
        let tagName: String
        let name: String?
        let body: String?
        let htmlURL: URL
        let publishedAt: Date?
        let assets: [ReleaseAsset]

        enum CodingKeys: String, CodingKey {
            case id
            case tagName = "tag_name"
            case name
            case body
            case htmlURL = "html_url"
            case publishedAt = "published_at"
            case assets
        }
    }

    struct Commit: Decodable, Identifiable, Equatable {
        let sha: String
        let message: String
        let authorName: String?
        let date: Date?
        let htmlURL: URL

        var id: String { sha }
        var shortSHA: String { String(sha.prefix(7)) }

        enum CodingKeys: String, CodingKey {
            case sha
            case commit
            case htmlURL = "html_url"
        }

        enum CommitKeys: String, CodingKey {
            case message
            case author
        }

        enum AuthorKeys: String, CodingKey {
            case name
            case date
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            sha = try container.decode(String.self, forKey: .sha)
            htmlURL = try container.decode(URL.self, forKey: .htmlURL)

            let commit = try container.nestedContainer(keyedBy: CommitKeys.self, forKey: .commit)
            message = try commit.decode(String.self, forKey: .message)

            if commit.contains(.author) {
                let author = try commit.nestedContainer(keyedBy: AuthorKeys.self, forKey: .author)
                authorName = try author.decodeIfPresent(String.self, forKey: .name)
                date = try author.decodeIfPresent(Date.self, forKey: .date)
            } else {
                authorName = nil
                date = nil
            }
        }
    }

    @Published private(set) var state: LoadState = .idle
    @Published private(set) var latestRelease: Release?
    @Published private(set) var commits: [Commit] = []
    @Published private(set) var releases: [Release] = []
    @Published private(set) var lastChecked: Date?
    @Published private(set) var isUpdateAvailable = false
    @Published private(set) var showInstallConfirmation = false
    @Published private(set) var downloadProgress: DownloadProgress?
    /// Set when a background check discovers a new release, so the UI can
    /// proactively tell the writer instead of waiting to be clicked.
    @Published var pendingUpdateAnnouncement: Release?

    /// How often background checks run while the app is open.
    private static let backgroundCheckInterval: TimeInterval = 60 * 60 // 1 hour
    private var backgroundCheckTask: Task<Void, Never>?

    /// Starts a repeating background update check. Checks once shortly after
    /// launch, then every hour. Announces new releases via
    /// `pendingUpdateAnnouncement`.
    func startBackgroundChecks() {
        guard backgroundCheckTask == nil else { return }
        backgroundCheckTask = Task { [weak self] in
            // First check shortly after launch (let the UI settle).
            try? await Task.sleep(nanoseconds: 3 * NSEC_PER_SEC)
            while !Task.isCancelled {
                guard let self else { return }
                await self.performSilentCheck()
                try? await Task.sleep(nanoseconds: UInt64(Self.backgroundCheckInterval * 1_000_000_000))
            }
        }
    }

    /// Lightweight check that only fetches the latest release tag and
    /// announces it if newer than the running build. Never touches `state`
    /// so the Update Center UI isn't disturbed.
    func performSilentCheck() async {
        do {
            let release = try await fetchLatestRelease()
            latestRelease = release
            let isNewer = isNewerReleaseAvailable(currentVersion: AppInfo.displayVersion, latestTag: release?.tagName)
            isUpdateAvailable = isNewer
            lastChecked = Date()
            if isNewer, pendingUpdateAnnouncement == nil {
                pendingUpdateAnnouncement = release
            }
        } catch {
            // Silent — background failures shouldn't surface in the UI.
        }
    }

    /// Clears the announcement once the UI has shown it.
    func consumeUpdateAnnouncement() {
        pendingUpdateAnnouncement = nil
    }

    func refresh() async {
        state = .loading

        do {
            async let releaseTask = fetchLatestRelease()
            async let commitsTask = fetchRecentCommits()
            async let releasesTask = fetchReleases()

            let release = try await releaseTask
            let commitList = try await commitsTask
            let releaseList = try await releasesTask

            latestRelease = release
            commits = commitList
            releases = releaseList
            isUpdateAvailable = isNewerReleaseAvailable(currentVersion: AppInfo.displayVersion, latestTag: release?.tagName)
            lastChecked = Date()
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func checkForUpdates() async {
        do {
            let release = try await fetchLatestRelease()
            latestRelease = release
            isUpdateAvailable = isNewerReleaseAvailable(currentVersion: AppInfo.displayVersion, latestTag: release?.tagName)
            lastChecked = Date()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func checkForUpdatesAndInstall() async {
        do {
            let release = try await fetchLatestRelease()
            latestRelease = release
            isUpdateAvailable = isNewerReleaseAvailable(currentVersion: AppInfo.displayVersion, latestTag: release?.tagName)
            lastChecked = Date()

            guard let release, isUpdateAvailable else { return }
            guard let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }) else {
                state = .failed("No DMG asset was found on the latest GitHub release.")
                return
            }

            // Download with progress first
            try await downloadWithProgress(asset: asset)

            // Transition to idle after download completes, then show install confirmation
            state = .idle
            confirmInstall()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Sets the flag that makes the UI show the install confirmation alert.
    func confirmInstall() {
        showInstallConfirmation = true
    }

    /// Clears the install-confirmation flag once the UI has consumed it.
    func consumeInstallConfirmation() {
        showInstallConfirmation = false
    }

    func refreshReleasesOnly() async {
        do {
            releases = try await fetchReleases()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func fetchLatestRelease() async throws -> Release? {
        let url = URL(string: "https://api.github.com/repos/\(ReleaseNotes.repositoryOwner)/\(ReleaseNotes.repositoryName)/releases/latest")!
        let (data, response) = try await request(url: url)

        guard let httpResponse = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if httpResponse.statusCode == 404 { return nil }
        guard (200..<300).contains(httpResponse.statusCode) else { throw URLError(.badServerResponse) }

        return try decoder.decode(Release.self, from: data)
    }

    private func fetchRecentCommits() async throws -> [Commit] {
        let url = URL(string: "https://api.github.com/repos/\(ReleaseNotes.repositoryOwner)/\(ReleaseNotes.repositoryName)/commits?per_page=8")!
        let (data, response) = try await request(url: url)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decoder.decode([Commit].self, from: data)
    }

    private func fetchReleases() async throws -> [Release] {
        let url = URL(string: "https://api.github.com/repos/\(ReleaseNotes.repositoryOwner)/\(ReleaseNotes.repositoryName)/releases?per_page=12")!
        let (data, response) = try await request(url: url)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decoder.decode([Release].self, from: data)
    }

    private func request(url: URL) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("CreateIT/1.0", forHTTPHeaderField: "User-Agent")
        return try await URLSession.shared.data(for: request)
    }

    private func downloadWithProgress(asset: ReleaseAsset) async throws {
        let downloadURL = asset.browserDownloadURL

        downloadProgress = DownloadProgress(totalBytes: 0, downloadedBytes: 0)
        state = .downloading(0.0)
        // Give the delegate a reference so it can publish progress.
        DownloadProgressDelegate.weakService = self

        do {
            // Stream the download with real progress via URLSession delegate.
            // The previous `URLSession.shared.download` gave no progress at all
            // (stuck at 0.0%) and could hang on large assets.
            let (tempURL, response) = try await Task.detached(priority: .userInitiated) {
                try await Self.streamDownload(from: downloadURL)
            }.value

            guard let httpResponse = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }

            // Update progress with total bytes (download completed at this point)
            let contentLength = httpResponse.expectedContentLength
            if contentLength > 0 {
                downloadProgress = DownloadProgress(
                    totalBytes: contentLength,
                    downloadedBytes: contentLength
                )
            }
            
            // File operations - update state to indicate progress
            state = .installing  // Transition to installing state for file operations
            
            let fileManager = FileManager.default
            let downloadsDirectory = fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)

            // Stage the DMG in Downloads like normal browser/system downloads.
            try fileManager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)

            var fileName = URL(fileURLWithPath: asset.name).lastPathComponent
            if fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fileName = "CreateIT-latest.dmg"
            }
            if !fileName.lowercased().hasSuffix(".dmg") {
                fileName += ".dmg"
            }

            let targetURL = downloadsDirectory.appendingPathComponent(fileName)

            if fileManager.fileExists(atPath: targetURL.path) {
                try fileManager.removeItem(at: targetURL)
            }

            do {
                try fileManager.moveItem(at: tempURL, to: targetURL)
            } catch {
                // Fall back to copy if move fails across volumes/filesystems.
                try fileManager.copyItem(at: tempURL, to: targetURL)
                if fileManager.fileExists(atPath: tempURL.path) {
                    try? fileManager.removeItem(at: tempURL)
                }
            }
            
            // Store the downloaded DMG path for installation
            self._downloadedDMGPath = targetURL.path
            state = .idle  // Back to idle after all operations complete

        } catch {
            state = .failed(error.localizedDescription)
            throw error
        }
    }

    /// Streams a download with real progress reporting via a URLSession delegate.
    /// Runs off the main actor; publishes progress back on the main actor.
    private nonisolated static func streamDownload(from url: URL) async throws -> (URL, URLResponse) {
        let delegate = DownloadProgressDelegate()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let (tempURL, response) = try await session.download(from: url)

        // Wait briefly for the delegate to deliver final progress.
        try? await Task.sleep(nanoseconds: 100_000_000)
        return (tempURL, response)
    }

    /// URLSession delegate that forwards download progress to the service.
    private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate {
        func urlSession(_ session: URLSession,
                        downloadTask: URLSessionDownloadTask,
                        didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64,
                        totalBytesExpectedToWrite: Int64) {
            let fraction = totalBytesExpectedToWrite > 0
                ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
                : 0
            Task { @MainActor [weak self] in
                guard let self else { return }
                let service = DownloadProgressDelegate.weakService
                service?.downloadProgress = DownloadProgress(
                    totalBytes: totalBytesExpectedToWrite,
                    downloadedBytes: totalBytesWritten
                )
                service?.state = .downloading(min(fraction, 0.99))
            }
        }

        func urlSession(_ session: URLSession,
                        downloadTask: URLSessionDownloadTask,
                        didFinishDownloadingTo location: URL) {
            // Nothing to do — the async download call returns the temp URL.
        }

        /// Weak reference set by the service so the delegate can publish progress.
        @MainActor static weak var weakService: GitHubUpdateService?
    }

    func installUpdate() async {
        guard let dmgPath = downloadedDMGPath else {
            state = .failed("No downloaded DMG found")
            return
        }

        do {
            // Get the target app path
            let fileManager = FileManager.default
            let bundle = Bundle.main
            guard let appURL = bundle.bundleURL as URL? else {
                state = .failed("Could not determine app location")
                return
            }

            // Get the parent directory of the app bundle (contains the app)
            let targetDirectory = appURL.deletingLastPathComponent()

            // Create the installation script (runs in its own Terminal window)
            let installScript = updateScript(dmgPath: dmgPath, targetAppPath: appURL.path, targetDirectoryPath: targetDirectory.path)

            // Write script to temporary file
            let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("install_update.sh")
            try installScript.write(to: scriptURL, atomically: true, encoding: String.Encoding.utf8)

            // Make script executable
            var attributes = try fileManager.attributesOfItem(atPath: scriptURL.path)
            attributes[.posixPermissions] = 0o755
            try fileManager.setAttributes(attributes, ofItemAtPath: scriptURL.path)

            // Launch the installer in its OWN Terminal window so progress is visible
            // and it fully survives this app quitting. The script quits CreateIT,
            // installs the DMG, relaunches the app, and kills its own shell —
            // Terminal then shows its "Terminate?" alert, which is the behavior
            // the user prefers (update completes, one click to dismiss).
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            let scriptPath = scriptURL.path
            process.arguments = [
                "-e",
                "tell application \"Terminal\" to activate",
                "-e",
                "tell application \"Terminal\" to do script \"\(scriptPath)\"",
            ]
            try process.run()

            state = .installing
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func updateScript(dmgPath: String, targetAppPath: String, targetDirectoryPath: String) -> String {
        func shellQuote(_ value: String) -> String {
            "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }

        let dmg = shellQuote(dmgPath)
        let targetApp = shellQuote(targetAppPath)
        let targetDirectory = shellQuote(targetDirectoryPath)
        let mountPoint = shellQuote(FileManager.default.temporaryDirectory.appendingPathComponent("CreateITMount").path)

        return """
        #!/bin/zsh
        set -euo pipefail

        DMG_PATH=\(dmg)
        TARGET_APP=\(targetApp)
        TARGET_DIR=\(targetDirectory)
        MOUNT_POINT=\(mountPoint)

        echo "🔄 CreateIT Update"
        echo "=================="
        echo ""
        echo "Closing CreateIT..."

        # Ask the app to quit gracefully first.
        osascript -e 'tell application "CreateIT" to quit' 2>/dev/null || true

        # Give it up to 10 seconds, then force-kill.
        WAITED=0
        while pgrep -x CreateIT >/dev/null 2>&1; do
            sleep 1
            WAITED=$((WAITED + 1))
            if [ "$WAITED" -ge 5 ]; then
                pkill -x CreateIT 2>/dev/null || true
            fi
            if [ "$WAITED" -ge 10 ]; then
                pkill -9 -x CreateIT 2>/dev/null || true
                sleep 1
                break
            fi
        done

        echo "✅ CreateIT closed"
        echo ""
        echo "📦 Installing update..."

        # Detach ANY stale CreateITMount volumes from previous failed runs —
        # otherwise `rm -rf` hits the read-only DMG volume and `set -e` kills
        # the script ("Read-only file system" / "Resource busy"). The mount
        # point can differ per run (hdiutil appends a suffix), so scan for
        # all of them instead of just the exact path.
        #
        # NOTE: `setopt null_glob` is REQUIRED — under `set -u`, an unmatched
        # glob like /Volumes/CreateITMount* aborts the whole script with
        # "no matches found" when no stale mount exists.
        setopt null_glob
        for vol in /Volumes/CreateITMount*; do
            hdiutil detach "$vol" -force -quiet 2>/dev/null || true
        done
        hdiutil info | grep -o '/Volumes/CreateITMount[^ ]*' | sort -u | while read -r stale; do
            hdiutil detach "$stale" -force -quiet 2>/dev/null || true
        done
        # Also clear the temp mount-point directory itself (it may hold a
        # stale mount reference from a prior run).
        rm -rf "$MOUNT_POINT" 2>/dev/null || true
        mkdir -p "$MOUNT_POINT"
        # NOTE: do NOT add -noopen here — it is not a valid hdiutil flag and
        # kills the script under `set -e`. hdiutil attach does not open a
        # Finder window by default anyway.
        hdiutil attach "$DMG_PATH" -nobrowse -quiet -mountpoint "$MOUNT_POINT"

        APP_SOURCE=$(find "$MOUNT_POINT" -maxdepth 1 -name "*.app" -print -quit)
        if [ -z "$APP_SOURCE" ]; then
            echo "❌ Could not find app in DMG"
            hdiutil detach "$MOUNT_POINT" -quiet || true
            exit 1
        fi

        UPDATED_APP="$TARGET_DIR/$(basename "$APP_SOURCE")"
        TMP_APP="$TARGET_DIR/.CreateIT.tmp"
        rm -rf "$TMP_APP" 2>/dev/null || true

        # Remove the old app. If the user lacks write permission on the
        # directory (e.g. it was installed by an admin or via the .pkg),
        # retry with sudo — Terminal prompts for the password once.
        if ! rm -rf "$UPDATED_APP" 2>/dev/null; then
            echo "🔐 Need permission to replace the app — enter your password if prompted."
            sudo rm -rf "$UPDATED_APP"
        fi

        ditto "$APP_SOURCE" "$TMP_APP"
        if ! mv "$TMP_APP" "$UPDATED_APP" 2>/dev/null; then
            echo "🔐 Need permission to move the new app — enter your password if prompted."
            sudo mv "$TMP_APP" "$UPDATED_APP"
        fi
        hdiutil detach "$MOUNT_POINT" -force -quiet 2>/dev/null || true

        echo "✅ Update installed"
        echo ""
        echo "🚀 Relaunching CreateIT..."

        # Clear quarantine so Gatekeeper doesn't block the fresh copy.
        xattr -dr com.apple.quarantine "$UPDATED_APP" 2>/dev/null || true
        # If the app was replaced with sudo, ownership may be root — hand it
        # back to the current user so future updates don't need sudo again.
        if [ "$(stat -f '%Su' "$UPDATED_APP" 2>/dev/null)" = "root" ]; then
            sudo chown -R "$(whoami)" "$UPDATED_APP" 2>/dev/null || true
        fi

        open "$UPDATED_APP"
        rm -rf "$DMG_PATH" "$MOUNT_POINT"

        echo ""
        echo "✨ Done! Closing Terminal..."
        sleep 2

        # Close the Terminal window. The reliable way: find the window whose
        # tab is running THIS script (matched by the script's own filename in
        # its command) and close it. `close ... front window` alone can miss
        # when another window is frontmost; matching by command is exact.
        #
        # GOTCHA: `close w` on a tab whose shell is still alive triggers
        # Terminal's "Terminate window?" confirmation, which BLOCKS the
        # AppleScript until the user clicks — so the window never actually
        # closed on its own. Fix: kill the shell FIRST (the tab's process),
        # THEN close the window — with no running process in the tab,
        # Terminal closes it silently with no prompt.
        SCRIPT_NAME=$(basename "$0")
        SHELL_PID=$(ps -o ppid= -p $$ | tr -d ' ')
        if [ -n "$SHELL_PID" ]; then
            kill -9 "$SHELL_PID" 2>/dev/null || true
        fi
        # Give Terminal a moment to notice the shell died, then close the
        # window. `close w` on a tab with a LIVE shell pops the blocking
        # "Terminate?" confirmation; on a dead shell it closes silently.
        sleep 1
        osascript -e "tell application \"Terminal\" to repeat with w in windows" \
                  -e "  repeat with t in tabs of w" \
                  -e "    if custom command of t contains \"$SCRIPT_NAME\" then" \
                  -e "      close w" \
                  -e "      return" \
                  -e "    end if" \
                  -e "  end repeat" \
                  -e "end repeat" 2>/dev/null || true

        # Last resort: kill this script's own process so nothing is left.
        kill -9 $$ 2>/dev/null || true
        exit 0
        """
    }

    private func isNewerReleaseAvailable(currentVersion: String, latestTag: String?) -> Bool {
        guard let latestTag else { return false }
        
        // Parse versions - extract only major.minor for comparison (ignore build numbers)
        let tagVersion = latestTag.hasPrefix("v") ? String(latestTag.dropFirst()) : latestTag
        let currentAppMajorMinor = extractMajorMinor(from: currentVersion)
        let latestTagMajorMinor = extractMajorMinor(from: tagVersion)
        
        // Compare major.minor versions first (element by element)
        if currentAppMajorMinor != latestTagMajorMinor {
            return isGreaterVersion(latestTagMajorMinor, than: currentAppMajorMinor)
        }
        
        // Versions are the same, compare build numbers
        // Extract build number from app version (e.g., "v2.5-build35" -> 35)
        let currentBuild = extractBuildNumber(from: currentVersion)
        // Extract build number from tag (e.g., "v2.5-build31" -> 31, or just "v2.5" -> 0)
        let tagBuild = extractBuildNumber(from: latestTag)
        
        return tagBuild > currentBuild
    }
    
    private func isGreaterVersion(_ lhs: [Int], than rhs: [Int]) -> Bool {
        // Compare element by element
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }
    
    private func extractMajorMinor(from versionString: String) -> [Int] {
        // Extract only major.minor components (first two numbers)
        let digits = versionString.split { !$0.isNumber }.compactMap { Int($0) }
        return digits.count >= 2 ? Array(digits.prefix(2)) : digits
    }
    
    private func extractBuildNumber(from versionString: String) -> Int {
        // Look for pattern like "-buildNNN" or "bNNN" in the version string
        let components = versionString.split(separator: "-")
        for component in components {
            if component.starts(with: "build"), let buildNum = Int(String(component.dropFirst(5))) {
                return buildNum
            }
        }
        
        // Also check for 'b' followed by numbers (e.g., v2.6b3)
        if versionString.contains("b") {
            let parts = versionString.split(separator: "b")
            if parts.count > 1, let buildNum = Int(String(parts.last!)) {
                return buildNum
            }
        }
        
        return 0
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = GitHubDateParser.shared.date(from: string) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date string")
        }
        return decoder
    }

    // MARK: - Private properties for download handling
    /// Path to the DMG staged in Downloads after a successful download.
    var downloadedDMGPath: String? { _downloadedDMGPath }
    private var _downloadedDMGPath: String?

    /// Clears a previously staged DMG (e.g. when starting a fresh check).
    func clearDownloadedDMG() {
        _downloadedDMGPath = nil
    }
}

// MARK: - GitHubDateParser
private final class GitHubDateParser {
    static let shared = GitHubDateParser()

    let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    let plainFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return formatter
    }()

    func date(from string: String) -> Date? {
        fractionalFormatter.date(from: string) ?? plainFormatter.date(from: string)
    }
}
