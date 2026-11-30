//
//  SystemStore.swift
//  ContainerManager
//

import AppKit
import ContainerAPIClient
import ContainerPersistence
import ContainerPlugin
import Foundation
import Observation
import struct Containerization.SystemPlatform

/// Tracks whether the `container` system services are installed, up to date, running,
/// and provisioned with a base Linux environment. All other stores gate on this.
@Observable
final class SystemStore {
    static let apiServerLabel = "com.apple.container.apiserver"

    private(set) var status: DaemonStatus = .unknown
    private(set) var health: SystemHealth?
    /// Streamed output from `system start` / repair.
    private(set) var actionOutput: [String] = []
    /// What an install, update or uninstall is doing right now; nil when none is running.
    /// The interface shows it in a progress panel.
    private(set) var installProgress: InstallProgress?
    var lastError: PresentedError?
    /// A pending update message for the interface to present. The store decides what
    /// there is to say and what can be done about it; the view decides how it looks.
    var updateSummary: UpdateSummary?
    /// Starts what was running before ContainerManager stopped the services. Set by the
    /// app, which owns the stores that know how to start each kind of thing.
    var resumeWorkload: ((RunningWorkload) async -> Void)?
    /// What was running at the last stop, waiting for the services to come back. Kept in
    /// memory only: after a relaunch, starting things from long ago would be a surprise.
    private var pendingWorkload: RunningWorkload?

    /// Latest container release available on GitHub when it's newer than the installed
    /// CLI; nil when up to date or unknown. Drives the passive "update available" badge.
    private(set) var availableUpdate: String?
    /// Latest ContainerManager release when newer than the running app; nil otherwise.
    private(set) var availableAppUpdate: String?
    /// Set when `availableAppUpdate` came from GitHub because the Sparkle feed couldn't
    /// be read. Sparkle can't install it then, so updating opens the release page instead.
    private(set) var appUpdateNeedsDownload = false

    /// Whether the privileged helper is registered and allowed. Re-read on every refresh,
    /// since the user approves it in System Settings, outside the app.
    private(set) var helperStatus: PrivilegedHelper.Status = PrivilegedHelper.status

    private var cachedCLIVersion: String?
    private var didAutoCheckThisLaunch = false

    /// container was installed from Apple's package, so it can be updated and removed
    /// through the helper — unlike a Homebrew install, which has no receipt.
    var isInstalledFromPackage: Bool {
        FileManager.default.fileExists(atPath: "/var/db/receipts/\(UninstallPlan.packageIdentifier).plist")
    }

    /// Installed container version for display, from live services or the last CLI probe.
    var installedContainerVersion: String? {
        if let health { return displayVersion(health.apiServerVersion) }
        if let cachedCLIVersion { return displayVersion(cachedCLIVersion) }
        return nil
    }

    /// Fully ready to manage containers (running + base environment present).
    var isReady: Bool { status == .running }

    var isOutdated: Bool {
        if case .outdated = status { return true }
        return false
    }

    /// True when the running services are at least `version`, for features newer than
    /// the minimum. False while the services' version isn't known.
    func serviceSupports(_ version: (Int, Int, Int)) -> Bool {
        guard let health else { return false }
        return ContainerVersion.atLeast(version, health.apiServerVersion)
    }

    func refresh() async {
        helperStatus = PrivilegedHelper.status
        switch status {
        case .starting, .stopping, .installing: return
        default: break
        }

        guard CLIRunner.isInstalled else {
            status = .notInstalled
            health = nil
            return
        }

        // Since container 1.6 this runs `launchctl print`, which needs the launchd domain
        // in front of the label; a bare label is a usage error. As `container system
        // status` does, an unanswerable probe falls through to the health ping, whose
        // answer is the one that counts. Treating the error as "not registered" showed
        // running services as stopped, and Start couldn't change that.
        let label = Self.apiServerLabel
        let registered = await Task.detached {
            guard let domain = try? ServiceManager.getDomainString() else { return true }
            return (try? ServiceManager.isRegistered(fullServiceLabel: "\(domain)/\(label)")) ?? true
        }.value

        if registered, let health = try? await ClientHealthCheck.ping(timeout: .seconds(3)) {
            CLIPathResolver.observe(health: health)
            ContainerPaths.observe(health: health)
            self.health = health
            guard ContainerVersion.meetsMinimum(health.apiServerVersion) else {
                status = .outdated(displayVersion(health.apiServerVersion))
                return
            }
            status = await baseEnvironmentReady() ? .running : .baseEnvMissing
            if status == .running { resumePendingWorkload() }
            return
        }

        health = nil
        if let version = await cliVersion(), !ContainerVersion.meetsMinimum(version) {
            status = .outdated(displayVersion(version))
            return
        }
        status = .stopped
    }

