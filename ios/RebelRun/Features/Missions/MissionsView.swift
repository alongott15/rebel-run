import SwiftUI

/// The whole campaign, week by week.
struct MissionsView: View {
    @Environment(AppModel.self) private var app
    @State private var plan = Remote<Plan>("/plan")
    @State private var expanded: Set<Int> = []
    @State private var recalibrate = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                RemoteView(remote: plan) { p in content(p) }
            }
            .refreshable { await plan.refresh() }
            .onChange(of: plan.value?.id) { _, _ in
                if let w = currentWeek { expanded.insert(w); proxy.scrollTo(w, anchor: .top) }
            }
        }
        .screen("Missions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { recalibrate = true } label: { Label("Recalibrate plan", systemImage: "slider.horizontal.3") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .fullScreenCover(isPresented: $recalibrate) {
            OnboardingView(recalibrate: true) { Task { await plan.refresh() } }
                .environment(app)
        }
        .task(id: app.dataVersion) { await plan.refresh() }
    }

    private var weeks: [(Int, [Mission])] {
        guard let p = plan.value else { return [] }
        return Dictionary(grouping: p.workouts, by: \.weekIndex).sorted { $0.key < $1.key }
    }

    private func weekSubtitle(planet: String, missions: [Mission], summary: WeekSummary?, start: String, units: Units) -> String {
        var text = "\(PlanetInfo.name(planet)) · \(Fmt.shortDate(missions.first?.date ?? start))"
        if planet == "forge" {
            let sessions = missions.filter { $0.isForge && !$0.isTrial }.count
            let runs = missions.filter(\.isRun).count
            text += " · \(sessions) session\(sessions == 1 ? "" : "s") · \(runs) run\(runs == 1 ? "" : "s")"
        } else if let summary {
            text += " · \(Fmt.dist(summary.km, units, digits: 0)) \(Fmt.unit(units))"
        }
        return text
    }

    private var currentWeek: Int? {
        let today = app.dashboard?.today ?? Fmt.isoDate(Date())
        return plan.value?.workouts.first(where: { $0.date >= today })?.weekIndex
    }

    @ViewBuilder
    private func content(_ p: Plan) -> some View {
        let units = app.units
        let today = app.dashboard?.today ?? Fmt.isoDate(Date())
        LazyVStack(alignment: .leading, spacing: 12) {
            if app.bodyweightFocus {
                let ahead = p.workouts.filter { $0.date >= today && !$0.isDone && $0.status != "skipped" }
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("The Forge program", color: Color(hex: "#ff9a52"))
                    HStack {
                        StatTile(label: "Sessions ahead", value: "\(ahead.filter { $0.isForge && !$0.isTrial }.count)")
                        StatTile(label: "Runs ahead", value: "\(ahead.filter(\.isRun).count)")
                        StatTile(label: "Next trial", value: ahead.first(where: \.isTrial).map { Fmt.shortDate($0.date) } ?? "—")
                    }
                }
                .holo(hud: true)
            } else {
                HStack {
                    StatTile(label: "Weeks", value: "\(p.weeks)")
                    StatTile(label: "Race", value: Fmt.shortDate(p.raceDate))
                    StatTile(label: "Peak long", value: Fmt.distShort(p.summary.peakLongRunKm, units), unit: Fmt.unit(units))
                }
                .holo(hud: true)
            }
            ForEach(weeks, id: \.0) { week, missions in
                let summary = p.summary.weekly.first { $0.week == week + 1 } ?? p.summary.weekly.first { $0.week == week }
                let planet = missions.first?.planet ?? "dunerra"
                let counted = missions.filter { $0.isRun || $0.isForge }
                let done = counted.filter(\.isDone).count
                let total = counted.count
                let forgeWeek = planet == "forge"
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        withAnimation(.snappy) {
                            if expanded.contains(week) { expanded.remove(week) } else { expanded.insert(week) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            PlanetView(code: planet, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("Week \(week + 1)").font(AppFont.display(17)).foregroundStyle(Theme.text)
                                    if week == currentWeek { Chip(text: "Now", color: Theme.gold) }
                                    if !forgeWeek && summary?.cutback == true { Chip(text: "Recovery", color: Color(hex: "#8fdcff")) }
                                    if missions.contains(where: \.isTrial) { Chip(text: "Trial", color: Color(hex: "#ff9a52")) }
                                }
                                Text(weekSubtitle(planet: planet, missions: missions, summary: summary, start: p.startDate, units: units))
                                    .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            }
                            Spacer()
                            Text("\(done)/\(total)").font(AppFont.display(14)).foregroundStyle(done == total && total > 0 ? Theme.ok : Theme.textFaint)
                            Image(systemName: "chevron.down").rotationEffect(.degrees(expanded.contains(week) ? 180 : 0))
                                .foregroundStyle(Theme.textFaint)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if expanded.contains(week) {
                        ForEach(missions) { m in
                            NavigationLink { MissionDetailView(missionId: m.id, initial: m) } label: {
                                MissionRow(mission: m, units: units, today: today)
                            }
                            .buttonStyle(.plain)
                            if m.id != missions.last?.id { Divider().overlay(Theme.line) }
                        }
                    }
                }
                .holo(padding: 14, tint: week == currentWeek ? Theme.blade(app.blade) : nil)
                .id(week)
            }
        }
        .padding(Theme.gutter)
    }
}

