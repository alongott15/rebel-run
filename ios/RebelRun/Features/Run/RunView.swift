import MapKit
import SwiftUI

/// Full-screen run flow: launch bay → live run → debrief.
struct RunView: View {
    var launch: RunLaunch
    @Environment(AppModel.self) private var app
    @State private var run: RunController?
    @State private var stage: Stage = .launch
    @State private var countdown: Int?
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var showMap = false

    enum Stage { case launch, live, debrief }

    var body: some View {
        ZStack {
            SpaceBackground()
            if let run {
                switch stage {
                case .launch: launchBay(run)
                case .live: live(run)
                case .debrief:
                    NavigationStack {
                        DebriefView(run: run) { result in finishSaved(result) } onDiscard: { discard() } onQueued: { finishQueued() }
                            .toolbar(.hidden, for: .navigationBar)
                    }
                }
            }
            if let countdown {
                Text(countdown > 0 ? "\(countdown)" : "GO")
                    .font(AppFont.display(140, .heavy))
                    .foregroundStyle(Theme.blade(app.blade))
                    .shadow(color: Theme.blade(app.blade), radius: 30)
                    .transition(.scale.combined(with: .opacity))
                    .id(countdown)
            }
        }
        .onAppear(perform: setUp)
        .onDisappear { run?.teardown() }
        .interactiveDismissDisabled()
        .persistentSystemOverlays(stage == .live ? .hidden : .automatic)
    }

    private func setUp() {
        guard run == nil else { return }
        let c = RunController(mission: launch.mission ?? launch.restore?.mission, units: app.units,
                              userName: app.user?.displayName ?? "Courier", blade: app.blade)
        run = c
        if let snap = launch.restore {
            c.restore(snap)
            stage = snap.state == .finished ? .debrief : .live
        } else {
            c.prepare()
        }
        UIApplication.shared.isIdleTimerDisabled = true
        app.warmUp()
    }

    // MARK: launch bay