    // MARK: Actions

    func start() async {
        guard status == .stopped || status == .unknown else { return }
        await performStart(stopFirst: false)
    }

    /// Re-runs `system start` (after a stop) to install a missing kernel / base filesystem.
    func repair() async {
        guard status == .baseEnvMissing else { return }
        await performStart(stopFirst: true)
    }

    func stop() async {
        guard status == .running || status == .baseEnvMissing else { return }
        status = .stopping
        let workload = await workloadToResume()
        do {
            let result = try await CLIRunner.run(["system", "stop"])
            if result.exitCode != 0 {
                lastError = PresentedError(title: "Failed to stop container services", message: result.output)
            }
        } catch {
            lastError = PresentedError(title: "Failed to stop container services", error: error)
        }
        pendingWorkload = workload
        status = .unknown
        health = nil
        await refresh()
    }

    /// Stops the services and starts them again.
    ///
    /// The update flow does this implicitly; this is the explicit version, for when
    /// something only read at startup has changed — the service reads its config file
    /// once, so a DNS domain set afterwards does nothing until it comes back up.
    func restart() async {
        guard status == .running || status == .baseEnvMissing else { return }
        status = .stopping
        let workload = await workloadToResume()
        _ = try? await CLIRunner.run(["system", "stop"])
        pendingWorkload = workload
        health = nil
        await performStart(stopFirst: false)
    }

    /// Downloads and launches the official installer, then waits for the CLI to appear.
    func install() async {
        guard status == .notInstalled || isOutdated else { return }
        installProgress = InstallProgress(title: "Installing container", step: "")
        await performInstall()
        installProgress = nil
    }

    /// Fetches and installs the latest release, reporting each step in `installProgress`,
    /// which the caller sets up and clears.
    private func performInstall() async {
        status = .installing
        actionOutput = []
        installProgress?.step = "Finding the latest release…"
        do {
            let release = try await ContainerInstaller.latestRelease()
            let version = displayVersion(release.version)
            installProgress?.step = "Downloading container \(version)…"
            installProgress?.fraction = 0
            let pkg = try await ContainerInstaller.download(release) { [weak self] fraction in
                Task { @MainActor in
                    // A late report mustn't turn the next step back into a download.
                    if self?.installProgress?.fraction != nil { self?.installProgress?.fraction = fraction }
                }
            }
            installProgress?.fraction = nil
            if PrivilegedHelper.status == .enabled {
                installProgress?.step = "Installing container \(version)…"
                defer { try? FileManager.default.removeItem(at: pkg) }
                _ = try await PrivilegedHelper.installPackage(at: pkg)
                cachedCLIVersion = nil
            } else {
                installProgress?.step = "Finish installing container \(version) in the Installer window."
                ContainerInstaller.launchInstaller(pkg: pkg)

                // Wait (bounded) for the user to finish in Installer.app. On an update the old
                // version already meets the minimum, so wait for the release being installed.
                cachedCLIVersion = nil
                for _ in 0..<120 {
                    try? await Task.sleep(for: .seconds(3))
                    cachedCLIVersion = nil
                    if CLIRunner.isInstalled, let v = await cliVersion(), ContainerVersion.meetsMinimum(v),
                       !ContainerVersion.isUpdate(latest: release.version, over: v) {
                        break
                    }
                }
            }
        } catch is CancellationError {
            // The user dismissed the administrator prompt.
        } catch {
            installProgress?.fraction = nil
            lastError = PresentedError(title: "Installation failed", error: error)
        }
        status = .unknown
        await refresh()
    }

    /// Removes container through the privileged helper. Services are stopped first —
    /// the package can't be removed from under them — and the user's data is removed here,
    /// as the user, only if asked.
    func uninstall(deletingData: Bool) async {
        guard helperStatus == .enabled, isInstalledFromPackage else { return }
        status = .stopping
        installProgress = InstallProgress(title: "Uninstalling container", step: "Stopping container services…")
        _ = try? await CLIRunner.run(["system", "stop"])
        health = nil
        do {
            installProgress?.step = "Removing container…"
            try await PrivilegedHelper.uninstallContainer()
            for domain in ContainerDNS.resolverDomainsOnDisk() {
                try? await PrivilegedHelper.deleteResolver(domain: domain)
            }
            if deletingData {
                installProgress?.step = "Deleting images, containers and volumes…"
                try await Self.deleteContainerData()
            }
        } catch is CancellationError {
        } catch {
            lastError = PresentedError(title: "Couldn't uninstall container", error: error)
        }
        cachedCLIVersion = nil
        installProgress = nil
        status = .unknown
        await refresh()
    }

