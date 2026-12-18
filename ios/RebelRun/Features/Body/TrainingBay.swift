import SwiftUI

private func leaderCode(_ code: String) -> String { Crew.get(code) == nil ? "bx42" : code }

// MARK: - catalog

/// Guided bodyweight strength and mobility sessions.
struct TrainingBayView: View {
    @Environment(AppModel.self) private var app
    @State private var routines: RoutineList?
    @State private var history: TrainingSessionList?
    @State private var error: Error?

    var body: some View {
        ScrollView {
            if let routines {
                content(routines)
            } else if let error {
                ErrorStateView(error: error) { await load() }.frame(minHeight: 400)
            } else {
                LoadingView().frame(minHeight: 400)
            }
        }
        .refreshable { await load() }
        .screen("Training bay")
        .task(id: app.dataVersion) { await load() }
    }

    private func load() async {
        do {
            routines = try await app.api.get("/sessions/routines")
            history = try await app.api.get("/sessions")
            error = nil
        } catch {
            if routines == nil { self.error = error }
            app.handle(error, silent: true)
        }
    }

    private func content(_ list: RoutineList) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Bodyweight only, no equipment. Strength twice a week keeps the hull together for 42 km; mobility helps on rest days and after runs.")
                .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
            if let c = history?.counts {
                HStack(spacing: 12) {
                    StatTile(label: "Strength · L\(list.level)", value: "\(c.strength)", unit: "sessions").holo(padding: 14)
                    StatTile(label: "Mobility", value: "\(c.mobility)", unit: "sessions").holo(padding: 14)
                }
            }
            SectionHeader("Droid maintenance")
            ForEach(list.routines.filter { $0.kind == "strength" }) { RoutineCard(routine: $0) }
            SectionHeader("Mobility")
            ForEach(list.routines.filter { $0.kind == "mobility" }) { RoutineCard(routine: $0) }
            if let h = history, !h.sessions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("Recent sessions")
                    ForEach(h.sessions.prefix(8)) { s in
                        HStack {
                            Text("\(Fmt.shortDate(s.localDate)) · \(s.routineName)\(s.kind == "strength" ? " (L\(s.level))" : "")")
                                .font(AppFont.body(14)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(Fmt.clock(Double(s.durationSec))).font(AppFont.body(13)).foregroundStyle(Theme.textDim).monospacedDigit()
                        }
                    }
                }
                .holo()
            }
        }
        .padding(Theme.gutter)
        .padding(.bottom, 24)
    }
}

struct RoutineCard: View {
    var routine: RoutineInfo
    @Environment(AppModel.self) private var app
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                PortraitView(code: leaderCode(routine.leader), size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(routine.name).font(AppFont.display(17)).foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(routine.minutes) min\(routine.level.map { " · L\($0)" } ?? "")")
                            .font(AppFont.body(12, .semibold)).foregroundStyle(Theme.textDim)
                    }
                    Text(routine.summary).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(routine.exercises) { e in
                        Text("\(Text(e.name).bold()): \(e.cue)")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("Exercises").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
            }
            .tint(Theme.textDim)
            Button { app.activeSession = SessionLaunch(code: routine.code, level: routine.level) } label: {
                Label("Start", systemImage: "play.fill")
            }
            .buttonStyle(.blade)
            .accessibilityIdentifier("start_\(routine.code)")
        }
        .holo()
    }
}

/// Today's suggested session on the command deck.
struct SessionSuggestionCard: View {
    var suggestion: SessionSuggestion
    @Environment(AppModel.self) private var app

    var body: some View {
        let r = suggestion.routine
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Kicker("\(r.kind == "strength" ? "Droid maintenance" : "Mobility") · \(suggestion.reason)")
                Spacer()
                Text("\(r.minutes) min\(r.level.map { " · L\($0)" } ?? "")")
                    .font(AppFont.body(12, .semibold)).foregroundStyle(Theme.textDim)
            }
            HStack(alignment: .top, spacing: 12) {
                PortraitView(code: leaderCode(r.leader), size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.name).font(AppFont.display(18)).foregroundStyle(Theme.text)
                    Text(r.summary).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                app.activeSession = SessionLaunch(code: r.code, level: r.level, workoutId: suggestion.workoutId)
            } label: { Label("Start guided session", systemImage: "play.fill") }
                .buttonStyle(.blade)
                .accessibilityIdentifier("startSuggestedSession")
        }
        .holo()
    }
}

// MARK: - guided player

/// Times a session's steps, calls each move out loud and taps the wrist (well, the phone) on the last seconds.
@MainActor
@Observable
final class SessionEngine {
    enum Stage { case ready, running, paused, done }