    private func launchBay(_ run: RunController) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)) }
                    .foregroundStyle(Theme.text).frame(width: 44, height: 44)
                    .accessibilityLabel("Close")
                Spacer()
                Kicker("Launch bay")
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(run.mission?.title ?? "Free run").font(AppFont.display(28)).foregroundStyle(Theme.text)
                        if let m = run.mission {
                            Text(Fmt.missionTarget(m, run.units)).font(AppFont.display(18, .semibold)).foregroundStyle(Theme.blade(app.blade))
                        } else {
                            Text("No target — just fly.").font(AppFont.body(16)).foregroundStyle(Theme.textDim)
                        }
                    }
                    if let boss = run.boss {
                        HStack(spacing: 12) {
                            PortraitView(code: boss.code, size: 56)
                            VStack(alignment: .leading, spacing: 3) {
                                Kicker("Boss fight", color: Theme.danger)
                                Text(boss.name).font(AppFont.display(17)).foregroundStyle(Theme.text)
                                Text("“\(boss.quote)”").font(AppFont.body(13).italic()).foregroundStyle(Theme.textDim)
                            }
                        }
                        .holo(padding: 12, tint: Theme.danger)
                    }
                    gpsPanel(run)
                    VStack(spacing: 0) {
                        Toggle(isOn: Binding(get: { run.voiceOn }, set: { run.setVoice($0) })) {
                            Label("Voice crew", systemImage: "waveform").font(AppFont.body(16, .medium)).foregroundStyle(Theme.text)
                        }
                        .padding(.vertical, 6)
                        Divider().overlay(Theme.line)
                        Toggle(isOn: Binding(get: { run.tracker.snap.gpsEnabled }, set: { run.tracker.setGPSEnabled($0) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("GPS tracking", systemImage: "location.fill").font(AppFont.body(16, .medium)).foregroundStyle(Theme.text)
                                Text("Turn off for the treadmill — enter the distance at the end.").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .holo(padding: 14)
                    soundtrackPanel(run)
                    if !run.timeline.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Kicker("Interval program")
                            Text("\(run.timeline.count - 1) phases · the crew calls every change, with haptics on your wrist and phone.")
                                .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                        }
                        .holo(padding: 14)
                    }
                    Text("Tip: lock your phone and keep running — tracking continues and your run shows on the Lock Screen.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textFaint)
                }
                .padding(Theme.gutter)
            }
            Button { ignite(run) } label: { Label("Ignite", systemImage: "flame.fill") }
                .buttonStyle(BladeButtonStyle(kind: run.mission?.isBoss == true ? .gold : .primary))
                .padding(Theme.gutter)
                .disabled(countdown != nil)
        }
    }

    private func gpsPanel(_ run: RunController) -> some View {
        let (text, color, icon): (String, Color, String) = {
            switch run.tracker.gps {
            case .off: return ("GPS off", Theme.textFaint, "location.slash")
            case .searching: return ("Searching for satellites…", Theme.warn, "location.magnifyingglass")
            case let .weak(a): return ("Weak signal (±\(a) m) — step outside", Theme.warn, "location")
            case let .good(a): return ("GPS locked (±\(a) m)", Theme.ok, "location.fill")
            case .denied: return ("Location access is off", Theme.danger, "location.slash.fill")
            case .unavailable: return ("GPS unavailable", Theme.danger, "location.slash.fill")
            }
        }()
        return HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).font(.system(size: 20))
            Text(text).font(AppFont.body(15, .medium)).foregroundStyle(Theme.text)
            Spacer()
            if run.tracker.gps == .denied {
                Button("Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(AppFont.body(14, .semibold))
            }
        }
        .holo(padding: 14)
    }

    @ViewBuilder
    private func soundtrackPanel(_ run: RunController) -> some View {
        if let s = run.spotify, s.connected {
            HStack(spacing: 12) {
                Image(systemName: "music.note").foregroundStyle(Color(hex: "#1ed760")).font(.system(size: 20))
                VStack(alignment: .leading, spacing: 2) {
                    Kicker("Soundtrack · \(run.slot.title)")
                    if let item = s.settings[run.slot] {
                        Text(item.name).font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        Text(s.premium ? (s.settings.autoplay ? "Starts when you ignite" : "Autoplay is off") : "Opens in Spotify")
                            .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                    } else {
                        Text("No soundtrack chosen for this mission type.").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                }
                Spacer()
                if !s.premium, let item = s.settings[run.slot] {
                    Button("Open") { UIApplication.shared.open(item.openURL) }.font(AppFont.body(14, .semibold))
                }
            }
            .holo(padding: 14)
        }
    }

    private func ignite(_ run: RunController) {
        Task {
            for n in stride(from: 3, through: 0, by: -1) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { countdown = n }
                UIImpactFeedbackGenerator(style: n == 0 ? .heavy : .light).impactOccurred()
                try? await Task.sleep(for: .milliseconds(n == 0 ? 500 : 800))
            }
            withAnimation { countdown = nil; stage = .live }
            run.start()
        }
    }

    // MARK: live

    private func live(_ run: RunController) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Kicker(run.tracker.snap.state == .paused ? "Paused" : "Live", color: run.tracker.snap.state == .paused ? Theme.warn : Theme.ok)
                        Text(run.mission?.title ?? "Free run").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    }
                    Spacer()
                    Button { showMap.toggle() } label: { Image(systemName: showMap ? "gauge.with.needle" : "map") }
                        .font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                        .accessibilityLabel(showMap ? "Show stats" : "Show map")
                    Button { run.setVoice(!run.voiceOn) } label: { Image(systemName: run.voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill") }
                        .font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                        .accessibilityLabel(run.voiceOn ? "Mute voice crew" : "Unmute voice crew")
                }
                .foregroundStyle(Theme.text)

                if showMap {
                    LiveMap(segments: run.tracker.snap.segments, color: Theme.blade(app.blade))
                        .frame(maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusLg, style: .continuous))
                } else {
                    Spacer(minLength: 0)
                    VStack(spacing: 4) {
                        Text(Fmt.clock(run.tracker.movingSec()))
                            .font(AppFont.display(76, .heavy)).monospacedDigit()
                            .foregroundStyle(Theme.text).minimumScaleFactor(0.5).lineLimit(1)
                        Kicker("Moving time")
                    }
                    .accessibilityElement(children: .combine)
                    HStack {
                        bigStat(Fmt.dist(run.tracker.distanceKm, run.units, digits: 2), Fmt.unit(run.units))
                        bigStat(Fmt.pace(run.tracker.currentPace, run.units), "pace \(Fmt.paceUnit(run.units))")
                        bigStat(Fmt.pace(run.tracker.averagePace, run.units), "avg \(Fmt.paceUnit(run.units))")
                    }
                    if let p = run.targetProgress {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Kicker("Mission target")
                                Spacer()
                                Text("\(min(100, Int(p * 100)))%").font(AppFont.display(13)).foregroundStyle(Theme.textDim)
                            }
                            BladeBar(value: p, color: run.boss != nil ? Theme.danger : nil)
                        }
                    }
                    Spacer(minLength: 0)
                }

                if let phase = run.currentPhase, !run.timeline.isEmpty { phasePanel(phase, run) }
                if let line = run.crewLine {
                    HStack(alignment: .top, spacing: 10) {
                        PortraitView(code: line.code, size: 36)
                        Text(line.text).font(AppFont.body(14)).foregroundStyle(Theme.text).lineLimit(3)
                        Spacer(minLength: 0)
                    }
                    .holo(padding: 10)
                    .animation(.easeInOut, value: line.text)
                }
                if run.musicReady { MusicBar(run: run) }
                controls(run)
            }
            .padding(Theme.gutter)
        }
        .confirmationDialog("Finish this run?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish & debrief") {
                run.finish()
                withAnimation { stage = .debrief }
            }
            Button("Keep running", role: .cancel) {}
        }
    }

    private func bigStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(AppFont.display(30, .bold)).monospacedDigit().foregroundStyle(Theme.text).minimumScaleFactor(0.6).lineLimit(1)
            Text(label.uppercased()).font(AppFont.kicker(11)).tracking(1).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func phasePanel(_ p: (index: Int, phase: IntervalPhase, remaining: Double?), _ run: RunController) -> some View {
        let fast = ["run", "fast", "hill"].contains(p.phase.kind)
        let color = fast ? Theme.blade(app.blade) : Color(hex: "#8fdcff")
        let next = p.index + 1 < run.timeline.count ? run.timeline[p.index + 1] : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.phase.label.uppercased()).font(AppFont.display(26, .heavy)).foregroundStyle(color)
                if let r = p.phase.rep, let n = p.phase.reps, n > 1 {
                    Text("\(r)/\(n)").font(AppFont.display(16)).foregroundStyle(Theme.textDim)
                }
                Spacer()
                Text(p.remaining.map { Fmt.clock($0) } ?? "∞").font(AppFont.display(30, .bold)).monospacedDigit().foregroundStyle(Theme.text)
            }
            if let end = p.phase.end, let rem = p.remaining {
                BladeBar(value: 1 - rem / (end - p.phase.start), color: color)
            }
            if let next { Text("Next: \(next.label)").font(AppFont.body(13)).foregroundStyle(Theme.textFaint) }
        }
        .holo(padding: 14, tint: color)
        .accessibilityElement(children: .combine)
    }

    private func controls(_ run: RunController) -> some View {
        HStack(spacing: 14) {
            if run.tracker.snap.state == .paused {
                Button { confirmFinish = true } label: { Label("Finish", systemImage: "flag.checkered") }
                    .buttonStyle(.bladeDanger)
                    .accessibilityLabel("Finish run")
                Button { run.resume() } label: { Label("Resume", systemImage: "play.fill") }
                    .buttonStyle(.blade)
            } else {
                Button { run.pause() } label: { Label("Pause", systemImage: "pause.fill") }
                    .buttonStyle(.bladeSecondary)
                    .accessibilityLabel("Pause")
            }
        }
    }

    // MARK: completion

    private func finishSaved(_ result: RunSaveResponse) {
        UIApplication.shared.isIdleTimerDisabled = false
        app.activeRun = nil
        Task {
            await app.didChangeData()
            // Let the full-screen run view finish dismissing before presenting the reward sheet.
            try? await Task.sleep(for: .milliseconds(700))
            if result.reward != nil { app.reward = result } else { app.show(result.duplicate ? "Already in your logbook." : result.title) }
        }
    }

    private func finishQueued() {
        run?.tracker.stopGPS()
        UIApplication.shared.isIdleTimerDisabled = false
        app.activeRun = nil
        app.show("No signal. Run saved on this iPhone; it uploads when you're back in range.")
    }

    private func discard() {
        run?.discard()
        UIApplication.shared.isIdleTimerDisabled = false
        app.activeRun = nil
    }

    private func close() {
        run?.tracker.stopGPS()
        UIApplication.shared.isIdleTimerDisabled = false
        app.activeRun = nil
    }
}