    /// Images, containers, volumes and machines, plus container's preferences.
    private static func deleteContainerData() async throws {
        let data = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/com.apple.container")
        if FileManager.default.fileExists(atPath: data.path) {
            try FileManager.default.removeItem(at: data)
        }
        _ = try? await CLIRunner.run(
            executable: "/usr/bin/defaults", arguments: ["delete", "com.apple.container.defaults"])
    }

    // MARK: Updates

    /// Outcome of checking one component against its latest GitHub release.
    private enum UpdateOutcome {
        case upToDate(String)   // installed version
        case unsignedNewer(installed: String, newer: String)  // newer release can't be installed
        case available(String)  // newer version
        case unknown(String)    // reason it couldn't be determined
        case noneFound          // nothing newer found, installed version not confirmed

        var isUpdate: Bool { if case .available = self { return true }; return false }

        /// The newer version, when there is one.
        var availableVersion: String? {
            if case .available(let version) = self { return version }
            return nil
        }
    }

    /// Checks both ContainerManager and the container tool against their latest GitHub
    /// releases. A manual check (`force`) reports a summary in an alert; automatic checks
    /// just refresh the passive badges. Records the check time for the frequency throttle.
    func checkForUpdates(force: Bool) async {
        async let containerCheck = checkContainerUpdate()
        async let appCheck = checkAppUpdate()
        let (container, app) = await (containerCheck, appCheck)
        AppDefaults.lastUpdateCheck = Date()
        if force { presentUpdateSummary(app: app, container: container) }
    }

    private func checkContainerUpdate() async -> UpdateOutcome {
        guard let current = await cliVersion(), ContainerVersion.parse(current) != nil else {
            availableUpdate = nil
            return .unknown("container isn’t installed")
        }
        do {
            let lookup = try await ContainerInstaller.lookup()
            if let release = lookup.signed, ContainerVersion.isUpdate(latest: release.version, over: current) {
                let version = displayVersion(release.version)
                availableUpdate = version
                return .available(version)
            }
            availableUpdate = nil
            if let newer = lookup.unsignedNewer, ContainerVersion.isUpdate(latest: newer, over: current) {
                return .unsignedNewer(installed: displayVersion(current), newer: displayVersion(newer))
            }
            return .upToDate(displayVersion(current))
        } catch {
            return .unknown(PresentedError.describe(error))
        }
    }

    private func checkAppUpdate() async -> UpdateOutcome {
        let current = AppUpdater.installedVersion
        appUpdateNeedsDownload = false
        do {
            if let available = try await AppUpdater.shared.availableVersion() {
                let version = displayVersion(available)
                availableAppUpdate = version
                return .available(version)
            }
            availableAppUpdate = nil
            return .upToDate(displayVersion(current))
        } catch {
            return await checkAppRelease(current: current)
        }
    }

    /// Fallback for when the Sparkle feed can't be read: compares against the latest
    /// GitHub release. Its failures aren't worth reporting either, so anything short of
    /// a newer release reads as no update.
    private func checkAppRelease(current: String) async -> UpdateOutcome {
        if let release = try? await GitHub.latestRelease(repo: AppUpdater.repository),
            ContainerVersion.isUpdate(latest: release.tagName, over: current)
        {
            let version = displayVersion(release.tagName)
            availableAppUpdate = version
            appUpdateNeedsDownload = true
            return .available(version)
        }
        availableAppUpdate = nil
        return .noneFound
    }

    /// Runs one automatic check per launch if the configured frequency says one is due.
    func autoCheckForUpdatesIfDue() async {
        guard !didAutoCheckThisLaunch else { return }
        didAutoCheckThisLaunch = true
        guard AppDefaults.isUpdateCheckDue else { return }
        await checkForUpdates(force: false)
    }

    /// Offers to update to the already-detected available container release (badge/Settings).
    func promptUpdate() {
        guard let availableUpdate else { return }
        updateSummary = UpdateSummary(
            title: "Update Available",
            message: "container \(availableUpdate) is available. Update now?",
            container: availableUpdate,
            app: nil)
    }

    /// Hands over to Sparkle to download, install and relaunch, or opens the release page
    /// when the update was found without it.
    func installAppUpdate() {
        if appUpdateNeedsDownload {
            NSWorkspace.shared.open(AppUpdater.releasesPage)
        } else {
            AppUpdater.shared.installUpdate()
        }
    }

