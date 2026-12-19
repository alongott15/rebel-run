import Foundation
import SwiftUI

enum AppEnv {
    /// Set by the UI test target so system autofill sheets don't interfere with automation.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
}

/// Pending run launch (shown full-screen above the tabs).
struct RunLaunch: Identifiable, Equatable {
    let id = UUID()
    var mission: Mission?
    var restore: TrackerSnapshot?
    static func == (a: RunLaunch, b: RunLaunch) -> Bool { a.id == b.id }
}

/// Pending guided strength / mobility session (shown full-screen above the tabs).
struct SessionLaunch: Identifiable, Equatable {
    let id = UUID()
    var code: String
    var level: Int? = nil
    var workoutId: String? = nil
    /// A Forge program session (loaded from /forge/routines, with easier/harder swaps).
    var forge = false
}

/// Pending monthly fitness trial (shown full-screen above the tabs).
struct TrialLaunch: Identifiable, Equatable {
    let id = UUID()
    var workoutId: String? = nil
}

/// App-wide state: server, session, the signed-in pilot and their dashboard.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable { case launching, needsServer, signedOut, onboarding, ready }

    var phase: Phase = .launching
    var user: User?
    var dashboard: Dashboard?
    var dashboardError: Error?
    var authConfig: AuthConfig?
    var toast: Toast?
    var activeRun: RunLaunch?
    var activeSession: SessionLaunch?
    var activeTrial: TrialLaunch?
    var reward: RunSaveResponse?
    var showCrawl = false
    var pendingStory: StoryEvent?
    var selectedTab: Tab = .base
    /// Bumped whenever data changes so screens holding their own copies reload.
    var dataVersion = 0

    enum Tab: Hashable { case base, forge, missions, logbook, galaxy, settings }

    let api = APIClient.shared

    var units: Units { user?.profile.units ?? .km }
    var blade: String { dashboard?.loadout.blade ?? user?.profile.bladeColor ?? "cyan" }
    var serverHost: String { api.baseURL?.host ?? "" }
    /// Bodyweight-first: the Forge program leads and runs drop to a few easy patrols.
    var bodyweightFocus: Bool { (dashboard?.focus ?? user?.profile.trainingFocus) == "bodyweight" }

    // MARK: lifecycle

    func boot() async {
        guard api.baseURL != nil else { phase = .needsServer; return }
        authConfig = try? await api.get("/auth/config")
        do {
            let me: User = try await api.get("/auth/me")
            await signedIn(me)
        } catch let e as APIError where e.status == 401 {
            phase = .signedOut
        } catch {
            // Offline at launch: if we still hold a session, keep the pilot signed in and retry on demand.
            phase = api.jar.hasSession ? .ready : .signedOut
            if phase == .ready { dashboardError = error }
        }
    }

    func setServer(_ raw: String) async throws {
        guard let url = APIClient.normalise(raw) else {
            throw APIError.server(status: 0, code: "bad_url", message: "Enter an https:// address (http is only allowed for localhost).")
        }
        let previous = api.baseURL
        api.baseURL = url
        do {
            authConfig = try await api.get("/auth/config")
        } catch {
            api.baseURL = previous
            throw error
        }
        await boot()
    }

    func signedIn(_ me: User) async {
        user = me
        phase = me.profile.onboarded ? .ready : .onboarding
        if phase == .ready {
            await refreshDashboard()
            await syncOutbox()
            await syncHealthWeight()
            await syncHealthSteps()
        }
        Notifications.shared.refreshIfEnabled(app: self)
        await SignatureExpiry.reschedule()
    }

    func login(email: String, password: String) async throws {
        let me: User = try await api.post("/auth/login", ["email": email, "password": password])
        await signedIn(me)
    }

    func register(name: String, email: String, password: String, invite: String?) async throws {
        var body = ["display_name": name, "email": email, "password": password]
        if let invite, !invite.isEmpty { body["invite_code"] = invite }
        let me: User = try await api.post("/auth/register", body)
        await signedIn(me)
    }

    func logout() async {
        let _: OK? = try? await api.post("/auth/logout")
        signOutLocally()
    }

    func signOutLocally() {
        api.jar.clear()
        user = nil
        dashboard = nil
        activeRun = nil
        activeSession = nil
        activeTrial = nil
        selectedTab = .base
        phase = .signedOut
        Notifications.shared.clearAll()
        WidgetBridge.clear()
    }

    func forgetServer() {
        signOutLocally()
        api.baseURL = nil
        phase = .needsServer
    }

    /// Nudges a sleeping free-tier server awake so it's ready by the time the pilot needs it.
    func warmUp() {
        guard api.baseURL != nil else { return }
        Task.detached { let _: OK? = try? await APIClient.shared.get("/health") }
    }

    // MARK: data

    func refreshUser() async {
        do { user = try await api.get("/auth/me") } catch { handle(error, silent: true) }
    }

    func refreshDashboard() async {
        do {
            let d: Dashboard = try await api.get("/dashboard")
            dashboard = d
            dashboardError = nil
            dataVersion += 1
            WidgetBridge.update(d, units: units, blade: blade)
            if let u = user { pendingStory = Crew.nextStoryEvent(d, seen: u.profile.storySeen, name: u.displayName) }
        } catch {
            dashboardError = error
            handle(error, silent: true)
        }
    }

    /// Call after anything that changes runs, plan or game state.
    func didChangeData() async {
        await refreshDashboard()
        await refreshUser()
    }

    // MARK: offline

    /// Keeps a save that couldn't reach the server on this iPhone; it uploads on the next launch or foreground.
    func queueOffline(kind: String, path: String, json: [String: Any]) {
        guard let id = user?.id else { return }
        Outbox.shared.enqueue(kind: kind, path: path, json: json, userId: id)
    }

    var offlineCount: Int { Outbox.shared.count(for: user?.id) }

    func syncOutbox() async {
        guard let id = user?.id, Outbox.shared.count(for: id) > 0 else { return }
        let saved = await Outbox.shared.sync(api: api, userId: id)
        if saved > 0 {
            await didChangeData()
            show("Synced \(saved) workout\(saved == 1 ? "" : "s") saved while offline")
        }
    }

    /// Pulls new body-weight readings from Apple Health (smart scales etc.) when the pilot turned sync on.
    /// Throttled; Rebel Run's own weigh-ins always win over imported ones on the server.
    func syncHealthWeight(force: Bool = false) async {
        guard user?.profile.bodyEnabled == true, HealthBody.shared.syncEnabled, force || HealthBody.shared.importDue else { return }
        do {
            if let r = try await HealthBody.shared.importRecent(api: api), r.imported > 0 {
                await refreshDashboard()
                if let reward = r.reward, reward.xpGained > 0 { show("Apple Health weigh-ins synced · +\(reward.xpGained) XP") }
            }
        } catch {
            if force { handle(error) }
        }
    }

    /// Pulls daily step totals from Apple Health when the pilot turned steps sync on. Throttled to every 15 minutes.
    func syncHealthSteps(force: Bool = false) async {
        guard HealthSteps.shared.syncEnabled, force || HealthSteps.shared.importDue, let today = dashboard?.today else { return }
        do {
            if let r = try await HealthSteps.shared.importRecent(api: api, today: today) {
                await refreshDashboard()
                if let reward = r.reward, reward.xpGained > 0 { show("Steps goal hit · +\(reward.xpGained) XP") }
            }
        } catch {
            if force { handle(error) }
        }
    }

    func updateProfile(_ patch: [String: Any]) async throws {
        let me: User = try await api.postJSON("/profile", json: patch, method: "PATCH")
        user = me
        dataVersion += 1
    }

    func markStorySeen(_ code: String) async {
        do {
            let r: StorySeen = try await api.post("/story/seen", ["code": code])
            user?.profile.storySeen = r.storySeen
        } catch { handle(error, silent: true) }
        if let d = dashboard, let u = user {
            pendingStory = Crew.nextStoryEvent(d, seen: u.profile.storySeen, name: u.displayName)
        }
    }

    // MARK: feedback

    func show(_ text: String, error: Bool = false) {
        let t = Toast(text: text, isError: error)
        toast = t
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if toast == t { toast = nil }
        }
    }

    /// Central error handling: an expired session sends the pilot back to sign-in.
    func handle(_ error: Error, silent: Bool = false) {
        if let e = error as? APIError, e.status == 401, phase == .ready || phase == .onboarding {
            signOutLocally()
            show("Your session ended. Please sign in again.", error: true)
            return
        }
        if !silent { show(error.localizedDescription, error: true) }
    }
}
