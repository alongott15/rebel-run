import SwiftUI

/// Formatting shared by the weight-journey screens.
enum BodyFmt {
    static let paces: [Double] = [0.25, 0.4, 0.5, 0.75]

    static func kg(_ v: Double?, digits: Int = 1) -> String {
        guard let v else { return "—" }
        return String(format: "%.\(digits)f", v)
    }

    static func pace(_ v: Double) -> String { String(format: "%g", v) }

    /// "−0.40 kg / week", "+0.20 kg / week" or "Holding steady".
    static func rate(_ r: Double?) -> String {
        guard let r else { return "Not enough weigh-ins yet" }
        if abs(r) < 0.05 { return "Holding steady" }
        return "\(r < 0 ? "−" : "+")\(String(format: "%.2f", abs(r))) kg / week"
    }

    static func trendWord(_ r: Double?) -> String {
        guard let r else { return "—" }
        if r <= -0.05 { return "Descending" }
        if r >= 0.05 { return "Climbing" }
        return "Steady"
    }

    static func dayIcon(_ dayType: String) -> String {
        switch dayType {
        case "boss", "load": return "flame.fill"
        case "quality": return "bolt.fill"
        case "easy": return "figure.run"
        case "strength": return "dumbbell.fill"
        default: return "heart.fill"
        }
    }

