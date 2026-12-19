import SwiftUI

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

enum ForgeStyle {
    static let ember = Color(hex: "#ff9a52")
}

enum ForgeFmt {
    static func steps(_ n: Int?) -> String { n.map { $0.formatted(.number) } ?? "—" }
    static let daysLabel = [2: "Two days", 3: "Three days", 4: "Four days", 5: "Five days"]
    static let variantLabel = ["wall": "Wall", "incline": "Incline", "knee": "Knee", "full": "Full"]
    static let variants = ["wall", "incline", "knee", "full"]
    /// The push-up version to suggest for a trial, from the current push level.
    static func defaultVariant(_ pushLevel: Int) -> String {
        pushLevel <= 1 ? "wall" : pushLevel == 2 ? "incline" : pushLevel == 3 ? "knee" : "full"
    }
    static func routineCode(_ m: Mission) -> String { m.structure?.routine ?? "forge_full_a" }
    static func shortName(_ name: String) -> String {
        name.hasPrefix("Forge: ") ? String(name.dropFirst(7)) : name
    }
}

/// Six little bars: where a movement sits on its ladder.
struct LevelPips: View {
    var level: Int
    var max = 6
    var color: Color = ForgeStyle.ember

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max, id: \.self) { i in
                Capsule().fill(i < level ? color : Color.white.opacity(0.12)).frame(width: 9, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(level) of \(max)")
    }
}

/// A row of equal buttons for picking one value (days a week, minutes, push-up version…).
struct ChoiceRow<T: Hashable>: View {
    var options: [T]
    @Binding var value: T
    var label: (T) -> String
    var color: Color = ForgeStyle.ember

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let on = value == option
                Button {
                    value = option
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(label(option))
                        .font(AppFont.display(15, .bold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundStyle(on ? Theme.space0 : Theme.text)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? color : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(on ? 1 : 0.35)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(option))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: - The Forge page

/// The Forge: the bodyweight-first program, movement levels, fitness trials and daily steps.
struct ForgeView: View {
    @Environment(AppModel.self) private var app
    @State private var state: ForgeState?
    @State private var error: Error?

    var body: some View {
        ScrollView {
            if let state {
                ForgeContent(f: state) { self.state = $0 }
            } else if let error {
                ErrorStateView(error: error) { await load() }.frame(minHeight: 400)
            } else {
                LoadingView(text: "Lighting the furnace…").frame(minHeight: 400)
            }
        }
        .refreshable { await load() }
        .screen("The Forge")
        .task(id: app.dataVersion) { await load() }
    }

    private func load() async {
        do {
            state = try await app.api.get("/forge")
            error = nil
        } catch {
            if state == nil { self.error = error }
            app.handle(error, silent: true)
        }
    }
}

private struct ForgeContent: View {
    let f: ForgeState
    var onUpdate: (ForgeState) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            hero
            if f.isBodyweight {
                ForgeActiveProgram(f: f)
            } else {
                ForgePitch(f: f, onUpdate: onUpdate)
            }
            ForgeLevelsSection(f: f)
            trials
            StepsPanel()
            freeSessions
            if f.isBodyweight {
                ForgeSettingsSection(f: f, onUpdate: onUpdate)
                ForgeReturnSection(f: f, onUpdate: onUpdate)
            }
        }
        .padding(Theme.gutter)
        .padding(.bottom, 24)
    }

    private var hero: some View {
        HStack(spacing: 14) {
            PlanetView(code: "forge", size: 76)
            VStack(alignment: .leading, spacing: 3) {
                Kicker(f.station.biome, color: ForgeStyle.ember)
                Text(f.isBodyweight ? "Bodyweight first" : "Bodyweight program")
                    .font(AppFont.display(24)).foregroundStyle(Theme.text)
                Text(f.isBodyweight ? "Your main program" : "Not active · your marathon plan leads")
                    .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(f.isBodyweight ? "forgeActive" : "forgePitch")
    }

    private var trials: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Fitness trials")
                Spacer()
                Text("\(f.counts.trials) logged").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
            }
            TrialHistoryView(trials: f.trials)
            if f.nextTrial == nil {
                Button { app.activeTrial = TrialLaunch() } label: {
                    Label(f.trials.isEmpty ? "Take your baseline trial" : "Take a trial now", systemImage: "gauge.with.needle")
                }
                .buttonStyle(.bladeGhost)
                .accessibilityIdentifier("takeTrial")
            }
        }
        .holo()
    }

