import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            switch app.phase {
            case .launching: SplashView()
            case .needsServer: ServerSetupView()
            case .signedOut: AuthView()
            case .onboarding: OnboardingView()
            case .ready: MainTabs()
            }
            ToastOverlay(toast: app.toast)
            if lock.locked && (app.phase == .ready || app.phase == .onboarding) {
                LockScreen().transition(.opacity).zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: app.phase)
        .animation(.easeInOut(duration: 0.25), value: lock.locked)
    }
}

struct SplashView: View {
    var body: some View {
        VStack(spacing: 18) {
            DroidView(size: 96)
            Text("REBEL RUN").font(AppFont.display(30, .heavy)).tracking(6).foregroundStyle(Theme.text)
            ProgressView().tint(Theme.textDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SpaceBackground())
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        ZStack {
            TabView(selection: $app.selectedTab) {
                NavigationStack { DashboardView() }
                    .tabItem { Label("Base", systemImage: "scope") }.tag(AppModel.Tab.base)
                NavigationStack { MissionsView() }
                    .tabItem { Label("Missions", systemImage: "map") }.tag(AppModel.Tab.missions)
                NavigationStack { LogbookView() }
                    .tabItem { Label("Logbook", systemImage: "book.closed") }.tag(AppModel.Tab.logbook)
                NavigationStack { GalaxyView() }
                    .tabItem { Label("Galaxy", systemImage: "sparkles") }.tag(AppModel.Tab.galaxy)
                NavigationStack { SettingsView() }
                    .tabItem { Label("Settings", systemImage: "gearshape") }.tag(AppModel.Tab.settings)
            }
            if let story = app.pendingStory, !app.showCrawl, app.activeRun == nil, app.activeSession == nil, app.reward == nil {
                TransmissionView(event: story) { Task { await app.markStorySeen(story.code) } }
                    .transition(.opacity)
                    .zIndex(5)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: app.pendingStory)
        .fullScreenCover(item: $app.activeRun) { launch in
            RunView(launch: launch).environment(app).environment(\.bladeName, app.blade)
        }
        .fullScreenCover(item: $app.activeSession) { launch in
            SessionPlayerView(launch: launch).environment(app).environment(\.bladeName, app.blade)
        }
        .fullScreenCover(isPresented: $app.showCrawl) {
            CrawlView().environment(app).environment(\.bladeName, app.blade)
        }
        .sheet(item: $app.reward) { result in
            RewardView(result: result).environment(app).environment(\.bladeName, app.blade)
        }
        .task {
            if let user = app.user, !user.profile.introSeen { app.showCrawl = true }
            if app.activeRun == nil, let snap = TrackerStore.load(), snap.state != .finished || snap.finishedAt != nil {
                app.activeRun = RunLaunch(mission: snap.mission, restore: snap)
            }
        }
    }
}

extension RunSaveResponse: Identifiable { var id: String { run.id } }