    static func parseKg(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    /// "+5 XP · Badge: Ship's ledger", or nil when nothing was earned.
    static func rewardText(_ r: Reward?) -> String? {
        guard let r else { return nil }
        var parts: [String] = []
        if r.xpGained > 0 { parts.append("+\(r.xpGained) XP") }
        parts += r.unlocked.map { "Badge: \($0.name)" }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Weight journey screen

struct BodyView: View {
    @Environment(AppModel.self) private var app
    @State private var state: BodyState?
    @State private var error: Error?

    var body: some View {
        ScrollView {
            if let s = state {
                VStack(alignment: .leading, spacing: 16) {
                    if s.settings.enabled {
                        journey(s)
                    } else {
                        BodySetupView { state = $0 }
                    }
                }
                .padding(Theme.gutter)
                .padding(.bottom, 24)
            } else if let error {
                ErrorStateView(error: error) { await load() }.frame(minHeight: 400)
            } else {
                LoadingView().frame(minHeight: 400)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await app.syncHealthWeight()
            await load()
        }
        .screen("Weight journey")
        .keyboardDoneButton()
        .task {
            await load()
            if state?.settings.enabled == true, HealthBody.shared.syncEnabled, HealthBody.shared.importDue {
                await app.syncHealthWeight()
                await load()
            }
        }
    }

    private func load() async {
        do {
            state = try await app.api.get("/body")
            error = nil
        } catch {
            if state == nil { self.error = error }
            app.handle(error, silent: true)
        }
    }

    @ViewBuilder
    private func journey(_ s: BodyState) -> some View {
        WeighInCard(state: s) { state = $0 }
        ForEach(s.warnings, id: \.self) { w in
            Label(w, systemImage: "exclamationmark.triangle.fill")
                .font(AppFont.body(14)).foregroundStyle(Theme.gold)
                .holo(padding: 14, tint: Theme.gold)
        }
        TrendCard(state: s)
        GoalCard(state: s) { state = $0 }
        if let fuel = s.fuel {
            FuelCard(fuel: fuel)
        } else {
            Text("Log a weigh-in and Quartermaster Pell will plan today's fuel.")
                .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                .holo()
        }
        NavigationLink { TrainingBayView() } label: {
            HStack(spacing: 12) {
                PortraitView(code: "bx42", size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Training bay").font(AppFont.display(17)).foregroundStyle(Theme.text)
                    Text("Guided bodyweight strength and mobility sessions, no equipment needed.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
            }
            .holo(padding: 14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("trainingBay")
        HistoryCard(state: s) { state = $0 }
        Text("Display, height, birth year, sex and Apple Health sync are in Settings.")
            .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }
}

// MARK: opt-in

private struct BodySetupView: View {
    var update: (BodyState) -> Void
    @Environment(AppModel.self) private var app
    @State private var height = ""
    @State private var year = ""
    @State private var sex = ""
    @State private var weight = ""
    @State private var healthSync = false
    @State private var error: String?

    private var rules: [String] { [
        "A smoothed trend line ignores day-to-day water swings.",
        "Goals are paced at most 0.75 kg (or 1% of your weight) a week, never below a healthy weight for your height.",
        "A small deficit only on easy and rest days. Long runs, hard sessions, peak and taper weeks are fully fuelled.",
        "Rewards are for habits, never for kilos lost.",
    ] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                PortraitView(code: "juno", size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Crew.get("juno")?.name ?? "Quartermaster Juno Pell")
                        .font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
                    Text("“Losing weight and building to a marathon pull against each other, so we do it my way: lose slowly and fuel the hard days.”")
                        .font(AppFont.body(14).italic()).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(rules, id: \.self) { rule in
                Label {
                    Text(rule).font(AppFont.body(13)).foregroundStyle(Theme.textDim).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.gold)
                }
            }
            Text("Private: only you see this, it never goes into the calendar feed, and it's included in your data export and account deletion. Not medical advice: check with your doctor before combining a calorie deficit with marathon training.")
                .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .holo(hud: true)

        VStack(alignment: .leading, spacing: 12) {
            Kicker("About you (optional, for accurate fuel targets)")
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Height (cm)")
                    TextField("", text: $height, prompt: Text("e.g. 178").foregroundStyle(Theme.textFaint))
                        .keyboardType(.numberPad).holoField()
                }
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Birth year")
                    TextField("", text: $year, prompt: Text("e.g. 1992").foregroundStyle(Theme.textFaint))
                        .keyboardType(.numberPad).holoField()
                }
            }
            FieldLabel(text: "Sex (for the energy estimate)")
            Picker("Sex", selection: $sex) {
                Text("Not set").tag("")
                Text("Female").tag("female")
                Text("Male").tag("male")
            }
            .pickerStyle(.segmented)
            FieldLabel(text: "Today's weight (kg)")
            TextField("", text: $weight, prompt: Text("e.g. 82.4").foregroundStyle(Theme.textFaint))
                .keyboardType(.decimalPad).holoField()
                .accessibilityIdentifier("setupWeight")
            if HealthKitManager.available {
                Toggle(isOn: $healthSync) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync with Apple Health").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                        Text("Reads weigh-ins from smart scales and saves the ones you log here.")
                            .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                    }
                }
                .tint(Theme.blade(app.blade))
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(AppFont.body(14)).foregroundStyle(Theme.danger)
            }
            AsyncButton { await start() } label: { Label("Start the weight journey", systemImage: "checkmark") }
                .buttonStyle(.blade)
                .accessibilityIdentifier("startWeightJourney")
        }
        .holo()
    }

    private func start() async {
        error = nil
        var patch: [String: Any] = ["enabled": true]
        let h = height.trimmingCharacters(in: .whitespaces)
        if !h.isEmpty {
            guard let v = Double(h.replacingOccurrences(of: ",", with: ".")) else { error = "Enter your height in cm, e.g. 178."; return }
            patch["height_cm"] = v
        }
        let y = year.trimmingCharacters(in: .whitespaces)
        if !y.isEmpty {
            guard let v = Int(y) else { error = "Enter your birth year, e.g. 1992."; return }
            patch["birth_year"] = v
        }
        if !sex.isEmpty { patch["sex"] = sex }
        let w = BodyFmt.parseKg(weight)
        if !weight.trimmingCharacters(in: .whitespaces).isEmpty && w == nil { error = "Enter your weight in kg, e.g. 82.4."; return }
        do {
            var s: BodyState = try await app.api.postJSON("/body/settings", json: patch, method: "PUT")
            if let w {
                let r: WeighInResponse = try await app.api.postJSON("/body/entries", json: ["weight_kg": w])
                s = r.body
            }
            if healthSync {
                HealthBody.shared.syncEnabled = true
                do {
                    try await HealthBody.shared.requestAuthorization()
                    if let w { try? await HealthBody.shared.save(kilograms: w, on: Fmt.isoDate(Date())) }
                    if let r = try await HealthBody.shared.importRecent(api: app.api) { s = r.body }
                } catch {
                    HealthBody.shared.syncEnabled = false
                    app.show(error.localizedDescription, error: true)
                }
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            update(s)
            app.show("Weight journey started. Fuel the hard days, courier.")
            await app.didChangeData()
        } catch {
            self.error = error.localizedDescription
            app.handle(error, silent: true)
        }
    }
}

// MARK: cards

private struct WeighInCard: View {
    var state: BodyState
    var update: (BodyState) -> Void
    @Environment(AppModel.self) private var app
    @State private var value = ""
    @State private var day = Date()

    var body: some View {
        let today = Fmt.isoDate(Date())
        let dayIso = Fmt.isoDate(day)
        let loggedToday = state.latest?.date == today
        let earliest = Calendar.current.date(byAdding: .day, value: -365, to: Date()) ?? Date()
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Weigh-in")
                Spacer()
                if loggedToday { Chip(text: "Logged today", color: Theme.ok, icon: "checkmark") }
            }
            HStack(spacing: 10) {
                TextField("", text: $value, prompt: Text("kg, e.g. 81.6").foregroundStyle(Theme.textFaint))
                    .keyboardType(.decimalPad)
                    .holoField()
                    .accessibilityLabel("Weight in kilograms")
                    .accessibilityIdentifier("weighInField")
                DatePicker("Date", selection: $day, in: earliest...Date(), displayedComponents: .date)
                    .labelsHidden()
            }
            AsyncButton { await save(dayIso) } label: {
                Label(loggedToday && dayIso == today ? "Update today's weigh-in" : "Save weigh-in", systemImage: "checkmark")
            }
            .buttonStyle(.blade)
            .disabled(BodyFmt.parseKg(value) == nil)
            .accessibilityIdentifier("saveWeighIn")
            Text("Same time of day is best, e.g. after waking up. The trend smooths out the rest.")
                .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
        }
        .holo(hud: true)
    }

    private func save(_ dayIso: String) async {
        guard let w = BodyFmt.parseKg(value), w >= 30, w <= 300 else {
            app.show("Enter your weight in kg.", error: true)
            return
        }
        do {
            let r: WeighInResponse = try await app.api.postJSON("/body/entries", json: ["weight_kg": w, "date": dayIso])
            value = ""
            update(r.body)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            app.show(BodyFmt.rewardText(r.reward) ?? "Weigh-in saved.")
            if HealthBody.shared.syncEnabled {
                Task { try? await HealthBody.shared.save(kilograms: w, on: dayIso) }
            }
            await app.didChangeData()
        } catch {
            app.handle(error)
        }
    }
}

private struct TrendCard: View {
    var state: BodyState