    private var freeSessions: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Any-time sessions")
            Text("Extra sessions earn XP and count in your history. To tick off a planned session, start it from its card.")
                .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(f.routines) { r in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ForgeFmt.shortName(r.name)).font(AppFont.display(17)).foregroundStyle(Theme.text)
                        Spacer()
                        LevelPips(level: r.level ?? 1)
                    }
                    Text(r.summary).font(AppFont.body(13)).foregroundStyle(Theme.textDim).lineLimit(2)
                    Text("\(r.minutes) min · \(r.rounds ?? 0) rounds · \(r.moves?.count ?? r.exercises.count) moves")
                        .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                    Button { app.activeSession = SessionLaunch(code: r.code, level: r.level, forge: true) } label: {
                        Label("Start", systemImage: "play.fill")
                    }
                    .buttonStyle(.bladeSecondary)
                    .accessibilityIdentifier("startForge_\(r.code)")
                }
                .holo(padding: 14)
            }
        }
    }
}

// MARK: active program

private struct ForgeActiveProgram: View {
    let f: ForgeState
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let b = f.block { blockCard(b) }
            // Whichever comes first leads: the baseline trial, or the next session before a monthly trial.
            let trialFirst: Bool = trialLeads
            if trialFirst, let t = f.nextTrial { ForgeMissionCard(mission: t, routine: nil, today: f.today) }
            if let s = f.nextSession { ForgeMissionCard(mission: s.mission, routine: s.routine, today: f.today) }
            if !trialFirst, let t = f.nextTrial { ForgeMissionCard(mission: t, routine: nil, today: f.today) }
            if f.nextSession == nil && f.nextTrial == nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No Forge sessions left on the schedule.").font(AppFont.body(15)).foregroundStyle(Theme.text)
                    NavigationLink("Set up a new plan") { OnboardingView(recalibrate: true).navigationBarBackButtonHidden() }
                        .buttonStyle(.bladeGhost)
                }
                .holo()
            }
            if !f.week.missions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("This week")
                    ForEach(f.week.missions) { m in
                        NavigationLink { MissionDetailView(missionId: m.id, initial: m) } label: {
                            MissionRow(mission: m, units: app.units, today: f.today)
                        }
                        .buttonStyle(.plain)
                        if m.id != f.week.missions.last?.id { Divider().overlay(Theme.line) }
                    }
                    Button("Full plan with runs") { app.selectedTab = .missions }
                        .font(AppFont.body(14, .semibold))
                        .padding(.top, 2)
                }
                .holo(padding: 14)
            }
        }
    }

    private var trialLeads: Bool {
        guard let trial = f.nextTrial else { return false }
        guard let session = f.nextSession else { return true }
        return trial.date <= session.mission.date
    }

    private func blockCard(_ b: ForgeBlock) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Block \(b.number) · week \(b.week) of 4", color: ForgeStyle.ember)
                Spacer()
                Text("\(b.workSec)s on / \(b.restSec)s off").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
            }
            HStack(spacing: 8) {
                ForEach(1...4, id: \.self) { w in
                    let done = w < b.week
                    let now = w == b.week
                    Text(w == 4 ? "T" : "\(w)")
                        .font(AppFont.display(14, .bold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(now ? Theme.space0 : done ? ForgeStyle.ember : Theme.textFaint)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(now ? ForgeStyle.ember : done ? ForgeStyle.ember.opacity(0.15) : Color.white.opacity(0.04)))
                }
            }
            .accessibilityHidden(true)
            Text(b.week == 4
                 ? "Lighter week: one round fewer, then the monthly trial to move your levels."
                 : "Each week in a block works a little longer and rests a little less. Week 4 eases off and ends with a trial.")
                .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
            if b.start > f.today {
                Label("Your program starts \(Fmt.shortDate(b.start))\(f.nextTrial != nil ? " with a baseline trial" : "").", systemImage: "calendar")
                    .font(AppFont.body(14)).foregroundStyle(Theme.text)
            } else {
                HStack {
                    Text("This week").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                    Spacer()
                    Text("\(f.week.sessionsDone) of \(f.week.sessionsPlanned) sessions").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
                }
                BladeBar(value: f.week.sessionsPlanned > 0 ? Double(f.week.sessionsDone) / Double(f.week.sessionsPlanned) : 0, color: ForgeStyle.ember)
            }
        }
        .holo()
    }
}

