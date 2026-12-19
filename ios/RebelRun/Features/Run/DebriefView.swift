import SwiftUI

/// Post-run debrief: confirm distance, rate effort, add notes, save (and optionally write to Apple Health).
struct DebriefView: View {
    var run: RunController
    var onSaved: (RunSaveResponse) -> Void
    var onDiscard: () -> Void
    /// Saved on the iPhone because there was no signal; uploads later.
    var onQueued: () -> Void = {}

    @Environment(AppModel.self) private var app
    @State private var distance = ""
    @State private var rpe: Int?
    @State private var notes = ""
    @State private var fueled: Bool?
    @State private var saveToHealth = HealthKitManager.shared.saveEnabled
    @State private var error: String?
    @State private var confirmDiscard = false

    var body: some View {
        let t = run.tracker
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Debrief").font(AppFont.display(30)).foregroundStyle(Theme.text).padding(.top, 12)
                HStack {
                    StatTile(label: "Distance", value: Fmt.dist(t.distanceKm, run.units, digits: 2), unit: Fmt.unit(run.units))
                    StatTile(label: "Time", value: Fmt.clock(t.movingSec()))
                    StatTile(label: "Avg pace", value: Fmt.pace(t.averagePace, run.units))
                }
                .holo(hud: true)
                if t.snap.segments.contains(where: { $0.count > 1 }) {
                    LiveMap(segments: t.snap.segments, color: Theme.blade(app.blade))
                        .frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusLg, style: .continuous))
                        .allowsHitTesting(false)
                }
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Distance (\(Fmt.unit(run.units)))")
                    TextField("", text: $distance).keyboardType(.decimalPad).holoField()
                    Text(t.snap.gpsEnabled ? "Correct it if the GPS drifted." : "Treadmill run — enter the distance shown on the machine.")
                        .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                }
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "How hard did it feel?")
                    ScalePicker(range: 1...10, value: $rpe, color: RPE.color)
                    if let rpe { Text("\(rpe) · \(RPE.label(rpe))").font(AppFont.body(13)).foregroundStyle(RPE.color(rpe)) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Notes")
                    TextField("", text: $notes, prompt: Text("How did it go?").foregroundStyle(Theme.textFaint), axis: .vertical)
                        .lineLimit(2...5).holoField()
                }
                if run.mission?.isBoss == true {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Did you fuel this boss fight?")
                        Text("Eaten before, carbs during if it was over 75 minutes.").font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                        HStack(spacing: 10) {
                            Button { fueled = true } label: { Label("Yes, fuelled", systemImage: "flame.fill") }
                                .buttonStyle(BladeButtonStyle(kind: fueled == true ? .primary : .ghost))
                                .accessibilityAddTraits(fueled == true ? .isSelected : [])
                            Button { fueled = false } label: { Text("Not really") }
                                .buttonStyle(BladeButtonStyle(kind: fueled == false ? .primary : .ghost))
                                .accessibilityAddTraits(fueled == false ? .isSelected : [])
                        }
                    }
                }
                if HealthKitManager.available {
                    Toggle(isOn: $saveToHealth) {
                        Label("Save to Apple Health", systemImage: "heart.fill").font(AppFont.body(16, .medium)).foregroundStyle(Theme.text)
                    }
                    .holo(padding: 14)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(AppFont.body(14)).foregroundStyle(Theme.danger)
                }
                AsyncButton { await save() } label: { Label("Save to logbook", systemImage: "tray.and.arrow.down.fill") }
                    .buttonStyle(.blade)
                Button("Discard run", role: .destructive) { confirmDiscard = true }
                    .font(AppFont.body(15, .medium)).frame(maxWidth: .infinity).padding(.top, 4)
            }
            .padding(Theme.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(SpaceBackground())
        .keyboardDoneButton()
        .onAppear {
            app.warmUp()   // the server may have gone to sleep during the run
            if distance.isEmpty { distance = t.distanceKm > 0 ? Fmt.dist(t.distanceKm, run.units, digits: 2) : "" }
        }
        .confirmationDialog("Discard this run? It won't be saved anywhere.", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive, action: onDiscard)
        }
    }

    private func save() async {
        error = nil
        let t = run.tracker
        guard let value = Double(distance.replacingOccurrences(of: ",", with: ".")), value > 0 else {
            error = "Enter the distance you ran."
            return
        }
        let km = Fmt.toKm(value, run.units)
        let moving = Int(t.movingSec().rounded())
        guard moving >= 30 else { error = "That run is too short to log (under 30 seconds)."; return }
        guard let start = t.snap.startedAt else { return }
        let segments = t.apiSegments
        var body: [String: Any] = [
            "client_id": t.snap.clientId,
            "started_at": Fmt.isoTimestamp(start),
            "distance_km": (km * 1000).rounded() / 1000,
            "duration_sec": moving,
            "elapsed_sec": Int(t.elapsedSec().rounded()),
            "source": segments.isEmpty ? "manual" : "gps",
        ]
        if let rpe { body["rpe"] = rpe }
        if let fueled { body["fueled"] = fueled }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { body["notes"] = trimmed }
        if let m = run.mission { body["workout_id"] = m.id }
        if !segments.isEmpty { body["segments"] = segments }
        func writeHealth() {
            if saveToHealth {
                HealthKitManager.shared.saveEnabled = true
                let end = t.snap.finishedAt ?? Date()
                let locations = t.locations
                let title = run.mission?.title
                Task {
                    try? await HealthKitManager.shared.saveRun(start: start, end: end, distanceKm: km, locations: locations,
                                                               missionTitle: title)
                }
            } else {
                HealthKitManager.shared.saveEnabled = false
            }
        }
        do {
            let result: RunSaveResponse = try await app.api.postJSON("/runs", json: body)
            writeHealth()
            TrackerStore.clear()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onSaved(result)
        } catch APIError.network {
            // No signal: the run waits on the iPhone and uploads on the next launch (idempotent by client_id).
            app.queueOffline(kind: "run", path: "/runs", json: body)
            writeHealth()
            TrackerStore.clear()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onQueued()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Rewards after saving a run: XP, credits, rank-ups and badges.
struct RewardView: View {
    var result: RunSaveResponse
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Kicker(result.title, color: Theme.gold).padding(.top, 28)
                if let r = result.reward {
                    VStack(spacing: 6) {
                        Text("+\(r.xpGained)").font(AppFont.display(64, .heavy)).foregroundStyle(Theme.gold)
                            .shadow(color: Theme.gold.opacity(0.6), radius: 16)
                            .scaleEffect(shown ? 1 : 0.4).opacity(shown ? 1 : 0)
                        Text("XP").font(AppFont.display(18)).foregroundStyle(Theme.textDim)
                        if r.creditsGained > 0 {
                            Label("+\(r.creditsGained) credits", systemImage: "seal.fill")
                                .font(AppFont.display(16)).foregroundStyle(Theme.text)
                        }
                    }
                    if r.rankUp {
                        VStack(spacing: 10) {
                            RankEmblem(index: r.rank.index, size: 80)
                            Kicker("Promotion", color: Theme.gold)
                            Text(r.rank.name).font(AppFont.display(26)).foregroundStyle(Theme.text)
                        }
                        .holo(hud: true, tint: Theme.gold)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(r.rank.name).font(AppFont.display(17)).foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(r.xpTotal) XP").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            }
                            BladeBar(value: shown ? r.rank.progress : 0)
                        }
                        .holo()
                    }
                    ForEach(r.unlocked) { a in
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
                    if r.streak.current > 0 {
                        Label("Hyperlane streak: \(r.streak.current) week\(r.streak.current == 1 ? "" : "s")", systemImage: "link")
                            .font(AppFont.body(15, .medium)).foregroundStyle(Theme.textDim)
                    }
                }
                HStack {
                    StatTile(label: "Distance", value: Fmt.dist(result.run.distanceKm, app.units, digits: 2), unit: Fmt.unit(app.units))
                    StatTile(label: "Time", value: Fmt.clock(Double(result.run.durationSec)))
                }
                .holo()
                Button("Continue") { dismiss() }.buttonStyle(.blade)
            }
            .padding(Theme.gutter)
        }
        .background(SpaceBackground())
        .presentationDragIndicator(.visible)
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6).delay(0.2)) { shown = true }
        }
    }
}