struct MissionDetailView: View {
    var missionId: String
    var initial: Mission?
    @Environment(AppModel.self) private var app
    @State private var mission: Mission?
    @State private var moving = false
    @State private var newDate = Date()

    var body: some View {
        ScrollView {
            if let m = mission ?? initial { content(m) } else { LoadingView() }
        }
        .screen()
        .task(id: app.dataVersion) {
            if let m: Mission = try? await app.api.get("/workouts/\(missionId)") { mission = m }
        }
        .sheet(isPresented: $moving) { moveSheet }
    }

    @ViewBuilder
    private func content(_ m: Mission) -> some View {
        let units = app.units
        let ally = m.planet == "forge" ? Crew.get("brakka") : Crew.ally(of: m.planet)
        let boss = Crew.boss(of: m.planet)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Chip(text: Fmt.kind(m.kind), color: m.isBoss ? Theme.danger : Theme.blade(app.blade), icon: KindIcon.symbol(m.kind))
                    Chip(text: Fmt.longDate(m.date), color: Theme.textDim)
                }
                Text(m.title).font(AppFont.display(28)).foregroundStyle(Theme.text)
                Text(Fmt.missionTarget(m, units)).font(AppFont.display(18, .semibold)).foregroundStyle(Theme.blade(app.blade))
                HStack(spacing: 12) {
                    Label("+\(m.xp) XP", systemImage: "star.fill").foregroundStyle(Theme.gold)
                    Label(m.intensity.capitalized, systemImage: "gauge.with.dots.needle.33percent").foregroundStyle(Theme.textDim)
                }
                .font(AppFont.body(14, .medium))
            }

            if m.isBoss, let boss {
                HStack(spacing: 14) {
                    PortraitView(code: boss.code, size: 68)
                    VStack(alignment: .leading, spacing: 4) {
                        Kicker("Boss fight", color: Theme.danger)
                        Text(boss.name).font(AppFont.display(19)).foregroundStyle(Theme.text)
                        Text("“\(boss.intro ?? boss.quote)”").font(AppFont.body(14).italic()).foregroundStyle(Theme.textDim)
                    }
                }
                .holo(hud: true, tint: Theme.danger)
            }

            VStack(alignment: .leading, spacing: 8) {
                Kicker("Briefing")
                Text(m.briefing).font(AppFont.body(16)).foregroundStyle(Theme.text)
            }
            .holo()

            VStack(alignment: .leading, spacing: 8) {
                Kicker("Instructions")
                Text(m.instructions).font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                let tl = Intervals.timeline(m.structure)
                if !tl.isEmpty {
                    Divider().overlay(Theme.line).padding(.vertical, 4)
                    ForEach(Array(tl.enumerated()), id: \.offset) { _, phase in
                        HStack {
                            Circle().fill(color(for: phase.kind)).frame(width: 8, height: 8)
                            Text(phase.label + (phase.rep.map { r in (phase.reps ?? 1) > 1 ? " \(r)/\(phase.reps!)" : "" } ?? ""))
                                .font(AppFont.body(14)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(phase.end.map { Fmt.clock($0 - phase.start) } ?? "open")
                                .font(AppFont.display(14)).foregroundStyle(Theme.textDim).monospacedDigit()
                        }
                    }
                }
            }
            .holo()

            if let paces = app.dashboard?.plan?.paces, m.isRun {
                let range: [Double]? = {
                    switch m.kind {
                    case "long": return paces.long
                    case "tempo": return paces.tempo
                    case "intervals", "hills", "fartlek": return paces.interval
                    case "race": return [paces.marathon, paces.marathon]
                    default: return paces.easy
                    }
                }()
                if let range {
                    HStack {
                        Kicker("Target pace")
                        Spacer()
                        Text("\(Fmt.paceRange(range, units)) \(Fmt.paceUnit(units))").font(AppFont.display(16)).foregroundStyle(Theme.text)
                    }
                    .holo(padding: 14)
                }
            }

            if let ally, !m.isBoss {
                HStack(alignment: .top, spacing: 12) {
                    PortraitView(code: ally.code, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ally.name).font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
                        Text("“\(Crew.fill(Crew.pick(ally.start, seed: m.date.unicodeScalars.reduce(0) { $0 + Int($1.value) }) ?? ally.quote, name: app.user?.displayName ?? ""))”")
                            .font(AppFont.body(14).italic()).foregroundStyle(Theme.textDim)
                    }
                }
                .holo(padding: 14)
            }

            if let run = m.run {
                NavigationLink { RunDetailView(runId: run.id) } label: {
                    HStack {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.ok)
                        Text("Logged \(Fmt.dist(run.distanceKm, units)) \(Fmt.unit(units)) in \(Fmt.clock(Double(run.durationSec)))")
                            .font(AppFont.body(15, .medium)).foregroundStyle(Theme.text)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                    }
                    .holo(padding: 14)
                }
                .buttonStyle(.plain)
            }

            actions(m)
        }
        .padding(Theme.gutter)
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private func actions(_ m: Mission) -> some View {
        VStack(spacing: 12) {
            if m.status == "skipped" {
                AsyncButton { await act(m, ["status": "planned"], "Mission restored.") } label: { Text("Restore mission") }
                    .buttonStyle(.bladeGhost)
            } else if m.isForge {
                let done = m.status == "done"
                if !done {
                    Button {
                        if m.isTrial {
                            app.activeTrial = TrialLaunch(workoutId: m.id)
                        } else {
                            app.activeSession = SessionLaunch(code: ForgeFmt.routineCode(m), workoutId: m.id, forge: true)
                        }
                    } label: {
                        Label(m.isTrial ? "Start the fitness trial" : "Start Forge session", systemImage: "play.fill")
                    }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier(m.isTrial ? "startTrial" : "startForgeSession")
                }
                if m.isTrial {
                    if done {
                        NavigationLink { ForgeView() } label: { Label("See your trial results", systemImage: "gauge.with.needle") }
                            .buttonStyle(.bladeGhost)
                    }
                } else {
                    AsyncButton { await act(m, ["status": done ? "planned" : "done"], done ? "Marked as not done." : "Forge session complete!") } label: {
                        Label(done ? "Mark as not done" : "Already done it? Mark complete", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                    }
                    .buttonStyle(.bladeGhost)
                }
            } else if !m.isRun {
                let done = m.status == "done"
                if !done {
                    Button { app.activeSession = guidedSession(for: m) } label: {
                        Label("Start guided session (bodyweight)", systemImage: "play.fill")
                    }
                    .buttonStyle(.blade)
                    .accessibilityIdentifier("startGuidedStrength")
                }
                AsyncButton { await act(m, ["status": done ? "planned" : "done"], done ? "Marked as not done." : "Droid maintenance complete!") } label: {
                    Label(done ? "Mark as not done" : "Already done it? Mark complete", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                }
                .buttonStyle(.bladeGhost)
            } else if m.canLaunch {
                Button { app.activeRun = RunLaunch(mission: m) } label: { Label("Launch mission", systemImage: "play.fill") }
                    .buttonStyle(BladeButtonStyle(kind: m.isBoss ? .gold : .primary))
                NavigationLink { LogRunView(mission: m) } label: { Label("Log it manually", systemImage: "square.and.pencil") }
                    .buttonStyle(.bladeGhost)
            }
            if !m.isDone && m.status != "skipped" {
                HStack(spacing: 12) {
                    Button {
                        newDate = Fmt.parseDate(m.date)
                        moving = true
                    } label: { Label("Move", systemImage: "calendar") }
                    .buttonStyle(.bladeGhost)
                    AsyncButton { await act(m, ["status": "skipped"], "Mission skipped. No penalty — fly the next one.") } label: {
                        Label("Skip", systemImage: "forward")
                    }
                    .buttonStyle(.bladeGhost)
                }
            }
        }
    }

    private var moveSheet: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Missions can move up to a week, but not into the past or past race day.")
                    .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                DatePicker("New date", selection: $newDate, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                AsyncButton {
                    if let m = mission ?? initial {
                        moving = false
                        await act(m, ["date": Fmt.isoDate(newDate)], "Mission rescheduled.")
                    }
                } label: { Text("Move mission") }
                .buttonStyle(.blade)
                Spacer()
            }
            .padding(Theme.gutter)
            .screen("Move mission")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { moving = false } } }
        }
        .presentationDetents([.large])
    }

    /// Today's suggested strength routine when it's this mission, otherwise routine A at the recommended level.
    private func guidedSession(for m: Mission) -> SessionLaunch {
        if let s = app.dashboard?.sessionSuggestion, s.workoutId == m.id {
            return SessionLaunch(code: s.routine.code, level: s.routine.level, workoutId: m.id)
        }
        return SessionLaunch(code: "strength_a", workoutId: m.id)
    }

    private func act(_ m: Mission, _ body: [String: Any], _ message: String) async {
        do {
            let updated: Mission = try await app.api.postJSON("/workouts/\(m.id)", json: body, method: "PATCH")
            mission = updated
            app.show(message)
            await app.didChangeData()
        } catch { app.handle(error) }
    }

    private func color(for kind: String) -> Color {
        switch kind {
        case "walk", "jog", "warmup", "cooldown": return Color(hex: "#8fdcff")
        case "fast", "hill": return Theme.danger
        case "free": return Theme.textFaint
        default: return Theme.blade(app.blade)
        }
    }
}