/// A planned Forge session or trial, with the one button that matters.
struct ForgeMissionCard: View {
    var mission: Mission
    var routine: RoutineInfo?
    var today: String
    var compact = false
    @Environment(AppModel.self) private var app

    var body: some View {
        let m = mission
        let live = m.date == today && !m.isDone
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("\(m.isTrial ? "Fitness trial" : "Forge session") · \(Fmt.relativeDay(m.date, today: today))", color: ForgeStyle.ember)
                Spacer()
                Chip(text: "+\(m.xp) XP", color: Theme.gold)
            }
            HStack(alignment: .top, spacing: 12) {
                PortraitView(code: "brakka", size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.title).font(AppFont.display(20)).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !compact, let moves = routine?.moves {
                VStack(spacing: 6) {
                    ForEach(Array(moves.enumerated()), id: \.offset) { _, mv in
                        HStack {
                            Text(mv.name).font(AppFont.body(14)).foregroundStyle(Theme.text)
                            Spacer()
                            LevelPips(level: mv.level)
                        }
                    }
                }
            }
            if m.isDone {
                Label("Done", systemImage: "checkmark.seal.fill").font(AppFont.display(15)).foregroundStyle(Theme.ok)
            } else if m.status != "skipped" {
                HStack(spacing: 10) {
                    Button { start(m) } label: {
                        Label(m.isTrial ? "Start trial" : "Start session", systemImage: "play.fill")
                    }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier(m.isTrial ? "startTrial" : "startForgeSession")
                    NavigationLink { MissionDetailView(missionId: m.id, initial: m) } label: {
                        Image(systemName: "info.circle")
                    }
                    .buttonStyle(.bladeGhost)
                    .frame(width: 64)
                    .accessibilityLabel("Mission details")
                }
            }
        }
        .holo(hud: live, padding: 16, tint: live ? ForgeStyle.ember : nil)
    }

    private var detail: String {
        if mission.isTrial { return "Push-ups, 60-second squats, a plank hold and a step test. About 15 minutes." }
        if let r = routine {
            var parts = ["\(r.minutes) min"]
            if let n = r.rounds { parts.append("\(n) rounds") }
            if let w = r.workSec, let rest = r.restSec { parts.append("\(w)s on / \(rest)s off") }
            return parts.joined(separator: " · ")
        }
        return Fmt.humanDuration(Double(mission.targetDurationSec ?? 1800))
    }

    private func start(_ m: Mission) {
        if m.isTrial {
            app.activeTrial = TrialLaunch(workoutId: m.id)
        } else {
            app.activeSession = SessionLaunch(code: ForgeFmt.routineCode(m), level: routine?.level, workoutId: m.id, forge: true)
        }
    }
}

// MARK: pitch (marathon focus)

private struct ForgePitch: View {
    let f: ForgeState
    var onUpdate: (ForgeState) -> Void
    @Environment(AppModel.self) private var app
    @State private var draft: ForgeSettings
    @State private var confirm = false
    @State private var saving = false

    init(f: ForgeState, onUpdate: @escaping (ForgeState) -> Void) {
        self.f = f
        self.onUpdate = onUpdate
        _draft = State(initialValue: f.settings)
    }

