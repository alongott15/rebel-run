import SwiftUI

/// Command deck: today's mission, rank, med-bay, weekly progress and the droid.
struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @State private var showScan = false

    var body: some View {
        ScrollView {
            if let d = app.dashboard, let user = app.user {
                content(d, user)
            } else if let e = app.dashboardError {
                ErrorStateView(error: e) { await app.refreshDashboard() }.frame(minHeight: 400)
            } else {
                LoadingView().frame(minHeight: 400)
            }
        }
        .refreshable { await app.refreshDashboard() }
        .screen()
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("REBEL RUN").font(AppFont.display(17, .heavy)).tracking(3).foregroundStyle(Theme.text)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { app.activeRun = RunLaunch(mission: nil) } label: { Image(systemName: "figure.run.circle.fill") }
                    .accessibilityLabel("Free run")
            }
        }
        .sheet(isPresented: $showScan) { MedBayScanSheet() }
        .task { if app.dashboard == nil { await app.refreshDashboard() } }
    }

    @ViewBuilder
    private func content(_ d: Dashboard, _ user: User) -> some View {
        let units = user.profile.units
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Fmt.greeting()), \(user.firstName)").font(AppFont.display(26)).foregroundStyle(Theme.text)
                Text(d.loadout.titleName).font(AppFont.body(14, .medium)).foregroundStyle(Theme.blade(app.blade))
            }
            .padding(.top, 4)

            ExpiryBanner()

            if let report = d.report, !report.seen { ReportDashCard(teaser: report) }

            if let plan = d.plan {
                let forgeToday = d.todayMissions.filter { $0.isForge && $0.status != "skipped" }
                ForEach(forgeToday) { m in
                    ForgeMissionCard(mission: m,
                                     routine: d.sessionSuggestion?.workoutId == m.id ? d.sessionSuggestion?.routine : nil,
                                     today: d.today)
                }
                if forgeToday.isEmpty || d.todayMissions.contains(where: \.isRun) {
                    todayCard(d, plan: plan, units: units)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No flight plan").font(AppFont.display(20)).foregroundStyle(Theme.text)
                    Text("Your previous campaign has ended. Plot a new route to keep training.")
                        .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    NavigationLink("Plan a new campaign") { OnboardingView(recalibrate: true).navigationBarBackButtonHidden() }
                        .buttonStyle(.blade)
                }
                .holo(hud: true)
            }

            if let city = d.weather?.name { RunTimingCard(city: city) }

            DroidBubble(text: Droid.message(d, name: user.displayName), skin: d.loadout.droid)

            MedBayCard(recovery: d.recovery) { showScan = true }

            if d.isBodyweightFocus || d.steps != nil { StepsDashCard(card: d.steps, today: d.today) }

            if let bodyCard = d.body { BodyDashCard(card: bodyCard) }

            if let suggestion = d.sessionSuggestion,
               !d.todayMissions.contains(where: { $0.isForge && $0.id == suggestion.workoutId }) {
                SessionSuggestionCard(suggestion: suggestion)
            }

            if !d.isBodyweightFocus { ForgeTeaserCard() }

            rankCard(d.game)

            weekCard(d, units: units)

            if let report = d.report, report.seen { ReportDashCard(teaser: report) }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker("Streak")
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(d.game.streak.current)").font(AppFont.display(28)).foregroundStyle(Theme.gold)
                        Text(d.game.streak.current == 1 ? "week" : "weeks").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    Text("Best \(d.game.streak.best)").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                }
                .holo(padding: 14)
                VStack(alignment: .leading, spacing: 6) {
                    Kicker("Credits")
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "seal.fill").foregroundStyle(Theme.gold).font(.system(size: 16))
                        Text("\(d.game.credits.balance)").font(AppFont.display(28)).foregroundStyle(Theme.text)
                    }
                    if app.bodyweightFocus {
                        NavigationLink("Visit hangar") { GalaxyView() }
                            .font(AppFont.body(12, .semibold))
                    } else {
                        Button("Visit hangar") { app.selectedTab = .galaxy }
                            .font(AppFont.body(12, .semibold))
                    }
                }
                .holo(padding: 14)
            }

            HeatGauge(heat: d.game.heat, units: units).holo()

            if let plan = d.plan {
                Button { app.selectedTab = plan.planet.code == "forge" && app.bodyweightFocus ? .forge : .galaxy } label: {
                    HStack(spacing: 14) {
                        PlanetView(code: plan.planet.code, size: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Kicker(plan.planet.code == "forge" ? "Bodyweight program · \(plan.planet.biome)" : "Current world · \(Fmt.phaseName(plan.phase))")
                            Text(plan.planet.name).font(AppFont.display(20)).foregroundStyle(Color(hex: plan.planet.color))
                            Text(plan.planet.lore).font(AppFont.body(13)).foregroundStyle(Theme.textDim).lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                    }
                    .holo(padding: 14)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Kicker("Droid tip")
                Text(Droid.dailyTip(d.today)).font(AppFont.body(14)).foregroundStyle(Theme.textDim)
            }
            .holo(padding: 14)
        }
        .padding(Theme.gutter)
        .padding(.bottom, 20)
    }

    // MARK: cards

    @ViewBuilder
    private func todayCard(_ d: Dashboard, plan: DashPlan, units: Units) -> some View {
        let bodyweight = d.isBodyweightFocus
        let today = d.todayMissions.first(where: \.isRun) ?? d.todayMissions.first(where: { !$0.isForge })
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if bodyweight {
                    Kicker("The Forge · bodyweight first", color: Color(hex: "#ff9a52"))
                } else {
                    Kicker(plan.daysToRace > 0 ? "\(plan.daysToRace) days to \(plan.raceName ?? "race day")" : "Race day", color: Theme.gold)
                }
                Spacer()
                if !bodyweight { Chip(text: "Week \(plan.weekIndex + 1)/\(plan.weeks)", color: Theme.blade(app.blade)) }
            }
            if let m = today {
                NavigationLink { MissionDetailView(missionId: m.id, initial: m) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Kicker(m.isBoss ? "Boss fight · today" : "Today's mission", color: m.isBoss ? Theme.danger : Theme.textDim)
                        Text(m.title).font(AppFont.display(24)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                        Text(Fmt.missionTarget(m, units)).font(AppFont.body(16, .medium)).foregroundStyle(Theme.blade(app.blade))
                        Text(m.briefing).font(AppFont.body(14)).foregroundStyle(Theme.textDim).lineLimit(3).multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
                if m.canLaunch {
                    Button { app.activeRun = RunLaunch(mission: m) } label: { Label("Launch mission", systemImage: "play.fill") }
                        .buttonStyle(BladeButtonStyle(kind: m.isBoss ? .gold : .primary))
                } else if m.isDone {
                    Label("Mission complete", systemImage: "checkmark.seal.fill").font(AppFont.display(16)).foregroundStyle(Theme.ok)
                }
            } else {
                Text(bodyweight ? "Rest day" : "Med-bay day").font(AppFont.display(24)).foregroundStyle(Theme.text)
                Text(bodyweight
                     ? "No session today. Muscles grow on rest days: get your steps in, stretch, hydrate, sleep."
                     : "Rest is part of the plan. Your legs rebuild stronger today.")
                    .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                if let next = d.nextMission {
                    NavigationLink { MissionDetailView(missionId: next.id, initial: next) } label: {
                        MissionRow(mission: next, units: units, today: d.today).holo(padding: 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .holo(hud: true, padding: 18, tint: (today?.isBoss ?? false) ? Theme.danger : nil)
    }

    private func rankCard(_ g: DashGame) -> some View {
        HStack(spacing: 14) {
            RankEmblem(index: g.rank.index, size: 58)
            VStack(alignment: .leading, spacing: 6) {
                Kicker("Rank")
                Text(g.rank.name).font(AppFont.display(20)).foregroundStyle(g.legend ? Theme.gold : Theme.text)
                BladeBar(value: g.rank.progress)
                HStack {
                    Text("\(g.xp) XP").font(AppFont.body(12, .semibold)).foregroundStyle(Theme.textDim)
                    Spacer()
                    if let next = g.rank.nextName, let t = g.rank.nextThreshold {
                        Text("\(t - g.xp) to \(next)").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                    }
                }
            }
        }
        .holo()
    }

    static func weekBreakdown(forgeDone: Int, forgePlanned: Int, runsDone: Int, runs: Int) -> String {
        var parts = [forgePlanned > 0 ? "\(forgeDone) / \(forgePlanned) Forge sessions" : "No Forge sessions this week"]
        if runs > 0 { parts.append("\(runsDone) / \(runs) run\(runs == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    private func weekCard(_ d: Dashboard, units: Units) -> some View {
        let bodyweight = d.isBodyweightFocus
        let forgeDone = d.week.forgeDone ?? 0, forgePlanned = d.week.forgePlanned ?? 0
        let runsDone = d.week.missions.filter { $0.isRun && $0.isDone }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("This week").font(AppFont.display(18)).foregroundStyle(Theme.text)
                Spacer()
                if bodyweight {
                    Text("\(forgeDone + runsDone)/\(forgePlanned + d.week.runMissions) missions")
                        .font(AppFont.display(15)).foregroundStyle(Theme.textDim).monospacedDigit()
                } else {
                    Text("\(Fmt.dist(d.week.kmDone, units)) / \(Fmt.dist(d.week.kmPlanned, units)) \(Fmt.unit(units))")
                        .font(AppFont.display(15)).foregroundStyle(Theme.textDim).monospacedDigit()
                }
            }
            if bodyweight {
                let total = forgePlanned + d.week.runMissions
                BladeBar(value: total > 0 ? Double(forgeDone + runsDone) / Double(total) : 0, color: Color(hex: "#ff9a52"))
                Text(Self.weekBreakdown(forgeDone: forgeDone, forgePlanned: forgePlanned, runsDone: runsDone, runs: d.week.runMissions))
                    .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
            } else {
                BladeBar(value: d.week.kmPlanned > 0 ? d.week.kmDone / d.week.kmPlanned : 0)
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let date = Fmt.addDays(d.week.start, i)
                    let ms = d.week.missions.filter { $0.date == date }
                    let m = ms.first(where: \.isForge) ?? ms.first(where: \.isRun) ?? ms.first
                    VStack(spacing: 6) {
                        Text(String(Fmt.dayNames[i].prefix(1))).font(AppFont.display(12, .semibold))
                            .foregroundStyle(date == d.today ? Theme.gold : Theme.textFaint)
                        ZStack {
                            Circle().fill(Color.white.opacity(0.05))
                            if let m {
                                let status = KindIcon.status(m.status)
                                Image(systemName: m.isDone ? status.icon : KindIcon.symbol(m.kind))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(m.isDone ? status.color : (m.isBoss ? Theme.danger : Theme.textDim))
                            }
                        }
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(date == d.today ? Theme.gold : .clear, lineWidth: 1.5))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Fmt.dayNamesLong[i]): \(m?.title ?? "rest")\(m.map { ", \($0.status)" } ?? "")")
                }
            }
        }
        .holo()
    }
}

/// Training-load "reactor heat" gauge (acute vs chronic load).
struct HeatGauge: View {
    var heat: Heat
    var units: Units

    private var info: (title: String, text: String, color: Color) {
        switch heat.level {
        case "hot": return ("Overheating", "Load jumped well above your usual. Keep things easy.", Theme.danger)
        case "warm": return ("Running warm", "Load is climbing. Fine for a week, watch it.", Theme.warn)
        case "optimal": return ("Optimal", "Load is building at a healthy rate.", Theme.ok)
        case "cooling": return ("Cooling", "Volume dipped below your usual.", Color(hex: "#8fdcff"))
        default: return ("Cool", "Building up gently.", Theme.textDim)
        }
    }

    var body: some View {
        let info = self.info
        HStack(spacing: 14) {
            ZStack {
                RingGauge(value: min(1, heat.ratio / 2), color: info.color, lineWidth: 8)
                Text(String(format: "%.1f×", heat.ratio)).font(AppFont.display(13)).foregroundStyle(Theme.text)
            }
            .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Kicker("Reactor heat")
                Text(info.title).font(AppFont.display(17)).foregroundStyle(info.color)
                Text(info.text).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                Text("7 days \(Fmt.dist(heat.acuteKm, units)) \(Fmt.unit(units)) · 28-day avg \(Fmt.dist(heat.chronicKm, units)) \(Fmt.unit(units))/wk")
                    .font(AppFont.body(11)).foregroundStyle(Theme.textFaint)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
