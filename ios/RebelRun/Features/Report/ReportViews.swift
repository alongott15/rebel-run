import SwiftUI

/// Dashboard card announcing the weekly mission report (big when new, a slim row once read).
struct ReportDashCard: View {
    var teaser: ReportTeaser
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationLink { WeeklyReportView() } label: {
            if teaser.seen {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass").foregroundStyle(Theme.textFaint)
                    Text("Weekly report · \(ReportFormat.range(teaser.start, teaser.end)) · \(teaser.headline)")
                        .font(AppFont.body(14)).foregroundStyle(Theme.textDim).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                }
                .holo(padding: 12)
            } else {
                HStack(spacing: 14) {
                    PortraitView(code: teaser.speaker, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Kicker("Incoming transmission · \(ReportFormat.range(teaser.start, teaser.end))", color: Theme.blade(app.blade))
                        Text(teaser.headline).font(AppFont.display(20)).foregroundStyle(Theme.text)
                        Text("\(Crew.get(teaser.speaker)?.name ?? "Command") has your weekly mission report.")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                }
                .holo(hud: true, padding: 14)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reportCard")
    }
}

enum ReportFormat {
    /// "7–13 Dec", or "28 Dec – 3 Jan" across months.
    static func range(_ start: String, _ end: String) -> String {
        let s = Fmt.parseDate(start), e = Fmt.parseDate(end)
        let cal = Fmt.calendar
        let month = { (d: Date) in d.formatted(.dateTime.month(.abbreviated)) }
        let day = { (d: Date) in cal.component(.day, from: d) }
        return cal.component(.month, from: s) == cal.component(.month, from: e)
            ? "\(day(s))–\(day(e)) \(month(e))"
            : "\(day(s)) \(month(s)) – \(day(e)) \(month(e))"
    }

    static func bodyLine(_ b: WeeklyReport.Body) -> String? {
        guard b.weighIns > 0 else { return nil }
        var s = "\(b.weighIns) weigh-in\(b.weighIns == 1 ? "" : "s")"
        if let dir = b.direction {
            s += " · trend " + (dir == "flat" ? "holding steady" : dir == "down" ? "heading down" : "heading up")
            if let kg = b.changeKg, dir != "flat" { s += " (\(kg > 0 ? "+" : "")\(String(format: "%.1f", kg)) kg)" }
        }
        return s
    }
}

/// The full weekly mission report, week by week.
struct WeeklyReportView: View {
    @Environment(AppModel.self) private var app
    @State private var week: String?
    @State private var response: ReportResponse?
    @State private var error: Error?
    @State private var loading = false

    var body: some View {
        ScrollView {
            if let r = response?.report {
                content(r)
            } else if let response, response.report == nil {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("Weekly mission report")
                    Text("First report incoming").font(AppFont.display(26)).foregroundStyle(Theme.text)
                    Text("Reports arrive on Sunday evening." + (response.firstReportOn.map { " Your first one lands on \(Fmt.shortDate($0))." } ?? ""))
                        .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.gutter)
            } else if let error {
                ErrorStateView(error: error) { await load() }.frame(minHeight: 400)
            } else {
                LoadingView().frame(minHeight: 400)
            }
        }
        .screen("Weekly report")
        .task(id: week) { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let r: ReportResponse = try await app.api.get("/report/week", query: week.map { [URLQueryItem(name: "start", value: $0)] } ?? [])
            response = r
            error = nil
            if let rep = r.report, !rep.seen {
                let _: ReportSeen? = try? await app.api.post("/report/seen", ["start": rep.start])
                await app.refreshDashboard()
            }
        } catch {
            self.error = error
            app.handle(error, silent: true)
        }
    }

    @ViewBuilder
    private func content(_ r: WeeklyReport) -> some View {
        let units = app.units
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button { week = r.prevStart } label: { Label("Earlier", systemImage: "chevron.left") }
                    .disabled(r.prevStart == nil)
                Spacer()
                Text(ReportFormat.range(r.start, r.end)).font(AppFont.body(14, .medium)).foregroundStyle(Theme.textDim)
                Spacer()
                Button { week = r.nextStart } label: { HStack(spacing: 4) { Text("Later"); Image(systemName: "chevron.right") } }
                    .disabled(r.nextStart == nil)
            }
            .font(AppFont.body(14, .semibold))
            .opacity(loading ? 0.6 : 1)

            VStack(alignment: .leading, spacing: 2) {
                Kicker("Weekly mission report")
                Text(r.headline).font(AppFont.display(28)).foregroundStyle(Theme.text)
                    .accessibilityIdentifier("reportHeadline")
            }