    private var over: Bool { draft.days + draft.runs > f.options.maxWeekly }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    PortraitView(code: "brakka", size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Crew.get("brakka")?.name ?? "Forgemaster Brakka Vey").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                        Text("“Running's one tool. Out here we build the whole frame: legs, back, arms, core. Give me a few short sessions a week and I'll make you hard to break.”")
                            .font(AppFont.body(14).italic()).foregroundStyle(Theme.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Kicker("Bodyweight first", color: ForgeStyle.ember)
                VStack(alignment: .leading, spacing: 8) {
                    bullet("**\(draft.days) strength sessions a week**, \(draft.minutes) minutes each, no equipment. Each move has an easier and a harder version.")
                    bullet("**Progressive**: 4-week blocks that work a bit longer each week, then a lighter week.")
                    bullet("**Fitness trial every month** that moves your levels up the ladder.")
                    bullet("**Daily steps goal** that grows with you.")
                    bullet(draft.runs > 0 ? "**\(draft.runs) easy run\(draft.runs == 1 ? "" : "s") a week** keep your engine ticking." : "No runs scheduled; add some any time.")
                }
                Text(marathonNote).font(AppFont.body(13)).foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .holo()
            ForgeProgramEditor(options: f.options, draft: $draft)
            Button { confirm = true } label: {
                ZStack {
                    Label("Switch to bodyweight first", systemImage: "flame.fill").opacity(saving ? 0 : 1)
                    if saving { ProgressView().tint(.primary) }
                }
            }
            .buttonStyle(.blade)
            .disabled(!f.hasPlan || over || saving)
            .accessibilityIdentifier("switchToBodyweight")
            if !f.hasPlan {
                Text("Set up your plan first.").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
            }
        }
        .onChange(of: f.settings) { _, s in draft = s }
        .confirmationDialog("Switch to bodyweight first?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Switch") { Task { await save() } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Your upcoming marathon missions are replaced with \(draft.days) Forge sessions and \(draft.runs) easy run\(draft.runs == 1 ? "" : "s") a week, starting with a baseline fitness trial.")
        }
    }

    private var marathonNote: String {
        var text = "Your marathon plan pauses from today; past runs, XP and planets stay."
        if let race = f.marathon.raceDate {
            text += f.marathon.canSwitchBack
                ? " You can return to it while at least \(f.marathon.minWeeks) weeks remain before \(Fmt.shortDate(race))."
                : " Your race is under \(f.marathon.minWeeks + 1) weeks away, so switching back later means a new race date."
        }
        return text
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "flame.fill").font(.system(size: 10)).foregroundStyle(ForgeStyle.ember)
            Text(LocalizedStringKey(text)).font(AppFont.body(14)).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            let s: ForgeState = try await app.api.postJSON("/forge/settings", json: [
                "focus": "bodyweight", "days": draft.days, "runs": draft.runs, "minutes": draft.minutes, "jumps": draft.jumps,
            ], method: "PUT")
            onUpdate(s)
            app.show("Welcome to the Forge.")
            await app.didChangeData()
            if app.bodyweightFocus { app.selectedTab = .forge }
        } catch {
            app.handle(error)
        }
    }
}

// MARK: program settings

struct ForgeProgramEditor: View {
    var options: ForgeOptions
    @Binding var draft: ForgeSettings

    var body: some View {
        let over = draft.days + draft.runs > options.maxWeekly
        VStack(alignment: .leading, spacing: 14) {
            Kicker("Program")
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Strength sessions a week")
                ChoiceRow(options: options.days, value: $draft.days) { "\($0)" }
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Easy runs a week")
                ChoiceRow(options: options.runs, value: $draft.runs) { "\($0)" }
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Session length")
                ChoiceRow(options: options.minutes, value: $draft.minutes) { "\($0) min" }
            }
            Toggle(isOn: $draft.jumps) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Jumping moves at the top levels").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                    Text("Low-impact by default. Jumps only appear at level 6; turn off to keep a quiet version there too.")
                        .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(ForgeStyle.ember)
            if over {
                Label("Keep at least one full rest day: sessions plus runs can be \(options.maxWeekly) a week at most.", systemImage: "exclamationmark.triangle.fill")
                    .font(AppFont.body(13)).foregroundStyle(Theme.warn)
            }
            Text(summary)
                .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
        }
        .holo()
    }

    private var summary: String {
        let days = ForgeFmt.daysLabel[draft.days] ?? "\(draft.days) days"
        let runs = draft.runs > 0 ? " + \(draft.runs) run\(draft.runs == 1 ? "" : "s")" : ""
        let total = draft.days + draft.runs
        return "\(days) of strength\(runs) = \(total) training days, \(max(0, 7 - total)) rest."
    }
}

private struct ForgeSettingsSection: View {
    let f: ForgeState
    var onUpdate: (ForgeState) -> Void
    @Environment(AppModel.self) private var app
    @State private var draft: ForgeSettings

    init(f: ForgeState, onUpdate: @escaping (ForgeState) -> Void) {
        self.f = f
        self.onUpdate = onUpdate
        _draft = State(initialValue: f.settings)
    }

    var body: some View {
        let dirty = draft != f.settings
        let reshape = draft.days != f.settings.days || draft.runs != f.settings.runs || draft.minutes != f.settings.minutes
        VStack(alignment: .leading, spacing: 12) {
            ForgeProgramEditor(options: f.options, draft: $draft)
            if dirty {
                AsyncButton { await save() } label: { Text("Save program changes") }
                    .buttonStyle(.blade)
                    .disabled(draft.days + draft.runs > f.options.maxWeekly)
                if reshape {
                    Text("Upcoming sessions and runs are rescheduled from today. Done sessions stay.")
                        .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                }
                Button("Undo changes") { draft = f.settings }
                    .font(AppFont.body(14, .semibold))
                    .frame(maxWidth: .infinity)
            }
        }
        .onChange(of: f.settings) { _, s in draft = s }
    }