    /// Applies a container update by reinstalling the latest release. Stops services so the
    /// installer can replace files cleanly, then — the farmer's-gate rule — restarts them
    /// afterwards only if they were running before the update.
    func applyUpdate() async {
        let wasRunning = status == .running || status == .baseEnvMissing
        installProgress = InstallProgress(title: "Updating container", step: "")
        if wasRunning {
            installProgress?.step = "Stopping container services…"
            // Stored only once the stop is done: nothing marks the services as stopping
            // here, so a refresh mid-stop would otherwise see them running and resume.
            let workload = await workloadToResume()
            _ = try? await CLIRunner.run(["system", "stop"])
            pendingWorkload = workload
            health = nil
        }
        availableUpdate = nil
        await performInstall()
        if wasRunning {
            installProgress?.step = "Starting container services…"
            await performStart(stopFirst: false)
        }
        installProgress = nil
    }

    private func presentUpdateSummary(app: UpdateOutcome, container: UpdateOutcome) {
        updateSummary = UpdateSummary(
            title: "Software Update",
            message: """
                ContainerManager: \(summaryLine(app))

                Apple container: \(summaryLine(container))
                """,
            container: container.availableVersion,
            app: app.availableVersion)
    }

    private func summaryLine(_ outcome: UpdateOutcome) -> String {
        switch outcome {
        case .upToDate(let version): "\(version) is up to date."
        case .unsignedNewer(let installed, let newer):
            "\(installed) is installed. \(newer) has been released without a signed installer, so it can’t be installed from here yet."
        case .available(let version): "Version \(version) is available."
        case .unknown(let reason): "Couldn’t check. \(reason)"
        case .noneFound: "Not available."
        }
    }

    // MARK: Helpers

    /// What's running now, if the setting wants it started again after the stop that's
    /// about to happen. Call while the services are still up.
    private func workloadToResume() async -> RunningWorkload? {
        guard AppDefaults.resumeAfterServicesStart else { return nil }
        let workload = await RunningWorkload.capture()
        return workload.isEmpty ? nil : workload
    }

    /// Hands the last stop's workload over to be started, once. Whoever started the
    /// services, the app or `container system start` in a terminal, it runs on the first
    /// refresh that finds them running.
    private func resumePendingWorkload() {
        guard let workload = pendingWorkload else { return }
        pendingWorkload = nil
        guard AppDefaults.resumeAfterServicesStart, let resumeWorkload else { return }
        Task { await resumeWorkload(workload) }
    }

    private func performStart(stopFirst: Bool) async {
        status = .starting
        actionOutput = []
        do {
            if stopFirst {
                let workload = await workloadToResume()
                _ = try? await CLIRunner.run(["system", "stop"])
                pendingWorkload = workload
            }
            // --enable-kernel-install answers the CLI's interactive kernel prompt.
            // The first start downloads a kernel and base filesystem; no timeout here.
            let result = try await CLIRunner.run(["system", "start", "--enable-kernel-install"]) { [weak self] line in
                self?.actionOutput.append(line)
            }
            if result.exitCode != 0 {
                lastError = PresentedError(title: "Failed to start container services", message: result.output)
            }
        } catch {
            lastError = PresentedError(title: "Failed to start container services", error: error)
        }
        status = .unknown
        await refresh()
    }

    /// The base Linux environment is ready when a default kernel is configured.
    ///
    /// We deliberately do *not* require the init-filesystem (`vminit`) image to be
    /// present. The daemon fetches it on demand the first time a container or machine
    /// is created (`ClientImage.fetch` in the create path), so a fresh, fully working
    /// install legitimately has no `vminit` image yet. Gating on it produced a deadlock:
    /// the UI hid the create actions behind a "Repair" wall, but the only thing that
    /// pulls `vminit` is creating something — so the wall could never be cleared from
    /// the app (only from the terminal). The kernel, by contrast, is a genuine
    /// prerequisite — machine/container boot calls `getDefaultKernel` and fails without
    /// one — and it's installed up front by `system start --enable-kernel-install`, so a
    /// missing kernel is the real, Repair-able "base environment" problem.
    private func baseEnvironmentReady() async -> Bool {
        do {
            _ = try await ClientKernel.getDefaultKernel(for: SystemPlatform.current)
            return true
        } catch {
            return false
        }
    }

    private func cliVersion() async -> String? {
        if let cachedCLIVersion { return cachedCLIVersion }
        guard CLIRunner.isInstalled else { return nil }
        let output = try? await CLIRunner.run(["--version"]).output
        cachedCLIVersion = output?.trimmingCharacters(in: .whitespacesAndNewlines)
        return cachedCLIVersion
    }

    private func displayVersion(_ raw: String) -> String {
        if let v = ContainerVersion.parse(raw) {
            return "\(v.0).\(v.1).\(v.2)"
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// One step of an install, update or uninstall, for the progress panel.
struct InstallProgress: Equatable {
    /// What's being done overall, e.g. "Updating container".
    var title: String
    /// The current step.
    var step: String
    /// Download progress from 0 to 1; nil for a step whose length isn't known.
    var fraction: Double?
}