    var body: some View {
        let numbers = state.settings.showNumbers
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Trend")
                Spacer()
                Text(numbers ? BodyFmt.rate(state.weeklyRateKg) : BodyFmt.trendWord(state.weeklyRateKg))
                    .font(AppFont.body(13, .medium)).foregroundStyle(Theme.textDim)
            }
            TrendChart(points: state.points, goal: state.goal?.weightKg, numbers: numbers)
            if numbers, state.trendKg != nil {
                HStack {
                    StatTile(label: "Trend", value: BodyFmt.kg(state.trendKg), unit: "kg")
                    StatTile(label: "Last", value: BodyFmt.kg(state.latest?.weightKg), unit: "kg")
                    StatTile(label: "BMI", value: BodyFmt.kg(state.bmi))
                }
            }
        }
        .holo()
    }
}

private struct GoalCard: View {
    var state: BodyState
    var update: (BodyState) -> Void
    @Environment(AppModel.self) private var app
    @State private var editing = false
    @State private var target = ""
    @State private var rate = 0.4
    @State private var error: String?

    private var paces: [Double] { BodyFmt.paces.filter { $0 <= state.maxRateKgWeek + 1e-9 } }

    var body: some View {
        if let g = state.goal, !editing {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Kicker("Goal")
                    Spacer()
                    Button("Change") { beginEditing() }.font(AppFont.body(14, .semibold))
                }
                if g.reached {
                    Text("Goal reached. The fuel plan has switched to maintenance.")
                        .font(AppFont.body(16, .semibold)).foregroundStyle(Theme.ok)
                } else {
                    Text(state.settings.showNumbers ? "\(BodyFmt.kg(g.weightKg)) kg · \(BodyFmt.kg(g.toGoKg)) kg to go" : "Heading for your goal")
                        .font(AppFont.display(19)).foregroundStyle(Theme.text)
                    Text("Pace \(BodyFmt.pace(g.rateKgWeek)) kg a week on trim days\(g.projectedDate.map { ", arriving around \(Fmt.shortDate($0))" } ?? ""). Fuel days slow it down on purpose.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .holo()
        } else {
            editor
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker(state.goal == nil ? "Set a goal (optional)" : "Change goal")
            if state.trendKg == nil {
                Text("Log a weigh-in first.").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
            } else {
                FieldLabel(text: "Goal weight (kg)")
                TextField("", text: $target, prompt: Text("e.g. 76").foregroundStyle(Theme.textFaint))
                    .keyboardType(.decimalPad).holoField()
                Text(state.healthyMinKg.map { "Lowest healthy goal for your height: \(BodyFmt.kg($0)) kg." }
                     ?? "Add your height in Settings to check the goal against a healthy weight.")
                    .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                FieldLabel(text: "Pace")
                Picker("Pace", selection: $rate) {
                    ForEach(paces, id: \.self) { p in Text("\(BodyFmt.pace(p)) kg/wk").tag(p) }
                }
                .pickerStyle(.segmented)
                Text("Slower is easier to keep up alongside marathon training.")
                    .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(AppFont.body(14)).foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    AsyncButton { await save() } label: { Text("Save goal") }
                        .buttonStyle(.blade)
                        .disabled(BodyFmt.parseKg(target) == nil)
                    if state.goal != nil {
                        AsyncButton { await remove() } label: { Text("Remove goal") }
                            .buttonStyle(.bladeGhost)
                    }
                }
                if editing {
                    Button("Cancel") { editing = false; error = nil }
                        .font(AppFont.body(14, .medium)).frame(maxWidth: .infinity)
                }
            }
        }
        .holo()
    }

