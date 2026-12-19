import AudioToolbox
import SwiftUI

/// Countdown (seconds given) or stopwatch (seconds nil) for one step of the fitness trial,
/// with an optional metronome for the step test.
@MainActor
@Observable
final class TrialClock {
    let seconds: Int?
    private(set) var running = false
    private(set) var finished = false
    private(set) var value: Int

    @ObservationIgnored var onEnd: (() -> Void)?
    @ObservationIgnored private var startAt = Date()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var metronome: Timer?
    @ObservationIgnored private var lastBeep = -1
    @ObservationIgnored private var beat = 0

    init(seconds: Int?) {
        self.seconds = seconds
        value = seconds ?? 0
    }

    func start(bpm: Int? = nil) {
        startAt = Date()
        lastBeep = -1
        value = seconds ?? 0
        running = true
        finished = false
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if let bpm, bpm > 0 {
            beat = 0
            let m = Timer(timeInterval: 60.0 / Double(bpm), repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tock() }
            }
            RunLoop.main.add(m, forMode: .common)
            metronome = m
        }
    }

    /// Stops a stopwatch and returns the whole seconds elapsed.
    @discardableResult
    func stop() -> Int {
        let elapsed = Int(Date().timeIntervalSince(startAt))
        halt()
        finished = true
        return elapsed
    }

    func halt() {
        timer?.invalidate()
        metronome?.invalidate()
        timer = nil
        metronome = nil
        running = false
    }

    private func tick() {
        let el = Date().timeIntervalSince(startAt)
        guard let seconds else {
            value = Int(el)
            return
        }
        let rem = max(0, Int((Double(seconds) - el).rounded(.up)))
        if rem != value { value = rem }
        if rem > 0, rem <= 3, lastBeep != rem {
            lastBeep = rem
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        if rem == 0 {
            halt()
            finished = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onEnd?()
        }
    }

    /// Up, up, down, down: an accent on the first beat of four.
    private func tock() {
        AudioServicesPlaySystemSound(beat % 4 == 0 ? 1057 : 1104)
        UIImpactFeedbackGenerator(style: beat % 4 == 0 ? .heavy : .light).impactOccurred()
        beat += 1
    }
}

/// The monthly fitness trial: push-ups, 60-second squats, a plank hold and a 3-minute step test.
struct TrialView: View {
    var launch: TrialLaunch
    @Environment(AppModel.self) private var app
    @State private var forge: ForgeState?
    @State private var error: Error?

    var body: some View {
        ZStack {
            SpaceBackground().ignoresSafeArea()
            if let forge {
                TrialFlow(forge: forge, workoutId: launch.workoutId ?? forge.nextTrial?.id)
            } else if let error {
                VStack {
                    HStack {
                        Spacer()
                        Button("Close") { app.activeTrial = nil }.font(AppFont.body(16, .semibold))
                    }
                    .padding(Theme.gutter)
                    ErrorStateView(error: error) { await load() }
                }
            } else {
                LoadingView(text: "Setting up the trial…")
            }
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do {
            forge = try await app.api.get("/forge")
        } catch {
            self.error = error
            app.handle(error, silent: true)
        }
    }
}

private struct TrialFlow: View {
    let forge: ForgeState
    let workoutId: String?
    @Environment(AppModel.self) private var app

    enum Stage { case intro, test, review, done }
    @State private var stage: Stage = .intro
    @State private var index = 0
    @State private var variant: String
    @State private var pushups = 0
    @State private var squats = 0
    @State private var plank = 0
    @State private var beats = ""
    @State private var startedAt = Date()
    @State private var clientId = UUID().uuidString.lowercased()
    @State private var result: TrialResult?
    @State private var saving = false
    @State private var errorText: String?
    @State private var voice = VoiceCrew()

    init(forge: ForgeState, workoutId: String?) {
        self.forge = forge
        self.workoutId = workoutId
        let push = forge.levels.first { $0.pattern == "push" }?.level ?? 2
        _variant = State(initialValue: ForgeFmt.defaultVariant(push))
    }

    private var protocolSteps: [TrialProtocolStep] { forge.trialProtocol.steps }
    private var baseline: Bool { forge.trials.isEmpty }
    private var pulse: Int? { Int(beats.trimmingCharacters(in: .whitespaces)).map { $0 * 4 } }
    private var pulseOk: Bool { pulse.map { (40...220).contains($0) } ?? true }