            HStack(alignment: .top, spacing: 14) {
                PortraitView(code: r.speaker, size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Kicker("\(Crew.get(r.speaker)?.name ?? "Command") · transmission", color: Theme.blade(app.blade))
                    ForEach(r.lines, id: \.self) { line in
                        Text(line).font(AppFont.body(15)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .holo(hud: true)

            HStack(spacing: 10) {
                StatTile(label: r.sector.flawless ? "Flawless" : r.sector.cleared ? "Sector cleared" : "Sector score",
                         value: r.sector.missions > 0 ? "\(Int(((r.sector.score ?? 0) * 100).rounded()))" : "–",
                         unit: r.sector.missions > 0 ? "%" : nil, color: r.sector.cleared ? Theme.gold : Theme.text)
                StatTile(label: "XP earned", value: "+\(r.xp)")
                StatTile(label: "Insignia", value: "\(r.badges.count)")
            }
            .holo(padding: 14)

            if r.runs.planned > 0 || r.runs.logged > 0 {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("Runs")
                    HStack {
                        StatTile(label: r.runs.kmPlanned > 0 ? "of \(Fmt.dist(r.runs.kmPlanned, units)) planned" : "distance",
                                 value: Fmt.dist(r.runs.km, units), unit: Fmt.unit(units))
                        StatTile(label: r.runs.logged == 1 ? "run" : "runs", value: "\(r.runs.logged)")
                        StatTile(label: "moving time", value: r.runs.seconds > 0 ? Fmt.clock(Double(r.runs.seconds)) : "–")
                    }
                    if r.runs.planned > 0 {
                        Text(runsLine(r.runs, units: units)).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                }
                .holo()
            }

            if r.forge.planned > 0 || r.sessions.strength + r.sessions.mobility > 0 || !r.trials.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Strength & mobility")
                    if r.forge.planned > 0 {
                        Label("\(r.forge.done) of \(r.forge.planned) Forge sessions" + (r.forge.missed > 0 ? " · \(r.forge.missed) missed" : ""),
                              systemImage: "flame.fill")
                            .font(AppFont.body(14)).foregroundStyle(Theme.text)
                    }
                    if r.sessions.strength + r.sessions.mobility > 0 {
                        Text("\(r.sessions.strength) strength · \(r.sessions.mobility) mobility · \(r.sessions.minutes) min in total")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    ForEach(r.trials, id: \.date) { t in
                        Text("\(t.baseline ? "Baseline trial" : "Monthly trial") · \(t.pushups) \(t.pushupVariant) push-ups · \(t.squats) squats · \(t.plankSec) s plank")
                            .font(AppFont.body(13)).foregroundStyle(Theme.text)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .holo()
            }

            let bodyLine = r.body.flatMap(ReportFormat.bodyLine)
            if r.steps != nil || bodyLine != nil || r.medbay.checkins > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Body & recovery")
                    if let s = r.steps {
                        Label("\(s.average.formatted()) steps a day on average" + (s.goal != nil ? " · goal hit on \(s.onGoal) of \(s.days) days" : ""),
                              systemImage: "shoeprints.fill")
                            .font(AppFont.body(14)).foregroundStyle(Theme.text)
                    }
                    if let bodyLine { Text(bodyLine).font(AppFont.body(14)).foregroundStyle(Theme.text) }
                    if r.medbay.checkins > 0 {
                        Text("\(r.medbay.checkins) med-bay scan\(r.medbay.checkins == 1 ? "" : "s") · average readiness \(r.medbay.readiness ?? 0)"
                             + (r.medbay.redDays > 0 ? " · \(r.medbay.redDays) red day\(r.medbay.redDays == 1 ? "" : "s")" : ""))
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .holo()
            }

            if !r.badges.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("New insignia")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(r.badges) { b in
                                VStack(spacing: 6) {
                                    let c = Theme.tier(b.tier)
                                    ZStack {
                                        Circle().fill(c.opacity(0.16))
                                        Circle().strokeBorder(c, lineWidth: 2)
                                        Image(systemName: BadgeView.symbol(b.glyph)).font(.system(size: 20, weight: .semibold)).foregroundStyle(c)
                                    }
                                    .frame(width: 52, height: 52)
                                    Text(b.name).font(AppFont.body(11)).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
                                }
                                .frame(width: 76)
                            }
                        }
                    }
                }
                .holo()
            }

            VStack(alignment: .leading, spacing: 8) {
                Kicker("Next week")
                if r.nextWeek.missions > 0 {
                    Text(nextLine(r.nextWeek, units: units)).font(AppFont.body(14)).foregroundStyle(Theme.text)
                    if let key = r.nextWeek.key {
                        Text("Key mission: \(key.title) · \(key.weekday)").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.blade(app.blade))
                    }
                } else {
                    Text("Nothing planned yet.").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .holo()
        }
        .padding(Theme.gutter)
        .padding(.bottom, 20)
    }

    private func runsLine(_ runs: WeeklyReport.Runs, units: Units) -> String {
        var s = "\(runs.completed) of \(runs.planned) run missions complete"
        if runs.partial > 0 { s += ", \(runs.partial) partial" }
        if runs.missed > 0 { s += ", \(runs.missed) missed" }
        s += "."
        if runs.longestKm >= 1 { s += " Longest: \(Fmt.dist(runs.longestKm, units)) \(Fmt.unit(units))." }
        return s
    }

    private func nextLine(_ n: WeeklyReport.NextWeek, units: Units) -> String {
        var s = "\(n.missions) mission\(n.missions == 1 ? "" : "s")"
        if n.runs > 0 { s += " · \(n.runs) run\(n.runs == 1 ? "" : "s") (\(Fmt.dist(n.kmPlanned, units)) \(Fmt.unit(units)))" }
        if n.forge > 0 { s += " · \(n.forge) Forge session\(n.forge == 1 ? "" : "s")" }
        if n.trial { s += " · fitness trial" }
        return s
    }
}