    private func beginEditing() {
        target = state.goal.map { BodyFmt.kg($0.weightKg) } ?? ""
        rate = min(state.goal?.rateKgWeek ?? 0.4, paces.last ?? 0.25)
        if !paces.contains(rate) { rate = paces.last(where: { $0 <= rate }) ?? paces.first ?? 0.25 }
        error = nil
        editing = true
    }

    private func save() async {
        guard let t = BodyFmt.parseKg(target) else { return }
        error = nil
        do {
            let s: BodyState = try await app.api.postJSON("/body/settings", json: ["goal_weight_kg": t, "goal_rate_kg_week": rate], method: "PUT")
            editing = false
            update(s)
            app.show("New goal locked in. Slow and steady, courier.")
            await app.refreshDashboard()
        } catch {
            self.error = error.localizedDescription
            app.handle(error, silent: true)
        }
    }

    private func remove() async {
        do {
            let s: BodyState = try await app.api.postJSON("/body/settings", json: ["goal_weight_kg": NSNull()], method: "PUT")
            editing = false
            update(s)
            app.show("Goal removed. Fuelling for training only.")
            await app.refreshDashboard()
        } catch {
            app.handle(error)
        }
    }
}

private struct HistoryCard: View {
    var state: BodyState
    var update: (BodyState) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let recent = Array(state.entries.prefix(14))
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Kicker("Recent weigh-ins")
                ForEach(recent) { e in
                    HStack(spacing: 10) {
                        Text(Fmt.shortDate(e.date)).font(AppFont.body(15)).foregroundStyle(Theme.text)
                        if e.source == "health" { Chip(text: "Health", color: Theme.danger, icon: "heart.fill") }
                        Spacer()
                        if state.settings.showNumbers {
                            Text("\(BodyFmt.kg(e.weightKg)) kg").font(AppFont.display(16)).foregroundStyle(Theme.text).monospacedDigit()
                        }
                        AsyncButton { await delete(e) } label: {
                            Image(systemName: "trash").font(.system(size: 15)).foregroundStyle(Theme.textFaint).frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete weigh-in from \(Fmt.shortDate(e.date))")
                    }
                    if e.id != recent.last?.id { Divider().overlay(Theme.line) }
                }
            }
            .holo()
        }
    }

    private func delete(_ e: BodyEntry) async {
        do {
            let s: BodyState = try await app.api.delete("/body/entries/\(e.id)")
            update(s)
            if e.source == "manual", HealthBody.shared.syncEnabled {
                Task { try? await HealthBody.shared.deleteOwn(on: e.date) }
            }
            await app.refreshDashboard()
        } catch {
            app.handle(error)
        }
    }
}

