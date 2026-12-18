import SwiftUI

/// Settings › Weight journey: opt in or out, numbers vs trend only, details for the energy estimate, Apple Health sync.
struct WeightJourneySection: View {
    @Environment(AppModel.self) private var app
    @State private var settings: BodySettings?
    @State private var height = ""
    @State private var year = ""
    @State private var healthSync = HealthBody.shared.syncEnabled

    var body: some View {
        Section {
            if let s = settings {
                Toggle(isOn: Binding(get: { s.enabled }, set: { on in
                    save(["enabled": on], on ? "Weight journey on." : "Weight journey off. Your data stays until you delete it.")
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weight-loss journey")
                        Text("Weigh-ins, a fuel plan tied to your training, and strength & mobility rewards.")
                            .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                    }
                }
                if !s.enabled {
                    NavigationLink("What is it?") { BodyView() }
                }
                if s.enabled {
                    NavigationLink("Open weight journey") { BodyView() }
                    Picker("Show", selection: Binding(get: { s.display }, set: { save(["display": $0]) })) {
                        Text("Numbers").tag("numbers")
                        Text("Trend only").tag("trend")
                    }
                    HStack {
                        Text("Height (cm)")
                        Spacer()
                        TextField("Not set", text: $height).keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 110)
                    }
                    HStack {
                        Text("Birth year")
                        Spacer()
                        TextField("Not set", text: $year).keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 110)
                    }
                    if detailsChanged(s) {
                        Button("Save height & birth year") { saveDetails() }
                    }
                    Picker("Sex", selection: Binding(get: { s.sex ?? "" }, set: { v in
                        save(["sex": v.isEmpty ? NSNull() as Any : v as Any])
                    })) {
                        Text("Not set").tag("")
                        Text("Female").tag("female")
                        Text("Male").tag("male")
                    }
                    if HealthKitManager.available {
                        Toggle("Sync weight with Apple Health", isOn: $healthSync)
                            .onChange(of: healthSync) { _, on in Task { await setHealthSync(on) } }
                        if healthSync {
                            AsyncButton { await app.syncHealthWeight(force: true); await load(); app.show("Apple Health checked.") } label: {
                                Text("Import from Apple Health now")
                            }
                        }
                    }
                }
            } else {
                ProgressView()
            }
        } header: { Text("Weight journey") } footer: {
            Text(settings?.enabled == true
                 ? "“Trend only” hides kilograms everywhere and shows the direction instead. Height, birth year and sex make the fuel plan more accurate. Weigh-ins are private and never leave your server."
                 : "Optional. Losing weight slowly while you train, with a fuel plan that protects your long runs. Not medical advice.")
        }
        .task(id: app.dataVersion) { await load() }
    }

    private func detailsChanged(_ s: BodySettings) -> Bool {
        height.trimmingCharacters(in: .whitespaces) != (s.heightCm.map { BodyFmt.pace($0) } ?? "")
            || year.trimmingCharacters(in: .whitespaces) != (s.birthYear.map(String.init) ?? "")
    }

    private func load() async {
        do {
            let st: BodyState = try await app.api.get("/body")
            apply(st.settings)
        } catch {
            app.handle(error, silent: true)
        }
    }

    private func apply(_ s: BodySettings) {
        settings = s
        height = s.heightCm.map { BodyFmt.pace($0) } ?? ""
        year = s.birthYear.map(String.init) ?? ""
    }

    private func save(_ patch: [String: Any], _ message: String? = nil) {
        Task {
            do {
                let st: BodyState = try await app.api.postJSON("/body/settings", json: patch, method: "PUT")
                apply(st.settings)
                if let message { app.show(message) }
                await app.didChangeData()
            } catch {
                app.handle(error)
                await load()
            }
        }
    }

    private func saveDetails() {
        var patch: [String: Any] = [:]
        let h = height.trimmingCharacters(in: .whitespaces)
        let y = year.trimmingCharacters(in: .whitespaces)
        if h.isEmpty { patch["height_cm"] = NSNull() } else if let v = Double(h.replacingOccurrences(of: ",", with: ".")) { patch["height_cm"] = v } else {
            app.show("Enter your height in cm, e.g. 178.", error: true); return
        }
        if y.isEmpty { patch["birth_year"] = NSNull() } else if let v = Int(y) { patch["birth_year"] = v } else {
            app.show("Enter your birth year, e.g. 1992.", error: true); return
        }
        save(patch, "Details saved.")
    }

    private func setHealthSync(_ on: Bool) async {
        guard on != HealthBody.shared.syncEnabled else { return }
        guard on else {
            HealthBody.shared.syncEnabled = false
            return
        }
        do {
            try await HealthBody.shared.requestAuthorization()
            HealthBody.shared.syncEnabled = true
            await app.syncHealthWeight(force: true)
        } catch {
            healthSync = false
            app.handle(error)
        }
    }
}