    var body: some View {
        Group {
            switch stage {
            case .intro: intro
            case .test: test
            case .review: review
            case .done: done
            }
        }
        .onChange(of: stage) { _, s in UIApplication.shared.isIdleTimerDisabled = s == .test }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            voice.stop()
        }
    }

    private func say(_ text: String) { voice.say(text, as: Crew.get("brakka"), interrupt: true) }

    private var closeRow: some View {
        HStack {
            Spacer()
            Button { app.activeTrial = nil } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(Theme.textDim)
            }
            .accessibilityLabel("Close")
        }
    }

    // MARK: intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                closeRow
                Kicker(baseline ? "Baseline trial" : "Monthly trial", color: ForgeStyle.ember)
                Text("Fitness trial").font(AppFont.display(30)).foregroundStyle(Theme.text)
                Text(baseline
                     ? "Four quick tests that set your starting level for every movement. No pressure: an honest number is the best number."
                     : "Same four tests as last time. Each movement can move one rung up (or down) on the ladder.")
                    .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 12) {
                    PortraitView(code: "brakka", size: 52)
                    Text("“Fifteen minutes, a clear patch of floor and a stair or sturdy step. I'll count you through it.”")
                        .font(AppFont.body(14).italic()).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .holo(padding: 14)
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("The tests")
                    testLine(1, "Push-ups", "clean reps until your form breaks.")
                    testLine(2, "Squats", "as many as you can in 60 seconds.")
                    testLine(3, "Plank", "hold while your body stays in one line.")
                    testLine(4, "Step test", "3 minutes on a stair to a beat, then count your pulse for 15 seconds. Optional.")
                }
                .holo()
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Push-up version")
                    ChoiceRow(options: ForgeFmt.variants, value: $variant) { ForgeFmt.variantLabel[$0] ?? $0 }
                    Text("Pick the hardest version you can do at least 5 good reps of.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                }
                Button {
                    startedAt = Date()
                    index = 0
                    stage = .test
                } label: { Label("Begin the trial", systemImage: "play.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("beginTrial")
                Button("Already did the tests? Enter results") { stage = .review }
                    .font(AppFont.body(14, .semibold))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("enterResults")
            }
            .padding(Theme.gutter)
        }
    }

    private func testLine(_ n: Int, _ name: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n).").font(AppFont.display(14)).foregroundStyle(ForgeStyle.ember).frame(width: 20, alignment: .leading)
            Text("\(Text(name).bold()): \(text)").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: test

    private var test: some View {
        let step = protocolSteps[min(index, protocolSteps.count - 1)]
        return VStack(spacing: 16) {
            HStack {
                Kicker("Fitness trial · \(index + 1)/\(protocolSteps.count)")
                Spacer()
                Button("End") { stage = .review }.font(AppFont.body(15, .semibold))
            }
            BladeBar(value: Double(index) / Double(max(1, protocolSteps.count)), color: ForgeStyle.ember, height: 6)
            Spacer(minLength: 0)
            TrialStepView(step: step, variant: variant, bpm: forge.trialProtocol.stepTestBpm,
                          pushups: $pushups, squats: $squats, plank: $plank, beats: $beats,
                          say: say, onNext: next, onSkipStepTest: { beats = ""; stage = .review })
                .id(index)
            Spacer(minLength: 0)
        }
        .padding(Theme.gutter)
    }

    private func next() {
        if index + 1 >= protocolSteps.count { stage = .review } else { index += 1 }
    }

    // MARK: review

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                closeRow
                Kicker("Fitness trial", color: ForgeStyle.ember)
                Text("Your results").font(AppFont.display(30)).foregroundStyle(Theme.text)
                Text("Check the numbers, then lock them in.").font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                VStack(alignment: .leading, spacing: 14) {
                    FieldLabel(text: "Push-up version")
                    ChoiceRow(options: ForgeFmt.variants, value: $variant) { ForgeFmt.variantLabel[$0] ?? $0 }
                    HStack(spacing: 12) {
                        numberField("Push-ups", value: $pushups, id: "pushupsField")
                        numberField("Squats in 60 s", value: $squats, id: "squatsField")
                    }
                    HStack(spacing: 12) {
                        numberField("Plank (seconds)", value: $plank, id: "plankField")
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "Pulse beats in 15 s")
                            TextField("optional", text: $beats).keyboardType(.numberPad).holoField()
                        }
                    }
                    if let pulse {
                        Text("Recovery pulse: \(pulse) bpm\(pulseOk ? "" : " — that looks off; count again or leave it empty.")")
                            .font(AppFont.body(13)).foregroundStyle(pulseOk ? Theme.textDim : Theme.warn)
                    }
                }
                .holo()
                if let errorText {
                    Label(errorText, systemImage: "exclamationmark.triangle.fill").font(AppFont.body(14)).foregroundStyle(Theme.danger)
                }
                AsyncButton { await save() } label: { Label("Save trial", systemImage: "checkmark") }
                    .buttonStyle(.blade)
                    .disabled(!pulseOk)
                    .accessibilityIdentifier("saveTrial")
                Button("Discard", role: .destructive) { app.activeTrial = nil }
                    .font(AppFont.body(15, .medium)).frame(maxWidth: .infinity)
            }
            .padding(Theme.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }

    private func numberField(_ label: String, value: Binding<Int>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label)
            TextField("0", value: value, format: .number).keyboardType(.numberPad).holoField()
                .accessibilityIdentifier(id)
        }
    }

    private func save() async {
        errorText = nil
        var payload: [String: Any] = [
            "client_id": clientId,
            "started_at": Fmt.isoTimestamp(startedAt),
            "pushup_variant": variant,
            "pushups": min(200, max(0, pushups)),
            "squats": min(120, max(0, squats)),
            "plank_sec": min(1200, max(0, plank)),
        ]
        if let pulse, pulseOk { payload["recovery_hr"] = pulse }
        if let workoutId { payload["workout_id"] = workoutId }
        do {
            let r: TrialResult = try await app.api.postJSON("/forge/trials", json: payload)
            result = r
            stage = .done
            say(r.trial.baseline ? "Baseline set. Now we build." : "Trial logged. Let's see what moved.")
            saveToHealth()
            await app.didChangeData()
        } catch APIError.network {
            app.queueOffline(kind: "trial", path: "/forge/trials", json: payload)
            saveToHealth()
            app.activeTrial = nil
            app.show("No signal. Trial saved on this iPhone; your new levels arrive once it uploads.")
        } catch {
            errorText = error.localizedDescription
            app.handle(error, silent: true)
        }
    }

    private func saveToHealth() {
        guard HealthKitManager.shared.saveEnabled, HealthKitManager.available else { return }
        let start = startedAt
        let seconds = max(60, Int(Date().timeIntervalSince(start)))
        Task { try? await HealthKitManager.shared.saveSession(kind: "trial", title: "Fitness trial", start: start, durationSec: min(seconds, 3600)) }
    }

    // MARK: done

    private func doneText(baseline: Bool, moved: Int) -> String {
        if baseline { return "Every Forge session now uses these. Easier/harder swaps during a session also stick." }
        if moved == 0 { return "Same rungs as before. Keep stacking sessions; the next trial is in about four weeks." }
        return "\(moved) movement\(moved == 1 ? "" : "s") moved. Next trial in about four weeks."
    }

    private var done: some View {
        let changes = result?.changes ?? []
        let moved = changes.filter { $0.after != $0.before }
        let isBaseline = result?.trial.baseline ?? baseline
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Kicker(isBaseline ? "Baseline set" : "Trial complete", color: Theme.gold).padding(.top, 24)
                Text(isBaseline ? "Your starting levels" : moved.isEmpty ? "Levels holding" : "Levels updated")
                    .font(AppFont.display(30)).foregroundStyle(Theme.text)
                Text(doneText(baseline: isBaseline, moved: moved.count))
                    .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                if let rw = result?.reward, rw.xpGained > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("+\(rw.xpGained)").font(AppFont.display(44, .heavy)).foregroundStyle(Theme.gold)
                            .shadow(color: Theme.gold.opacity(0.6), radius: 12)
                        Text("XP").font(AppFont.display(18)).foregroundStyle(Theme.textDim)
                        if rw.creditsGained > 0 {
                            Label("+\(rw.creditsGained)", systemImage: "seal.fill").font(AppFont.display(16)).foregroundStyle(Theme.text)
                        }
                    }
                    ForEach(rw.unlocked) { a in
                        HStack(spacing: 14) {
                            BadgeView(achievement: a, size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Kicker("Badge unlocked", color: Theme.tier(a.tier))
                                Text(a.name).font(AppFont.display(17)).foregroundStyle(Theme.text)
                            }
                            Spacer()
                        }
                        .holo(padding: 12)
                    }
                }
                VStack(spacing: 10) {
                    ForEach(changes) { c in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Kicker(c.name)
                                Text(c.exercise).font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                            }
                            Spacer()
                            if !isBaseline && c.after != c.before {
                                Chip(text: "\(c.after > c.before ? "▲" : "▼") \(c.before)→\(c.after)",
                                     color: c.after > c.before ? Theme.ok : Theme.warn)
                            }
                            LevelPips(level: c.after)
                        }
                        if c.id != changes.last?.id { Divider().overlay(Theme.line) }
                    }
                }
                .holo()
                Button {
                    app.activeTrial = nil
                    if app.bodyweightFocus { app.selectedTab = .forge }
                } label: { Label("Back to the Forge", systemImage: "flame.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("trialDone")
            }
            .padding(Theme.gutter)
        }
    }
}