    private func save() async {
        do {
            let s: ForgeState = try await app.api.postJSON("/forge/settings", json: [
                "days": draft.days, "runs": draft.runs, "minutes": draft.minutes, "jumps": draft.jumps,
            ], method: "PUT")
            onUpdate(s)
            app.show("Program updated.")
            await app.didChangeData()
        } catch {
            app.handle(error)
        }
    }
}

private struct ForgeReturnSection: View {
    let f: ForgeState
    var onUpdate: (ForgeState) -> Void
    @Environment(AppModel.self) private var app
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker("Marathon plan")
            Text(text).font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
            if f.marathon.canSwitchBack {
                Button { confirm = true } label: { Label("Return to the marathon plan", systemImage: "flame") }
                    .buttonStyle(.bladeGhost)
                    .accessibilityIdentifier("returnToMarathon")
            } else {
                NavigationLink { OnboardingView(recalibrate: true).navigationBarBackButtonHidden() } label: {
                    Label("Choose a new race", systemImage: "calendar")
                }
                .buttonStyle(.bladeGhost)
            }
        }
        .holo()
        .confirmationDialog("Back to the marathon plan?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Switch back") { Task { await save() } }
            Button("Stay in the Forge", role: .cancel) {}
        } message: {
            Text("Upcoming Forge sessions are replaced with a marathon build to race day. Strength sessions stay available any time from the Forge.")
        }
    }

    private var text: String {
        guard let race = f.marathon.raceDate else { return "No race date set." }
        return f.marathon.canSwitchBack
            ? "Ready to make running the focus again? A fresh marathon plan builds from today to \(Fmt.shortDate(race)) (\(f.marathon.weeksToRace) weeks). Your Forge levels and trials stay."
            : "Your race on \(Fmt.shortDate(race)) is under \(f.marathon.minWeeks + 1) weeks away, too close for a full build. Pick a later race to switch back."
    }

    private func save() async {
        do {
            let s: ForgeState = try await app.api.postJSON("/forge/settings", json: ["focus": "marathon"], method: "PUT")
            onUpdate(s)
            app.show("Marathon plan is back on.")
            await app.didChangeData()
        } catch {
            app.handle(error)
        }
    }
}

// MARK: levels

private struct ForgeLevelsSection: View {
    let f: ForgeState
    @Environment(AppModel.self) private var app
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Movement levels")
                Spacer()
                Text("tap a move for its ladder").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
            }
            ForEach(f.levels) { lv in
                LevelRowView(level: lv, busy: busy) { await set(lv.pattern, $0) }
                if lv.id != f.levels.last?.id { Divider().overlay(Theme.line) }
            }
            Text("Trials move these by one rung at most. You can also step up or down here or during a session.")
                .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .holo()
    }

    private func set(_ pattern: String, _ level: Int) async {
        busy = true
        defer { busy = false }
        do {
            let _: ForgeLevelsResponse = try await app.api.postJSON("/forge/levels", json: ["pattern": pattern, "level": level], method: "PATCH")
            app.dataVersion += 1
        } catch {
            app.handle(error)
        }
    }
}

private struct LevelRowView: View {
    var level: ForgeLevel
    var busy: Bool
    var onChange: (Int) async -> Void
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Kicker(level.name)
                        Text(level.exercise.name).font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(open ? "Hides the ladder" : "Shows the ladder")
                LevelPips(level: level.level)
                stepButton("minus", enabled: level.level > 1, label: "Easier \(level.name.lowercased()) exercise") { await onChange(level.level - 1) }
                stepButton("plus", enabled: level.level < 6, label: "Harder \(level.name.lowercased()) exercise") { await onChange(level.level + 1) }
            }
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(level.ladder) { r in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(r.level)")
                                .font(AppFont.display(13, .bold))
                                .frame(width: 24, height: 24)
                                .foregroundStyle(r.level == level.level ? Theme.space0 : r.level < level.level ? ForgeStyle.ember : Theme.textFaint)
                                .background(Circle().fill(r.level == level.level ? ForgeStyle.ember : Color.white.opacity(0.06)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Text(r.name).bold())\(r.perSide == true ? " · each side" : "")\(r.jump == true ? " · jumping" : "")")
                                    .font(AppFont.body(14)).foregroundStyle(Theme.text)
                                Text(r.cue).font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(.leading, 4)
            }
        }
    }

    private func stepButton(_ icon: String, enabled: Bool, label: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold))
                .frame(width: 34, height: 34)
                .foregroundStyle(Theme.text)
                .background(Circle().fill(Color.white.opacity(0.06)))
                .overlay(Circle().strokeBorder(Theme.lineStrong))
        }
        .buttonStyle(.plain)
        .disabled(busy || !enabled)
        .opacity(busy || !enabled ? 0.4 : 1)
        .accessibilityLabel(label)
    }
}

