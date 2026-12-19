import SwiftUI

/// Daily recovery check-in summary card.
struct MedBayCard: View {
    var recovery: Recovery
    var onScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cross.case.fill").foregroundStyle(Theme.level(recovery.advice.level))
                Text("Med-bay").font(AppFont.display(18)).foregroundStyle(Theme.text)
                Spacer()
                if recovery.today != nil {
                    Button("Rescan", action: onScan).font(AppFont.body(13, .semibold))
                }
            }
            if let t = recovery.today {
                HStack(spacing: 16) {
                    ZStack {
                        RingGauge(value: Double(t.readiness) / 100, color: Theme.level(t.level), lineWidth: 7)
                        Text("\(t.readiness)").font(AppFont.display(18)).foregroundStyle(Theme.text)
                    }
                    .frame(width: 62, height: 62)
                    .accessibilityLabel("Readiness \(t.readiness) of 100")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(recovery.advice.headline).font(AppFont.body(16, .semibold)).foregroundStyle(Theme.level(t.level))
                        Text(recovery.advice.text).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if recovery.recent.count > 1 {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(recovery.recent.reversed(), id: \.date) { c in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Theme.level(c.level).opacity(0.8))
                                .frame(height: max(4, CGFloat(c.readiness) * 0.36))
                        }
                    }
                    .frame(height: 38, alignment: .bottom)
                    .accessibilityLabel("Readiness over recent scans")
                }
            } else {
                Text("How are the legs today? A 30-second scan tunes today's advice.")
                    .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                Button(action: onScan) { Label("Start scan", systemImage: "waveform.path.ecg") }
                    .buttonStyle(.bladeSecondary)
            }
        }
        .holo()
    }
}

struct MedBayScanSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var sleep: Int?
    @State private var soreness: Int?
    @State private var energy: Int?
    @State private var pain = false
    @State private var note = ""
    @State private var error: String?
    /// Last night's sleep from Apple Health, when the pilot turned on the prefill.
    @State private var healthSleep: TimeInterval?

    private let scales: [(String, [String])] = [
        ("How did you sleep?", ["Terrible", "Poor", "OK", "Good", "Great"]),
        ("Muscle soreness", ["None", "Light", "Some", "Sore", "Very sore"]),
        ("Energy right now", ["Drained", "Low", "OK", "Good", "Charged"]),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("30 seconds. Honest answers keep you training.").font(AppFont.body(15)).foregroundStyle(Theme.textDim)
                    scale(0, $sleep, good: { $0 >= 4 })
                    if let healthSleep {
                        Label("Apple Health: \(MedBayScanSheet.sleepText(healthSleep)) asleep last night", systemImage: "bed.double.fill")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                            .accessibilityIdentifier("healthSleepHint")
                    }
                    scale(1, $soreness, good: { $0 <= 2 })
                    scale(2, $energy, good: { $0 >= 4 })
                    Toggle(isOn: $pain) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sharp or unusual pain").font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
                            Text("Pain that changes how you move, not normal muscle tiredness.")
                                .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        }
                    }
                    .tint(Theme.danger)
                    .holo(padding: 14)
                    FieldLabel(text: "Note (optional)")
                    TextField("", text: $note, prompt: Text("e.g. left calf tight").foregroundStyle(Theme.textFaint), axis: .vertical)
                        .lineLimit(1...3)
                        .holoField()
                    if let error { Text(error).font(AppFont.body(14)).foregroundStyle(Theme.danger) }
                    AsyncButton { await save() } label: { Label("Complete scan", systemImage: "heart.fill") }
                        .buttonStyle(.blade)
                        .disabled(sleep == nil || soreness == nil || energy == nil)
                }
                .padding(Theme.gutter)
            }
            .screen("Med-bay scan")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                if let t = app.dashboard?.recovery.today {
                    sleep = t.sleep; soreness = t.soreness; energy = t.energy; pain = t.pain; note = t.note ?? ""
                }
            }
            .task { await prefillSleep() }
        }
        .presentationDetents([.large])
    }

    private func scale(_ i: Int, _ binding: Binding<Int?>, good: @escaping (Int) -> Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(scales[i].0).font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
            ScalePicker(range: 1...5, value: binding,
                        color: { good($0) ? Theme.ok : ($0 == 3 ? Theme.warn : Theme.danger) },
                        label: { scales[i].1[$0 - 1] })
                .font(AppFont.body(11))
            if let v = binding.wrappedValue {
                Text(scales[i].1[v - 1]).font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
            }
        }
    }

    static func sleepText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        return "\(minutes / 60) h \(String(format: "%02d", minutes % 60)) min"
    }

    /// Suggests the sleep rating from Apple Health; a rating already given today is never overwritten.
    private func prefillSleep() async {
        guard HealthSleep.shared.prefillEnabled, HealthKitManager.available,
              let seconds = try? await HealthSleep.shared.lastNight() else { return }
        healthSleep = seconds
        if sleep == nil { sleep = HealthSleep.rating(hours: seconds / 3600) }
    }

    private func save() async {
        guard let sleep, let soreness, let energy else { return }
        error = nil
        do {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            let r: CheckInResponse = try await app.api.postJSON("/checkins/today", json: [
                "sleep": sleep, "soreness": soreness, "energy": energy, "pain": pain,
                "note": trimmed.isEmpty ? NSNull() : trimmed,
            ], method: "PUT")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if let reward = r.reward, reward.xpGained > 0 { app.show("Scan complete · +\(reward.xpGained) XP") }
            await app.refreshDashboard()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
