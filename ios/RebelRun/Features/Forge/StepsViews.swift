import SwiftUI

/// Progress ring with a footprints glyph; turns gold once the goal is hit.
struct StepsRing: View {
    var steps: Int?
    var goal: Int?
    var size: CGFloat = 64

    var body: some View {
        let frac = (steps != nil && (goal ?? 0) > 0) ? min(1, Double(steps!) / Double(goal!)) : 0
        let hit = frac >= 1
        ZStack {
            RingGauge(value: frac, color: hit ? Theme.gold : ForgeStyle.ember, lineWidth: size / 9)
            Image(systemName: "shoeprints.fill")
                .font(.system(size: size * 0.32, weight: .bold))
                .foregroundStyle(hit ? Theme.gold : ForgeStyle.ember)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel)
    }

    private var a11yLabel: String {
        let n = steps ?? 0
        if let goal { return "\(n) of \(goal) steps" }
        return "\(n) steps"
    }
}

/// Number field + Save for today's (or any recent day's) steps.
private struct LogStepsRow: View {
    var date: String
    var initial: Int?
    var onSaved: (StepsState) -> Void
    @Environment(AppModel.self) private var app
    @State private var text = ""

    var body: some View {
        HStack(spacing: 10) {
            TextField("Steps today", text: $text)
                .keyboardType(.numberPad)
                .holoField()
                .accessibilityIdentifier("stepsField")
            AsyncButton { await save() } label: { Text("Save") }
                .buttonStyle(.blade)
                .frame(width: 96)
                .disabled(Int(text) == nil)
        }
        .onAppear { if text.isEmpty, let initial { text = String(initial) } }
    }

    private func save() async {
        guard let n = Int(text), n >= 0 else { return }
        do {
            let s: StepsState = try await app.api.put("/steps/\(date)", ["steps": min(n, 150_000)])
            onSaved(s)
            if let r = s.reward, r.xpGained > 0 { app.show("Steps saved · +\(r.xpGained) XP") } else { app.show("Steps saved.") }
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            await app.refreshDashboard()
        } catch {
            app.handle(error)
        }
    }
}

/// Compact steps summary for the command deck.
struct StepsDashCard: View {
    var card: StepsCard?
    var today: String
    @Environment(AppModel.self) private var app
    @State private var editing = false

    var body: some View {
        let t = card?.today
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker("Daily steps", color: ForgeStyle.ember)
                Spacer()
                NavigationLink { ForgeView() } label: {
                    HStack(spacing: 2) {
                        Text("Details")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(AppFont.body(13, .semibold))
                }
            }
            HStack(spacing: 14) {
                StepsRing(steps: t?.steps, goal: t?.goal ?? card?.goal)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ForgeFmt.steps(t?.steps)).font(AppFont.display(26)).foregroundStyle(Theme.text).monospacedDigit()
                    Text(subtitle).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if !editing {
                    Button(t?.steps != nil ? "Edit" : "Log") { editing = true }
                        .font(AppFont.body(14, .semibold))
                        .accessibilityIdentifier("logSteps")
                }
            }
            if editing {
                LogStepsRow(date: today, initial: t?.steps) { _ in editing = false }
            }
            Text(HealthSteps.shared.syncEnabled
                 ? "Synced from Apple Health."
                 : "Turn on Apple Health steps in the Forge to fill this in automatically.")
                .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
        }
        .holo()
    }

    private var subtitle: String {
        guard let card else { return "Log a few days and your goal will set itself." }
        var s = card.goal.map { "of \($0.formatted(.number)) goal" } ?? "Log a few days and your goal will set itself."
        if card.streak.current > 1 { s += " · \(card.streak.current)-day streak" }
        return s
    }
}

/// Full steps panel: last two weeks, goal settings, manual logging and Apple Health sync.
struct StepsPanel: View {
    @Environment(AppModel.self) private var app
    @State private var s: StepsState?
    @State private var goalSheet = false
    @State private var goalText = ""
    @State private var healthSync = HealthSteps.shared.syncEnabled

    var body: some View {
        Group {
            if let s { content(s) } else { ProgressView().frame(maxWidth: .infinity, minHeight: 80).holo() }
        }
        .task(id: app.dataVersion) { await load() }
        .sheet(isPresented: $goalSheet) { goalEditor }
    }

    private func load() async {
        do { s = try await app.api.get("/steps") } catch { app.handle(error, silent: true) }
    }

