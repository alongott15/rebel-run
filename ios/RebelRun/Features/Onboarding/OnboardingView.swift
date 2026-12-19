import SwiftUI

/// Five-step briefing that builds the training plan. Also used to recalibrate an existing plan.
struct OnboardingView: View {
    var recalibrate = false
    var onDone: (() -> Void)? = nil

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var name = ""
    @State private var blade = "cyan"
    @State private var units: Units = .km
    @State private var ability: Ability = .returning
    @State private var raceName = ""
    @State private var raceDate = Calendar.current.date(byAdding: .weekOfYear, value: 28, to: Date()) ?? Date()
    @State private var goal = ""
    @State private var fiveK = ""
    @State private var days = 4
    @State private var longRunDay = 5
    @State private var strength = true
    @State private var reminder = Calendar.current.date(from: DateComponents(hour: 7, minute: 0)) ?? Date()
    @State private var preview: PlanSummary?
    @State private var error: String?
    @State private var loaded = false
    @State private var jumping = false

    private let titles = ["Pilot", "Origin", "Target", "Schedule", "Briefing"]
    private var firstStep: Int { recalibrate ? 1 : 0 }

    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch step {
                        case 0: pilotStep
                        case 1: originStep
                        case 2: targetStep
                        case 3: scheduleStep
                        default: briefingStep
                        }
                        if let error {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(AppFont.body(14)).foregroundStyle(Theme.danger)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 100)
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                }
                .scrollDismissesKeyboard(.interactively)
            }
            VStack {
                Spacer()
                footer
            }
            if jumping {
                HyperspaceView {
                    Task {
                        await app.didChangeData()
                        if recalibrate {
                            app.show("New flight plan locked in.")
                            onDone?()
                            dismiss()
                        } else if let me = app.user {
                            await app.signedIn(me)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .environment(\.bladeName, blade)
        .tint(Theme.blade(blade))
        .onAppear(perform: load)
    }

    // MARK: chrome

    private var header: some View {
        HStack {
            if step > firstStep {
                Button { withAnimation { step -= 1 } } label: { Label("Back", systemImage: "chevron.left") }
            } else if recalibrate {
                Button("Cancel") { dismiss() }
            } else {
                Spacer().frame(width: 60)
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(firstStep..<titles.count, id: \.self) { i in
                    Capsule().fill(i <= step ? Theme.blade(blade) : Theme.line).frame(width: i == step ? 22 : 10, height: 6)
                }
            }
            .accessibilityLabel("Step \(step - firstStep + 1) of \(titles.count - firstStep)")
            Spacer()
            Spacer().frame(width: 60)
        }
        .font(AppFont.body(16, .medium))
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        Group {
            if step < 4 {
                Button("Continue") { next() }
                    .buttonStyle(.blade)
                    .disabled(!stepValid)
            } else {
                AsyncButton { await engage() } label: {
                    Label(recalibrate ? "Lock in new plan" : "Engage hyperdrive", systemImage: "sparkles")
                }
                .buttonStyle(.blade)
                .disabled(preview == nil)
            }
        }
        .padding(Theme.gutter)
        .background(LinearGradient(colors: [.clear, Theme.space0.opacity(0.95)], startPoint: .top, endPoint: .center).ignoresSafeArea())
    }

    // MARK: steps

    private var pilotStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            DroidBubble(text: "Greetings, pilot. I'm BX-42, your coaching droid. Let's get you ready for 42.195 kilometres — one mission at a time.")
            FieldLabel(text: "Call sign")
            TextField("", text: $name).textContentType(.nickname).holoField()
            FieldLabel(text: "Blade colour")
            HStack(spacing: 12) {
                ForEach(Theme.freeBlades, id: \.self) { b in
                    Button {
                        blade = b
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Circle().fill(Theme.blade(b))
                            .frame(width: 44, height: 44)
                            .overlay(Circle().strokeBorder(.white, lineWidth: blade == b ? 3 : 0))
                            .shadow(color: Theme.blade(b).opacity(0.8), radius: blade == b ? 10 : 3)
                    }
                    .accessibilityLabel(b.capitalized)
                    .accessibilityAddTraits(blade == b ? .isSelected : [])
                }
            }
            FieldLabel(text: "Units")
            Picker("Units", selection: $units) {
                Text("Kilometres").tag(Units.km)
                Text("Miles").tag(Units.mi)
            }
            .pickerStyle(.segmented)
        }
    }

    private var originStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where are you starting from?").font(AppFont.display(24)).foregroundStyle(Theme.text)
            Text("Be honest — the plan starts where you are, not where you were.")
                .font(AppFont.body(15)).foregroundStyle(Theme.textDim)
            ForEach(Ability.allCases) { a in
                Button { ability = a } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: ability == a ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(ability == a ? Theme.blade(blade) : Theme.textFaint)
                            .font(.system(size: 20))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(onboardingTitle(a)).font(AppFont.body(17, .semibold)).foregroundStyle(Theme.text)
                            Text(onboardingDetail(a)).font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                    }
                    .holo(padding: 14, tint: ability == a ? Theme.blade(blade) : nil)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(ability == a ? .isSelected : [])
            }
        }
    }

    private var targetStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose your target").font(AppFont.display(24)).foregroundStyle(Theme.text)
            FieldLabel(text: "Race name (optional)")
            TextField("", text: $raceName, prompt: Text("e.g. Tel Aviv Marathon").foregroundStyle(Theme.textFaint)).holoField()
            FieldLabel(text: "Race date")
            DatePicker("Race date", selection: $raceDate, in: Date()..., displayedComponents: .date)
                .datePickerStyle(.compact)
                .labelsHidden()
                .padding(10)
                .holo(padding: 6)
            FieldLabel(text: "Recent 5 km time (optional, m:ss)")
            TextField("", text: $fiveK, prompt: Text("e.g. 32:00").foregroundStyle(Theme.textFaint))
                .keyboardType(.numbersAndPunctuation).holoField()
            if !fiveK.isEmpty && parseClock(fiveK) == nil { invalid("Use m:ss, e.g. 32:00") }
            FieldLabel(text: "Goal marathon time (optional, h:mm)")
            TextField("", text: $goal, prompt: Text("e.g. 4:30").foregroundStyle(Theme.textFaint))
                .keyboardType(.numbersAndPunctuation).holoField()
            if !goal.isEmpty && goalSeconds == nil { invalid("Use h:mm, e.g. 4:30") }
            Text("No goal? Perfect for a first marathon — finishing strong is the mission.")
                .font(AppFont.body(13)).foregroundStyle(Theme.textFaint)
        }
    }

    private var scheduleStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your weekly schedule").font(AppFont.display(24)).foregroundStyle(Theme.text)
            FieldLabel(text: "Run days per week")
            Picker("Days", selection: $days) {
                ForEach(3...6, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            FieldLabel(text: "Long run (boss fight) day")
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { d in
                    Button { longRunDay = d } label: {
                        Text(String(Fmt.dayNames[d].prefix(2)))
                            .font(AppFont.display(14, .bold))
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .foregroundStyle(longRunDay == d ? Theme.bladeInk(blade) : Theme.text)
                            .background(RoundedRectangle(cornerRadius: 10).fill(longRunDay == d ? Theme.blade(blade) : Color.white.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Fmt.dayNamesLong[d])
                    .accessibilityAddTraits(longRunDay == d ? .isSelected : [])
                }
            }
            Toggle(isOn: $strength) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Droid maintenance").font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
                    Text("Two short strength sessions a week to keep injuries away.").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                }
            }
            .holo(padding: 14)
            DatePicker(selection: $reminder, displayedComponents: .hourAndMinute) {
                Text("Mission reminder time").font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
            }
            .holo(padding: 14)
        }
    }

    private var briefingStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your route through the galaxy").font(AppFont.display(24)).foregroundStyle(Theme.text)
            if let s = preview {
                HStack {
                    StatTile(label: "Weeks", value: "\(s.weeks)")
                    StatTile(label: "Peak long run", value: Fmt.distShort(s.peakLongRunKm, units), unit: Fmt.unit(units))
                    StatTile(label: "Total", value: Fmt.dist(s.totalKm, units, digits: 0), unit: Fmt.unit(units))
                }
                .holo(hud: true)
                ForEach(s.warnings, id: \.self) { w in
                    Label(w, systemImage: "exclamationmark.triangle.fill")
                        .font(AppFont.body(14)).foregroundStyle(Theme.warn).holo(padding: 12, tint: Theme.warn)
                }
                ForEach(s.phases, id: \.self) { p in
                    HStack(spacing: 14) {
                        PlanetView(code: p.planet, size: 54)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(PlanetInfo.name(p.planet)).font(AppFont.display(17)).foregroundStyle(PlanetInfo.color(p.planet))
                            Text("\(Fmt.phaseName(p.phase)) · weeks \(p.startWeek)–\(p.endWeek)")
                                .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                            if let ally = Crew.ally(of: p.planet), let boss = Crew.boss(of: p.planet) {
                                Text("Ally \(ally.name) · Boss \(boss.name)").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                            }
                        }
                        Spacer()
                    }
                    .holo(padding: 12)
                }
                if let paces = s.paces {
                    VStack(alignment: .leading, spacing: 8) {
                        Kicker("Target paces \(Fmt.paceUnit(units))")
                        paceRow("Easy", Fmt.paceRange(paces.easy, units))
                        paceRow("Long", Fmt.paceRange(paces.long, units))
                        paceRow("Marathon", Fmt.pace(paces.marathon, units))
                        paceRow("Projected finish", Fmt.clock(paces.projectedMarathonSec))
                    }
                    .holo()
                }
            } else if error == nil {
                LoadingView(text: "Plotting your route…").frame(height: 200)
            }
        }
    }

    // MARK: helpers

    private func paceRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(AppFont.body(15)).foregroundStyle(Theme.textDim)
            Spacer()
            Text(value).font(AppFont.display(16)).foregroundStyle(Theme.text).monospacedDigit()
        }
    }

    private func invalid(_ text: String) -> some View {
        Text(text).font(AppFont.body(13)).foregroundStyle(Theme.danger)
    }

    private func onboardingTitle(_ a: Ability) -> String {
        switch a {
        case .couch: return "Starting from zero"
        case .returning: return "Returning runner"
        case .base: return "Running a little"
        case .trained: return "Running regularly"
        }
    }

    private func onboardingDetail(_ a: Ability) -> String {
        switch a {
        case .couch: return "Running 10 minutes non-stop sounds hard right now."
        case .returning: return "I used to run but stopped. I can jog 10–20 minutes slowly."
        case .base: return "2–3 runs a week; 5 km feels comfortable."
        case .trained: return "25+ km a week and a long run of 12 km or more."
        }
    }

    private var goalSeconds: Int? {
        let g = goal.split(separator: ":").count == 2 ? goal + ":00" : goal
        return parseClock(g)
    }

    private var stepValid: Bool {
        switch step {
        case 0: return !name.trimmingCharacters(in: .whitespaces).isEmpty
        case 2: return (fiveK.isEmpty || parseClock(fiveK) != nil) && (goal.isEmpty || goalSeconds != nil)
        default: return true
        }
    }

    private func load() {
        guard !loaded, let u = app.user else { return }
        loaded = true
        let p = u.profile
        name = u.displayName
        blade = p.bladeColor
        units = p.units
        ability = p.ability
        raceName = p.raceName ?? ""
        if recalibrate, let rd = p.raceDate { raceDate = Fmt.parseDate(rd) }
        goal = p.goalTimeSec.map { Fmt.clock(Double($0)) } ?? ""
        fiveK = p.recent5kSec.map { Fmt.clock(Double($0)) } ?? ""
        days = max(3, min(6, p.daysPerWeek))
        longRunDay = p.longRunDay
        let parts = p.reminderTime.split(separator: ":").compactMap { Int($0) }
        if parts.count == 2 { reminder = Calendar.current.date(from: DateComponents(hour: parts[0], minute: parts[1])) ?? reminder }
        step = firstStep
    }

    private var planInput: [String: Any] {
        [
            "race_date": Fmt.isoDate(raceDate),
            "race_name": raceName.trimmingCharacters(in: .whitespaces).isEmpty ? NSNull() : raceName.trimmingCharacters(in: .whitespaces),
            "ability": ability.rawValue,
            "days_per_week": days,
            "long_run_day": longRunDay,
            "recent_5k_sec": parseClock(fiveK).map { $0 as Any } ?? NSNull(),
            "goal_time_sec": goalSeconds.map { $0 as Any } ?? NSNull(),
            "strength": strength,
        ]
    }

    private func next() {
        error = nil
        if step == 3 {
            preview = nil
            Task {
                do {
                    let p: PlanPreview = try await app.api.postJSON("/plan/preview", json: planInput)
                    preview = p.summary
                } catch { self.error = error.localizedDescription }
            }
        }
        withAnimation(.easeOut(duration: 0.3)) { step = min(4, step + 1) }
    }

    private func engage() async {
        error = nil
        do {
            let c = Calendar.current.dateComponents([.hour, .minute], from: reminder)
            try await app.updateProfile([
                "display_name": name.trimmingCharacters(in: .whitespaces),
                "blade_color": blade,
                "units": units.rawValue,
                "reminder_time": String(format: "%02d:%02d", c.hour ?? 7, c.minute ?? 0),
                "timezone": TimeZone.current.identifier,
            ])
            let _: Plan = try await app.api.postJSON("/plan", json: planInput)
            await app.refreshUser()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation { jumping = true }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

func parseClock(_ v: String) -> Int? {
    let t = v.trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return nil }
    let parts = t.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
    guard parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
    let p = parts.map { $0! }
    if p.count == 2 { return p[0] * 60 + p[1] }
    if p.count == 3 { return p[0] * 3600 + p[1] * 60 + p[2] }
    return nil
}

enum PlanetInfo {
    static let names = ["dunerra": "Dunerra", "glacivar": "Glacivar", "verdalis": "Verdalis", "pyrrhos": "Pyrrhos",
                        "nimbara": "Nimbara", "aurelia": "Aurelia Prime", "forge": "The Forge"]
    static let colors = ["dunerra": "#f2b25c", "glacivar": "#8fdcff", "verdalis": "#6be08a", "pyrrhos": "#ff7a45",
                         "nimbara": "#e7b8ff", "aurelia": "#ffd95a", "forge": "#ff9a52"]
    static func name(_ code: String) -> String { names[code] ?? code.capitalized }
    static func color(_ code: String) -> Color { Color(hex: colors[code] ?? "#a3afcf") }
}

/// BX-42 speech bubble.
struct DroidBubble: View {
    var text: String
    var skin = "classic"
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DroidView(skin: skin, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Kicker("BX-42", color: Color(hex: "#49e6ff"))
                Text(text).font(AppFont.body(15)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panelStrong))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.lineStrong))
        }
        .accessibilityElement(children: .combine)
    }
}
