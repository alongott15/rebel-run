import SwiftUI

@main
struct RebelRunApp: App {
    @State private var app = AppModel()
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Appearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(lock)
                .environment(\.bladeName, app.blade)
                .tint(Theme.blade(app.blade))
                .preferredColorScheme(.dark)
                .task { await app.boot() }
                .onOpenURL { url in SpotifyAuth.shared.handle(url) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: lock.didEnterBackground()
            case .active:
                lock.didBecomeActive(running: app.activeRun != nil || app.activeSession != nil || app.activeTrial != nil)
                app.warmUp()
                if app.phase == .ready {
                    Task {
                        await app.syncOutbox()
                        await app.syncHealthWeight()
                        await app.syncHealthSteps()
                    }
                }
            default: break
            }
        }
    }
}

/// UIKit appearance for navigation bars, tab bars and lists so system chrome matches the theme.
enum Appearance {
    static func apply() {
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.backgroundColor = UIColor(Theme.space0.opacity(0.82))
        nav.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        if let large = UIFont(name: "Oxanium-Bold", size: 32), let small = UIFont(name: "Oxanium-SemiBold", size: 17) {
            nav.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large), .foregroundColor: UIColor(Theme.text)]
            nav.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: small), .foregroundColor: UIColor(Theme.text)]
        }
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithTransparentBackground()
        tab.backgroundColor = UIColor(Theme.space0.opacity(0.88))
        tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        if let f = UIFont(name: "Oxanium-SemiBold", size: 11) {
            for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
                item.normal.titleTextAttributes = [.font: f]
                item.selected.titleTextAttributes = [.font: f]
            }
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
        UITableView.appearance().backgroundColor = .clear
    }
}