/// Now-playing strip with transport controls and the power song.
struct MusicBar: View {
    var run: RunController
    var body: some View {
        HStack(spacing: 10) {
            if let img = run.nowPlaying?.image, let url = URL(string: img) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.05) }
                    .frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: "music.note").frame(width: 38, height: 38).foregroundStyle(Color(hex: "#1ed760"))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(run.nowPlaying?.track ?? "Ship's radio").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(run.nowPlaying?.artists ?? (run.nowPlaying?.active == false ? "Open Spotify to start playback" : ""))
                    .font(AppFont.body(12)).foregroundStyle(Theme.textDim).lineLimit(1)
            }
            Spacer(minLength: 4)
            if run.spotify?.premium == true {
                Button { Task { await run.control(run.nowPlaying?.isPlaying == true ? "pause" : "resume") } } label: {
                    Image(systemName: run.nowPlaying?.isPlaying == true ? "pause.fill" : "play.fill")
                }
                .accessibilityLabel(run.nowPlaying?.isPlaying == true ? "Pause music" : "Play music")
                Button { Task { await run.control("next") } } label: { Image(systemName: "forward.fill") }
                    .accessibilityLabel("Next track")
            }
            if run.spotify?.settings.power != nil {
                Button { Task { await run.playPowerSong() } } label: { Image(systemName: "bolt.fill").foregroundStyle(Theme.gold) }
                    .accessibilityLabel("Play power song")
            }
        }
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(Theme.text)
        .holo(padding: 10)
    }
}

/// Live route map during a run.
struct LiveMap: View {
    var segments: [[TrackPoint]]
    var color: Color
    @State private var position: MapCameraPosition = .userLocation(followsHeading: false, fallback: .automatic)

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                if seg.count > 1 {
                    MapPolyline(coordinates: seg.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) })
                        .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls { MapUserLocationButton() }
    }
}