    let routine: RoutineInfo
    let steps: [RoutineStep]
    let total: Int
    let clientId = UUID().uuidString.lowercased()
    private(set) var stage: Stage = .ready
    private(set) var index = 0
    private(set) var left = 0
    private(set) var startedAt: Date?
    private(set) var endedAt: Date?
    private(set) var muted = false

    @ObservationIgnored private var stepEnd = Date()
    @ObservationIgnored private var pausedLeft: TimeInterval = 0
    @ObservationIgnored private var lastBeep = -1
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let voice = VoiceCrew()

    init(routine: RoutineInfo, steps: [RoutineStep]) {
        self.routine = routine
        self.steps = steps
        total = max(1, steps.reduce(0) { $0 + $1.seconds })
        left = steps.first?.seconds ?? 0
    }

    var leader: Character? { Crew.get(leaderCode(routine.leader)) }
    var step: RoutineStep { steps[min(index, steps.count - 1)] }
    var next: RoutineStep? { index + 1 < steps.count ? steps[index + 1] : nil }
    var stepProgress: Double { step.seconds > 0 ? 1 - Double(left) / Double(step.seconds) : 1 }
    var progress: Double {
        let done = steps.prefix(index).reduce(0) { $0 + $1.seconds } + (step.seconds - left)
        return min(1, Double(done) / Double(total))
    }
    var elapsed: Int {
        guard let s = startedAt else { return 0 }
        return Int((endedAt ?? Date()).timeIntervalSince(s).rounded())
    }

