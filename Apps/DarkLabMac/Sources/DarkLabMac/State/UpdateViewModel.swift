import DarkLabRelease
import Foundation
import Observation

@MainActor
@Observable
public final class UpdateViewModel {
    public var availableRelease: ReleaseInfo?
    public var showUpdateSheet = false
    public var isChecking = false
    public var isDownloading = false
    public var statusMessage: String?

    private let skippedKey = "darklab.v2.skippedUpdateVersion"

    public init() {}

    public var currentVersion: String {
        if let bundleVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return bundleVer
        }
        return "2.0.0"
    }

    public func checkOnStartup() async {
        await check(manual: false)
    }

    public func checkManually() async {
        await check(manual: true)
    }

    private func check(manual: Bool) async {
        isChecking = true
        defer { isChecking = false }
        do {
            let latest = try await UpdateChecker.fetchLatest()
            let skipped = manual ? "" : (UserDefaults.standard.string(forKey: skippedKey) ?? "")
            if UpdateChecker.shouldOfferUpdate(current: currentVersion, latest: latest, skipped: skipped) {
                availableRelease = latest
                showUpdateSheet = true
                statusMessage = "DarkLab \(latest.version) is available"
            } else if manual {
                statusMessage = "You are up to date (DarkLab \(currentVersion))."
            }
        } catch {
            if manual {
                statusMessage = "Update check failed: \(error.localizedDescription)"
            }
        }
    }

    public func skipCurrentOffer() {
        if let ver = availableRelease?.version {
            UserDefaults.standard.set(ver, forKey: skippedKey)
        }
        showUpdateSheet = false
    }

    public func downloadAndInstall() async {
        guard let release = availableRelease else { return }
        isDownloading = true
        statusMessage = "Downloading DarkLab \(release.version)…"
        do {
            let dmgURL = try await UpdateDownloader.downloadDMG(from: release.dmgURL)
            try UpdateApplier.installAndRelaunch(dmgURL: dmgURL)
            statusMessage = "Installing update and relaunching…"
            try? await Task.sleep(for: .milliseconds(300))
            exit(0)
        } catch {
            statusMessage = "Update install failed: \(error.localizedDescription)"
            isDownloading = false
        }
    }
}