/// One step of the trial protocol. Re-created per step (`.id(index)`), so its clock starts fresh.
private struct TrialStepView: View {
    let step: TrialProtocolStep
    let variant: String
    let bpm: Int
    @Binding var pushups: Int
    @Binding var squats: Int
    @Binding var plank: Int
    @Binding var beats: String
    var say: (String) -> Void
    var onNext: () -> Void
    var onSkipStepTest: () -> Void
    @State private var clock: TrialClock

    init(step: TrialProtocolStep, variant: String, bpm: Int, pushups: Binding<Int>, squats: Binding<Int>, plank: Binding<Int>,
         beats: Binding<String>, say: @escaping (String) -> Void, onNext: @escaping () -> Void, onSkipStepTest: @escaping () -> Void) {
        self.step = step
        self.variant = variant
        self.bpm = bpm
        _pushups = pushups
        _squats = squats
        _plank = plank
        _beats = beats
        self.say = say
        self.onNext = onNext
        self.onSkipStepTest = onSkipStepTest
        let timed = step.type != "test" || ["squats", "step", "pulse"].contains(step.test ?? "")
        _clock = State(initialValue: TrialClock(seconds: timed ? step.seconds : nil))
    }

    private var color: Color {
        switch step.type {
        case "rest": return Theme.ok
        case "warmup": return Theme.gold
        default: return ForgeStyle.ember
        }
    }