// MARK: - shared pieces

/// Weigh-ins as dots, the smoothed trend as a glowing line and the goal as a dashed line.
struct TrendChart: View {
    var points: [BodyPoint]
    var goal: Double? = nil
    var numbers = true
    var height: CGFloat = 160
    @Environment(\.bladeName) private var blade

    var body: some View {
        if points.count < 2 {
            Text("Log a few weigh-ins to see your trend. One reading a day or a few a week is plenty.")
                .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 4) {
                GeometryReader { g in chart(g.size) }
                    .frame(height: height)
                HStack {
                    Text(Fmt.shortDate(points[0].date))
                    Spacer()
                    Text(Fmt.shortDate(points[points.count - 1].date))
                }
                .font(AppFont.body(11)).foregroundStyle(Theme.textFaint)
                .padding(.leading, numbers ? 36 : 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(numbers
                ? "Weight trend from \(BodyFmt.kg(points[0].trendKg)) to \(BodyFmt.kg(points[points.count - 1].trendKg)) kilograms"
                : "Weight trend chart")
        }
    }

    private func chart(_ size: CGSize) -> some View {
        let accent = Theme.blade(blade)
        let padL: CGFloat = numbers ? 36 : 4, padR: CGFloat = 6, padT: CGFloat = 8, padB: CGFloat = 8
        let times = points.map { Fmt.parseDate($0.date).timeIntervalSince1970 }
        let t0 = times.first ?? 0
        let span = max(1, (times.last ?? 1) - t0)
        var values = points.flatMap { [$0.weightKg, $0.trendKg] }
        if let goal { values.append(goal) }
        let rawLo = values.min() ?? 0, rawHi = values.max() ?? 1
        let pad = max(0.5, (rawHi - rawLo) * 0.15)
        let lo = rawLo - pad, hi = rawHi + pad
        let w = max(1, size.width - padL - padR), h = max(1, size.height - padT - padB)
        let xs = times.map { padL + CGFloat(($0 - t0) / span) * w }
        func y(_ v: Double) -> CGFloat { padT + CGFloat(1 - (v - lo) / (hi - lo)) * h }

        return ZStack(alignment: .topLeading) {
            if numbers {
                ForEach([rawHi, rawLo], id: \.self) { v in
                    Path { p in
                        p.move(to: CGPoint(x: padL, y: y(v)))
                        p.addLine(to: CGPoint(x: size.width - padR, y: y(v)))
                    }
                    .stroke(Theme.line, lineWidth: 1)
                    Text(String(format: "%.1f", v))
                        .font(AppFont.body(10)).foregroundStyle(Theme.textFaint)
                        .position(x: padL / 2, y: y(v))
                }
            }
            if let goal {
                Path { p in
                    p.move(to: CGPoint(x: padL, y: y(goal)))
                    p.addLine(to: CGPoint(x: size.width - padR, y: y(goal)))
                }
                .stroke(Theme.gold.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                Text("goal").font(AppFont.body(10, .semibold)).foregroundStyle(Theme.gold)
                    .position(x: size.width - padR - 14, y: y(goal) - 8)
            }
            if numbers {
                ForEach(points.indices, id: \.self) { i in
                    Circle().fill(Theme.textDim.opacity(0.8))
                        .frame(width: 4.5, height: 4.5)
                        .position(x: xs[i], y: y(points[i].weightKg))
                }
            }
            Path { p in
                for i in points.indices {
                    let pt = CGPoint(x: xs[i], y: y(points[i].trendKg))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
            }
            .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .shadow(color: accent.opacity(0.6), radius: 4)
        }
    }
}

/// Quartermaster Pell's fuel plan for one day.
struct FuelCard: View {
    var fuel: Fuel
    var compact = false

    private var note: String {
        var s: String
        if fuel.deficitKcal > 0 {
            s = "Includes a gentle \(fuel.deficitKcal) kcal deficit. "
                + (fuel.exerciseKcal > 0 ? "Training burns about \(fuel.exerciseKcal) kcal today." : "No training to fuel today.")
        } else {
            s = fuel.deficitPaused ?? "Fuel day: eat to your full target."
        }
        if !fuel.precise { s += " Add your height and birth year in Settings for a more accurate estimate." }
        return s
    }

    var body: some View {
        let lo = fuel.carbsG.first ?? 0, hi = fuel.carbsG.last ?? lo
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Galley · fuel plan")
                Spacer()
                Chip(text: fuel.isFuelDay ? "Fuel day" : "Trim day", color: fuel.isFuelDay ? Theme.gold : Theme.textDim,
                     icon: BodyFmt.dayIcon(fuel.dayType))
            }
            Text(fuel.headline + (fuel.missionTitle.map { " · \($0)" } ?? ""))
                .font(AppFont.display(18)).foregroundStyle(Theme.text)
            HStack {
                StatTile(label: "Today", value: fuel.targetKcal.formatted(), unit: "kcal")
                StatTile(label: "Protein", value: "\(fuel.proteinG)", unit: "g")
                StatTile(label: "Carbs", value: "\(lo)–\(hi)", unit: "g")
            }
            Text(note).font(AppFont.body(13)).foregroundStyle(Theme.textDim).fixedSize(horizontal: false, vertical: true)
            if !compact && !fuel.tips.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    PortraitView(code: "juno", size: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(fuel.tips, id: \.self) { tip in
                            Text(tip).font(AppFont.body(13)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .holo(tint: fuel.isFuelDay ? Theme.gold : nil)
    }
}

/// Compact weight + fuel summary for the command deck.
struct BodyDashCard: View {
    var card: BodyCard
    @Environment(\.bladeName) private var blade

    var body: some View {
        let numbers = card.settings.showNumbers
        NavigationLink { BodyView() } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "scalemass.fill").foregroundStyle(Theme.gold)
                    Text("Weight journey").font(AppFont.display(18)).foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                }
                if card.latest != nil {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if numbers {
                            Text(BodyFmt.kg(card.trendKg)).font(AppFont.display(28)).foregroundStyle(Theme.text).monospacedDigit()
                            Text("kg trend").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            Spacer()
                            Text(BodyFmt.rate(card.weeklyRateKg)).font(AppFont.body(13, .medium)).foregroundStyle(Theme.textDim)
                        } else {
                            Text(BodyFmt.trendWord(card.weeklyRateKg)).font(AppFont.display(24)).foregroundStyle(Theme.text)
                        }
                    }
                    if card.points.count > 1 {
                        TrendChart(points: card.points, goal: numbers ? card.goal?.weightKg : nil, numbers: false, height: 64)
                    }
                    if numbers, let g = card.goal, !g.reached {
                        Text("\(BodyFmt.kg(g.toGoKg)) kg to your goal\(g.projectedDate.map { ", around \(Fmt.shortDate($0))" } ?? "").")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    if card.stale {
                        Text("No weigh-in for two weeks: step on the scale when you can.")
                            .font(AppFont.body(13)).foregroundStyle(Theme.gold)
                    }
                } else {
                    Label("Log your first weigh-in", systemImage: "plus.circle.fill")
                        .font(AppFont.body(15, .semibold)).foregroundStyle(Theme.blade(blade))
                }
                ForEach(card.warnings, id: \.self) { w in
                    Text(w).font(AppFont.body(13)).foregroundStyle(Theme.gold).fixedSize(horizontal: false, vertical: true)
                }
                if let f = card.fuel {
                    HStack(spacing: 8) {
                        Image(systemName: f.isFuelDay ? "flame.fill" : "heart.fill")
                            .foregroundStyle(f.isFuelDay ? Theme.gold : Theme.textDim)
                        Text("\(f.headline): \(f.targetKcal.formatted()) kcal, \(f.proteinG) g protein")
                            .font(AppFont.body(14)).foregroundStyle(Theme.text)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .holo()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bodyCard")
    }
}