    func start() {
        guard stage == .ready, !steps.isEmpty else { return }
        startedAt = Date()
        stage = .running
        UIApplication.shared.isIdleTimerDisabled = true
        enter(0)
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func toggleMute() {
        muted.toggle()
        if muted { voice.stop() }
    }

    func pause() {
        guard stage == .running else { return }
        pausedLeft = max(0, stepEnd.timeIntervalSinceNow)
        stage = .paused
        voice.stop()
    }

    func resume() {
        guard stage == .paused else { return }
        stepEnd = Date().addingTimeInterval(pausedLeft)
        stage = .running
    }

    func skip() {
        if index + 1 >= steps.count { finish() } else { enter(index + 1) }
    }

    func finish(spoken: Bool = false) {
        guard stage != .done else { return }
        endedAt = Date()
        stage = .done
        timer?.invalidate()
        timer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if spoken {
            say("Session complete. \(routine.kind == "strength" ? "Hull reinforced." : "Nicely done.")")
        }
    }

    /// Call when the player goes away.
    func stop() {
        timer?.invalidate()
        timer = nil
        voice.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func enter(_ i: Int) {
        index = i
        let s = steps[i]
        left = s.seconds
        stepEnd = Date().addingTimeInterval(TimeInterval(s.seconds))
        if stage == .paused { pausedLeft = TimeInterval(s.seconds) }   // skipped while paused
        lastBeep = -1
        UIImpactFeedbackGenerator(style: s.type == "rest" ? .light : .heavy).impactOccurred()
        say(Self.cue(s))
    }

    private func tick() {
        guard stage == .running else { return }
        let remaining = max(0, Int(stepEnd.timeIntervalSinceNow.rounded(.up)))
        if remaining != left { left = remaining }
        if remaining > 0, remaining <= 3, lastBeep != remaining {
            lastBeep = remaining
            UIImpactFeedbackGenerator(style: remaining == 1 ? .rigid : .soft).impactOccurred()
        }
        if remaining == 0 {
            if index + 1 >= steps.count { finish(spoken: true) } else { enter(index + 1) }
        }
    }

    private func say(_ text: String) {
        guard !muted else { return }
        voice.say(text, as: leader, interrupt: true)
    }

    nonisolated static func cue(_ s: RoutineStep) -> String {
        let side = s.side.map { ", \($0) side" } ?? ""
        switch s.type {
        case "rest": return "Rest."
        case "transition": return "\(s.name.replacingOccurrences(of: "Next: ", with: "Next, "))\(side)."
        default: return "\(s.name)\(side). \(s.cue)"
        }
    }

    nonisolated static func title(_ s: RoutineStep) -> String {
        s.type == "transition" ? s.name.replacingOccurrences(of: "Next: ", with: "") : s.name
    }
}

struct SessionPlayerView: View {
    var launch: SessionLaunch
    @Environment(AppModel.self) private var app
    @State private var detail: RoutineDetail?
    @State private var error: Error?

    var body: some View {
        ZStack {
            SpaceBackground().ignoresSafeArea()
            if let detail, !detail.steps.isEmpty {
                SessionPlayer(routine: detail.routine, steps: detail.steps, workoutId: launch.workoutId)
            } else if let error {
                VStack {
                    HStack {
                        Spacer()
                        Button("Close") { app.activeSession = nil }.font(AppFont.body(16, .semibold))
                    }
                    .padding(Theme.gutter)
                    ErrorStateView(error: error) { await load() }
                }
            } else {
                LoadingView(text: "Prepping the training bay…")
            }
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do {
            var query: [URLQueryItem] = []
            if let level = launch.level { query.append(URLQueryItem(name: "level", value: String(level))) }
            detail = try await app.api.get("/sessions/routines/\(launch.code)", query: query)
        } catch {
            self.error = error
            app.handle(error, silent: true)
        }
    }
}

private struct SessionPlayer: View {
    let workoutId: String?
    @Environment(AppModel.self) private var app
    @State private var engine: SessionEngine
    @State private var rpe: Int?
    @State private var saved: SessionSaveResponse?
    @State private var error: String?
    @State private var confirmEnd = false

    init(routine: RoutineInfo, steps: [RoutineStep], workoutId: String?) {
        self.workoutId = workoutId
        _engine = State(initialValue: SessionEngine(routine: routine, steps: steps))
    }

    var body: some View {
        Group {
            switch engine.stage {
            case .ready: ready
            case .running, .paused: running
            case .done: done
            }
        }
        .onDisappear { engine.stop() }
    }

    private var closeRow: some View {
        HStack {
            Spacer()
            Button { app.activeSession = nil } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(Theme.textDim)
            }
            .accessibilityLabel("Close")
        }
    }

    // MARK: stages

    private var ready: some View {
        let r = engine.routine
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                closeRow
                Kicker(r.kind == "strength" ? "Droid maintenance · level \(r.level ?? 1)" : "Mobility", color: Theme.blade(app.blade))
                Text(r.name).font(AppFont.display(30)).foregroundStyle(Theme.text)
                Text("\(r.summary) About \(r.minutes) minutes.").font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 12) {
                    PortraitView(code: leaderCode(r.leader), size: 52)
                    Text("\(engine.leader?.name ?? "BX-42") will call each move. Keep your phone where you can hear it; the screen stays awake.")
                        .font(AppFont.body(14)).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .holo(padding: 14)
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Exercises")
                    ForEach(Array(r.exercises.enumerated()), id: \.element.code) { i, e in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").font(AppFont.display(14)).foregroundStyle(Theme.blade(app.blade)).frame(width: 22, alignment: .leading)
                            Text("\(Text(e.name).bold()): \(e.cue)")
                                .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Stop if anything hurts sharply. Easier versions are fine: knees down, smaller range, slower tempo.")
                        .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
                .holo()
                Button { engine.start() } label: { Label("Begin", systemImage: "play.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("beginSession")
            }
            .padding(Theme.gutter)
        }
    }

    private var running: some View {
        let s = engine.step
        let color = stepColor(s)
        return VStack(spacing: 16) {
            HStack(spacing: 14) {
                Kicker("\(engine.routine.name)\(s.rounds > 1 ? " · round \(s.round)/\(s.rounds)" : "")")
                Spacer()
                Button { engine.toggleMute() } label: {
                    Image(systemName: engine.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 18))
                }
                .accessibilityLabel(engine.muted ? "Unmute voice" : "Mute voice")
                Button("End") { confirmEnd = true }.font(AppFont.body(15, .semibold))
            }
            BladeBar(value: engine.progress, height: 6)
            Spacer(minLength: 0)
            VStack(spacing: 14) {
                Kicker(stepLabel(s), color: color)
                Text(SessionEngine.title(s)).font(AppFont.display(28)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                if let side = s.side {
                    Text(side == "left" ? "Left side" : "Right side").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.textDim)
                }
                ZStack {
                    RingGauge(value: engine.stepProgress, color: color, lineWidth: 12)
                    Text("\(engine.left)").font(AppFont.display(64, .heavy)).foregroundStyle(Theme.text).monospacedDigit()
                }
                .frame(width: 190, height: 190)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(engine.left) seconds left")
                Text(s.cue).font(AppFont.body(16)).foregroundStyle(Theme.textDim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .holo(hud: true, padding: 22, tint: color)
            if let n = engine.next {
                Text("Next: \(n.type == "rest" ? "rest" : SessionEngine.title(n))\(n.side.map { " (\($0))" } ?? "")")
                    .font(AppFont.body(14)).foregroundStyle(Theme.textFaint)
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                if engine.stage == .running {
                    Button { engine.pause() } label: { Label("Pause", systemImage: "pause.fill") }
                        .buttonStyle(.bladeGhost)
                } else {
                    Button { engine.resume() } label: { Label("Resume", systemImage: "play.fill") }
                        .buttonStyle(.blade)
                }
                Button { engine.skip() } label: { Label("Skip", systemImage: "forward.fill") }
                    .buttonStyle(.bladeGhost)
            }
        }
        .padding(Theme.gutter)
        .confirmationDialog("End the session now?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End session") { engine.finish() }
        } message: {
            Text("You can still save what you did.")
        }
    }

    private var done: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let saved {
                    rewardView(saved)
                } else {
                    Kicker("Session complete", color: Theme.gold).padding(.top, 24)
                    Text(engine.routine.name).font(AppFont.display(28)).foregroundStyle(Theme.text)
                    Text("\(Fmt.clock(Double(engine.elapsed))) · \(engine.routine.kind == "strength" ? "hull reinforced" : "systems loosened").")
                        .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "How hard did it feel? (optional)")
                        ScalePicker(range: 1...10, value: $rpe, color: RPE.color)
                        if let rpe { Text("\(rpe) · \(RPE.label(rpe))").font(AppFont.body(13)).foregroundStyle(RPE.color(rpe)) }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(AppFont.body(14)).foregroundStyle(Theme.danger)
                    }
                    AsyncButton { await save() } label: { Label("Save to logbook", systemImage: "tray.and.arrow.down.fill") }
                        .buttonStyle(.blade)
                        .disabled(engine.elapsed < 60)
                        .accessibilityIdentifier("saveSession")
                    if engine.elapsed < 60 {
                        Text("Sessions shorter than a minute aren't logged.").font(AppFont.body(13)).foregroundStyle(Theme.textFaint)
                    }
                    Button("Discard", role: .destructive) { app.activeSession = nil }
                        .font(AppFont.body(15, .medium)).frame(maxWidth: .infinity)
                }
            }
            .padding(Theme.gutter)
        }
    }

    @ViewBuilder
    private func rewardView(_ r: SessionSaveResponse) -> some View {
        VStack(spacing: 18) {
            Kicker("Session logged", color: Theme.gold).padding(.top, 28)
            if let rw = r.reward, rw.xpGained > 0 {
                VStack(spacing: 6) {
                    Text("+\(rw.xpGained)").font(AppFont.display(64, .heavy)).foregroundStyle(Theme.gold)
                        .shadow(color: Theme.gold.opacity(0.6), radius: 16)
                    Text("XP").font(AppFont.display(18)).foregroundStyle(Theme.textDim)
                    if rw.creditsGained > 0 {
                        Label("+\(rw.creditsGained) credits", systemImage: "seal.fill").font(AppFont.display(16)).foregroundStyle(Theme.text)
                    }
                }
            } else {
                Text(r.duplicate ? "Already in your logbook." : "Logged. Today's session XP was already earned, and the work still counts.")
                    .font(AppFont.body(15)).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
            }
            if let rw = r.reward {
                if rw.rankUp {
                    VStack(spacing: 10) {
                        RankEmblem(index: rw.rank.index, size: 80)
                        Kicker("Promotion", color: Theme.gold)
                        Text(rw.rank.name).font(AppFont.display(26)).foregroundStyle(Theme.text)
                    }
                    .holo(hud: true, tint: Theme.gold)
                }
                ForEach(rw.unlocked) { a in
                    HStack(spacing: 14) {
                        BadgeView(achievement: a, size: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Kicker("Badge unlocked", color: Theme.tier(a.tier))
                            Text(a.name).font(AppFont.display(17)).foregroundStyle(Theme.text)
                            Text(a.desc).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        }
                        Spacer()
                    }
                    .holo(padding: 14)
                }
            }
            Button("Done") { app.activeSession = nil }
                .buttonStyle(.blade)
                .accessibilityIdentifier("sessionDone")
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: helpers

    private func stepLabel(_ s: RoutineStep) -> String {
        switch s.type {
        case "rest": return "Rest"
        case "transition": return "Get ready"
        case "hold": return "Hold"
        default: return "Work"
        }
    }

    private func stepColor(_ s: RoutineStep) -> Color {
        switch s.type {
        case "rest": return Theme.ok
        case "transition": return Theme.gold
        case "hold": return Theme.violet
        default: return Theme.blade(app.blade)
        }
    }

    private func save() async {
        guard let start = engine.startedAt else { return }
        error = nil
        var payload: [String: Any] = [
            "client_id": engine.clientId,
            "routine": engine.routine.code,
            "level": engine.routine.level ?? 1,
            "started_at": Fmt.isoTimestamp(start),
            "duration_sec": max(60, min(engine.elapsed, 3 * 3600)),
        ]
        if let rpe { payload["rpe"] = rpe }
        if let workoutId { payload["workout_id"] = workoutId }
        do {
            let r: SessionSaveResponse = try await app.api.postJSON("/sessions", json: payload)
            saved = r
            await app.didChangeData()
        } catch {
            self.error = error.localizedDescription
            app.handle(error, silent: true)
        }
    }
}