    private var title: String {
        step.test == "pushups" ? "\(ForgeFmt.variantLabel[variant] ?? "") push-ups" : step.name
    }

    var body: some View {
        VStack(spacing: 16) {
            Kicker(step.type == "test" ? "Test" : step.type == "rest" ? "Rest" : "Warm-up", color: color)
            Text(title).font(AppFont.display(28)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text(step.cue).font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            controls
        }
        .frame(maxWidth: .infinity)
        .holo(hud: true, padding: 22, tint: color)
        .onAppear {
            clock.onEnd = { [step] in
                if step.type != "test" || step.test == "step" { onNext() } else { say("Time.") }
            }
            say("\(step.name). \(step.test == "pushups" ? "\(ForgeFmt.variantLabel[variant] ?? "") push-ups. " : "")\(step.cue)")
            if step.type != "test" { clock.start() }
        }
        .onDisappear { clock.halt() }
    }

    @ViewBuilder
    private var controls: some View {
        switch step.test ?? "" {
        case "":
            ring(clock.value, total: step.seconds)
            Button { clock.halt(); onNext() } label: {
                Label(step.type == "rest" ? "I'm ready" : "Skip warm-up", systemImage: "forward.fill")
            }
            .buttonStyle(.bladeGhost)
            .accessibilityIdentifier("trialNext")
        case "pushups":
            TapCounter(value: $pushups, limit: 200, label: "Push-ups")
            Button { onNext() } label: { Label("Done", systemImage: "checkmark") }
                .buttonStyle(.blade)
                .accessibilityIdentifier("trialNext")
        case "squats":
            ring(clock.value, total: 60)
            if !clock.running && !clock.finished {
                Button { clock.start(); say("Go!") } label: { Label("Start 60 seconds", systemImage: "play.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("startTimer")
            }
            if clock.running || clock.finished {
                TapCounter(value: $squats, limit: 120, label: "Squats")
            }
            if clock.finished {
                Button { onNext() } label: { Label("Next", systemImage: "checkmark") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("trialNext")
            }
        case "plank":
            ring(clock.running ? clock.value : plank, total: nil)
            if !clock.running && !clock.finished {
                Button { clock.start(); say("Hold.") } label: { Label("Start the hold", systemImage: "play.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("startTimer")
            }
            if clock.running {
                Button {
                    plank = clock.stop()
                    say("\(plank) seconds. Nice.")
                } label: { Label("Stop: form broke", systemImage: "stop.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("stopTimer")
            }
            if clock.finished {
                HStack {
                    Text("Seconds held").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                    TextField("0", value: $plank, format: .number).keyboardType(.numberPad).holoField().frame(width: 110)
                }
                Button { onNext() } label: { Label("Next", systemImage: "checkmark") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("trialNext")
            }
        case "step":
            ring(clock.value, total: step.seconds)
            if !clock.running {
                Button { clock.start(bpm: bpm) } label: { Label("Start the beat (\(bpm) bpm)", systemImage: "metronome.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("startTimer")
                Button("No step or stair here? Skip the step test") { onSkipStepTest() }
                    .font(AppFont.body(14, .semibold))
                    .accessibilityIdentifier("skipStepTest")
            } else {
                Text("Up with one foot, up with the other, down, down: one move per beat.")
                    .font(AppFont.body(13)).foregroundStyle(Theme.textFaint).multilineTextAlignment(.center)
            }
        case "pulse":
            ring(clock.value, total: 15)
            if !clock.running && !clock.finished {
                Button { clock.start(); say("Count.") } label: { Label("Found it: start 15 seconds", systemImage: "heart.fill") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("startTimer")
            }
            if clock.finished {
                HStack {
                    Text("Beats counted").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                    TextField("0", text: $beats).keyboardType(.numberPad).holoField().frame(width: 110)
                }
                if let n = Int(beats), n > 0 {
                    Text("That's \(n * 4) beats a minute.").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                }
                Button { onNext() } label: { Label("See results", systemImage: "checkmark") }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("trialNext")
            }
        default:
            Button { onNext() } label: { Label("Next", systemImage: "forward.fill") }
                .buttonStyle(.blade)
        }
    }

    private func ring(_ value: Int, total: Int?) -> some View {
        let frac = total.map { $0 > 0 ? 1 - Double(value) / Double($0) : 1 } ?? 0
        return ZStack {
            RingGauge(value: total == nil ? 0 : frac, color: color, lineWidth: 12)
            Text(total == nil ? Fmt.clock(Double(value)) : "\(value)")
                .font(AppFont.display(total == nil ? 44 : 60, .heavy)).foregroundStyle(Theme.text).monospacedDigit()
        }
        .frame(width: 170, height: 170)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(total == nil ? "\(value) seconds" : "\(value) seconds left")
    }
}

/// A big target to tap once per rep, with fine-tuning buttons underneath.
private struct TapCounter: View {
    @Binding var value: Int
    var limit: Int
    var label: String

    var body: some View {
        VStack(spacing: 10) {
            Button {
                value = min(limit, value + 1)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                VStack(spacing: 2) {
                    Text("\(value)").font(AppFont.display(60, .heavy)).foregroundStyle(Theme.text).monospacedDigit()
                    Text("tap for each rep").font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                }
                .frame(width: 170, height: 170)
                .background(Circle().fill(ForgeStyle.ember.opacity(0.12)))
                .overlay(Circle().strokeBorder(ForgeStyle.ember.opacity(0.6), lineWidth: 2))
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label): \(value). Tap to add one.")
            .accessibilityIdentifier("tapCounter")
            HStack(spacing: 16) {
                Button { value = max(0, value - 1) } label: { Image(systemName: "minus") }
                    .buttonStyle(.bladeGhost).frame(width: 72)
                    .accessibilityLabel("\(label): minus one")
                Button { value = min(limit, value + 1) } label: { Image(systemName: "plus") }
                    .buttonStyle(.bladeGhost).frame(width: 72)
                    .accessibilityLabel("\(label): plus one")
            }
        }
    }
}