// MARK: trials

struct TrialHistoryView: View {
    var trials: [TrialRecord]

    var body: some View {
        if let latest = trials.first {
            let prev = trials[safe: 1]
            let same = prev?.pushupVariant == latest.pushupVariant
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    StatTile(label: "\(ForgeFmt.variantLabel[latest.pushupVariant] ?? "") push-ups",
                             value: "\(latest.pushups)\(same ? delta(latest.pushups, prev?.pushups) : "")")
                    StatTile(label: "Squats in 60 s", value: "\(latest.squats)\(delta(latest.squats, prev?.squats))")
                }
                HStack(spacing: 12) {
                    StatTile(label: "Plank hold", value: "\(latest.plankSec)s\(delta(latest.plankSec, prev?.plankSec, unit: "s"))")
                    StatTile(label: "Pulse after steps", value: latest.recoveryHr.map(String.init) ?? "—",
                             unit: latest.recoveryHr != nil ? "bpm" : nil)
                }
                Text("Latest: \(Fmt.shortDate(latest.date))\(latest.baseline ? " · baseline" : ""). A lower pulse after the step test means a fitter heart.")
                    .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                if trials.count > 1 {
                    DisclosureGroup {
                        VStack(spacing: 6) {
                            ForEach(trials) { t in
                                HStack {
                                    Text(Fmt.shortDate(t.date)).frame(width: 64, alignment: .leading)
                                    Text("\(t.pushups) \(t.pushupVariant)").frame(maxWidth: .infinity, alignment: .leading)
                                    Text("\(t.squats) sq").frame(width: 48, alignment: .trailing)
                                    Text("\(t.plankSec)s").frame(width: 52, alignment: .trailing)
                                    Text(t.recoveryHr.map(String.init) ?? "—").frame(width: 36, alignment: .trailing)
                                }
                                .font(AppFont.body(13)).foregroundStyle(Theme.textDim).monospacedDigit()
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        Text("All trials").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
                    }
                    .tint(Theme.textDim)
                }
            }
        } else {
            Text("No trials yet. Your first one sets your starting levels.")
                .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
        }
    }

    private func delta(_ a: Int, _ b: Int?, unit: String = "") -> String {
        guard let b, a != b else { return "" }
        return " (\(a > b ? "+" : "")\(a - b)\(unit))"
    }
}

// MARK: dashboard teaser and settings

/// "Bodyweight first" pitch shown on the command deck while the marathon plan is the focus.
struct ForgeTeaserCard: View {
    var body: some View {
        NavigationLink { ForgeView() } label: {
            HStack(spacing: 12) {
                PortraitView(code: "brakka", size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Kicker("The Forge", color: ForgeStyle.ember)
                    Text("Bodyweight program").font(AppFont.display(17)).foregroundStyle(Theme.text)
                    Text("Strength sessions that grow with you, a fitness trial every month and a daily steps goal.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim).lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
            }
            .holo(padding: 14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("forgeTeaser")
    }
}

/// Settings › Training focus.
struct TrainingFocusSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Section {
            LabeledContent("Main program", value: app.bodyweightFocus ? "Bodyweight first" : "Marathon")
            NavigationLink { ForgeView() } label: {
                Label(app.bodyweightFocus ? "Open the Forge" : "Explore the Forge", systemImage: "flame")
            }
            .accessibilityIdentifier("exploreForge")
        } header: { Text("Training focus") } footer: {
            Text(app.bodyweightFocus
                 ? "Bodyweight sessions lead, with a few easy runs. Switch back to the marathon plan from the Forge."
                 : "Make bodyweight strength your main program: progressive sessions, a monthly fitness trial and a daily steps goal. Your marathon plan pauses until you switch back.")
        }
    }
}