    @ViewBuilder
    private func content(_ s: StepsState) -> some View {
        let days = Array(s.days.suffix(14))
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Kicker("Daily steps", color: ForgeStyle.ember)
                Spacer()
                Text(goalLabel(s))
                    .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
            }
            HStack(spacing: 14) {
                StepsRing(steps: s.today.steps, goal: s.today.goal, size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ForgeFmt.steps(s.today.steps)).font(AppFont.display(28)).foregroundStyle(Theme.text).monospacedDigit()
                    Text(todayLabel(s))
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Label("\(s.streak.current) day\(s.streak.current == 1 ? "" : "s")", systemImage: "flame.fill")
                        .font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
                    Text("best \(s.streak.best)").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                }
            }
            LogStepsRow(date: s.today.date, initial: s.today.steps) { self.s = $0 }
            if !days.isEmpty { bars(days, goal: s.goal) }
            HStack(spacing: 12) {
                StatTile(label: "This week", value: s.week.total.formatted(.number))
                StatTile(label: "Goal days", value: "\(s.week.hits)")
                StatTile(label: "7-day avg", value: ForgeFmt.steps(s.average7))
            }
            Text(explanation(s))
                .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Set my own goal") {
                    goalText = String(s.goal ?? 7000)
                    goalSheet = true
                }
                .buttonStyle(.bladeGhost)
                if !s.auto {
                    AsyncButton { await saveSettings(["auto": true], "Auto goal on.") } label: { Text("Use the auto goal") }
                        .buttonStyle(.bladeGhost)
                }
            }
            if HealthKitManager.available {
                Divider().overlay(Theme.line)
                Toggle(isOn: $healthSync) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync steps from Apple Health").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                        Text("Daily totals from your iPhone and Apple Watch, refreshed when you open the app.")
                            .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(ForgeStyle.ember)
                .onChange(of: healthSync) { _, on in Task { await setHealthSync(on) } }
                .accessibilityIdentifier("healthStepsToggle")
            }
        }
        .holo()
    }

    private func goalLabel(_ s: StepsState) -> String {
        let kind = s.auto ? "Auto goal" : "Fixed goal"
        guard let goal = s.goal else { return kind }
        return "\(kind) · \(goal.formatted(.number))"
    }

    private func todayLabel(_ s: StepsState) -> String {
        guard let goal = s.today.goal else { return "today" }
        return "today · goal \(goal.formatted(.number))"
    }

    private func explanation(_ s: StepsState) -> String {
        var text: String
        if s.auto {
            text = "The goal starts just above what you already walk and moves by 500 each week: up after five goal days, down if the week was rough."
            if let review = s.nextReview { text += " Next review \(Fmt.shortDate(review))." }
        } else {
            text = "You've set the goal by hand; it stays put until you change it."
        }
        return text + " Goal days earn 5 XP (five a week)."
    }

    private func bars(_ days: [StepDay], goal: Int?) -> some View {
        let top = Double(max(goal ?? 0, days.map(\.steps).max() ?? 0, 1))
        return GeometryReader { g in
            ZStack(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(days) { d in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(d.hit ? Theme.gold : ForgeStyle.ember.opacity(0.65))
                            .frame(height: max(4, g.size.height * Double(d.steps) / top))
                            .frame(maxWidth: .infinity)
                    }
                }
                if let goal {
                    Rectangle().fill(Theme.textDim.opacity(0.6)).frame(height: 1)
                        .offset(y: -g.size.height * Double(goal) / top)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
        .frame(height: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps over the last two weeks: \(days.filter(\.hit).count) goal days")
    }

    private var goalEditor: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                FieldLabel(text: "Daily step goal")
                TextField("7000", text: $goalText).keyboardType(.numberPad).holoField()
                Text("Most people do well with a goal a little above what they already walk. 7,000–10,000 a day is a great range for weight loss.")
                    .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                AsyncButton {
                    guard let n = Int(goalText), (1000...30_000).contains(n) else {
                        app.show("Pick a goal between 1,000 and 30,000 steps.", error: true)
                        return
                    }
                    await saveSettings(["goal": n], "Step goal saved.")
                    goalSheet = false
                } label: { Text("Save goal") }
                .buttonStyle(.blade)
                Spacer()
            }
            .padding(Theme.gutter)
            .screen("Step goal")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { goalSheet = false } } }
        }
        .presentationDetents([.medium])
    }

    private func saveSettings(_ patch: [String: Any], _ message: String) async {
        do {
            let st: StepsState = try await app.api.postJSON("/steps/settings", json: patch, method: "PATCH")
            s = st
            app.show(message)
            await app.refreshDashboard()
        } catch {
            app.handle(error)
        }
    }

    private func setHealthSync(_ on: Bool) async {
        guard on != HealthSteps.shared.syncEnabled else { return }
        guard on else {
            HealthSteps.shared.syncEnabled = false
            return
        }
        do {
            try await HealthSteps.shared.requestAuthorization()
            HealthSteps.shared.syncEnabled = true
            await app.syncHealthSteps(force: true)
            await load()
        } catch {
            healthSync = false
            app.handle(error)
        }
    }
}
