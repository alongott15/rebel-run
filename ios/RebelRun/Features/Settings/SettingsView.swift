import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppLock.self) private var lock
    @State private var name = ""
    @State private var reminder = Date()
    @State private var remindersOn = Notifications.shared.enabled
    @State private var voiceOn = VoiceCrew.enabled
    @State private var storyVoice = VoiceCrew.storyVoiceEnabled
    @State private var healthSave = HealthKitManager.shared.saveEnabled
    @State private var healthSteps = HealthSteps.shared.syncEnabled
    @State private var healthSleep = HealthSleep.shared.prefillEnabled
    @State private var expiryReminders = SignatureExpiry.remindersEnabled
    @State private var spotify: SpotifyStatus?
    @State private var recalibrate = false
    @State private var confirmLogout = false
    @State private var exportURL: URL?
    @State private var loaded = false

    var body: some View {
        Form {
            if let user = app.user {
                pilotSection(user)
                trainingSection
                TrainingFocusSection()
                runTimingSection(user)
                healthSection
                WeightJourneySection()
                radioSection
                securitySection(user)
                calendarSection(user)
                installSection
                dataSection
                Section {
                    LabeledContent("Base", value: app.serverHost)
                    Button("Sign out") { confirmLogout = true }
                    Button("Sign out & change server", role: .destructive) { Task { await app.logout(); app.forgetServer() } }
                } footer: {
                    Text("Rebel Run · original characters and story. Fonts: Oxanium & Exo 2 (SIL OFL).")
                }
            }
        }
        .font(AppFont.body(16))
        .screen("Settings")
        .confirmationDialog("Sign out of Rebel Run?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await app.logout() } }
        }
        .fullScreenCover(isPresented: $recalibrate) { OnboardingView(recalibrate: true).environment(app) }
        .task { await load() }
    }

    private func load() async {
        if !loaded, let u = app.user {
            loaded = true
            name = u.displayName
            let p = u.profile.reminderTime.split(separator: ":").compactMap { Int($0) }
            reminder = Calendar.current.date(from: DateComponents(hour: p.first ?? 7, minute: p.count > 1 ? p[1] : 0)) ?? Date()
        }
        spotify = try? await SpotifyAPI.status()
    }

    // MARK: sections

    private func pilotSection(_ user: User) -> some View {
        Section("Pilot") {
            HStack {
                TextField("Call sign", text: $name).textContentType(.nickname).submitLabel(.done)
                    .onSubmit { save(["display_name": name.trimmingCharacters(in: .whitespaces)], "Call sign updated.") }
                if name.trimmingCharacters(in: .whitespaces) != user.displayName && !name.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Save") { save(["display_name": name.trimmingCharacters(in: .whitespaces)], "Call sign updated.") }
                }
            }
            Picker("Units", selection: Binding(get: { user.profile.units }, set: { save(["units": $0.rawValue]) })) {
                Text("Kilometres").tag(Units.km)
                Text("Miles").tag(Units.mi)
            }
            NavigationLink { BladePicker() } label: {
                HStack {
                    Text("Blade colour")
                    Spacer()
                    Circle().fill(Theme.blade(app.blade)).frame(width: 18, height: 18).shadow(color: Theme.blade(app.blade), radius: 4)
                }
            }
            LabeledContent("Email", value: user.email)
        }
    }

    private var trainingSection: some View {
        Section {
            Button("Recalibrate plan") { recalibrate = true }
            Toggle("Mission reminders", isOn: $remindersOn)
                .onChange(of: remindersOn) { _, on in
                    Task {
                        if on { remindersOn = await Notifications.shared.requestAndEnable(app: app) } else { Notifications.shared.disable() }
                    }
                }
            DatePicker("Reminder time", selection: $reminder, displayedComponents: .hourAndMinute)
                .onChange(of: reminder) { _, d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    save(["reminder_time": String(format: "%02d:%02d", c.hour ?? 7, c.minute ?? 0)])
                }
            Toggle("Voice crew during runs", isOn: $voiceOn).onChange(of: voiceOn) { _, v in VoiceCrew.enabled = v }
            Toggle("Read story transmissions aloud", isOn: $storyVoice).onChange(of: storyVoice) { _, v in VoiceCrew.storyVoiceEnabled = v }
        } header: { Text("Training") } footer: {
            Text("Reminders fire at your reminder time on mission days, two weeks ahead.")
        }
    }

    @ViewBuilder
    private var healthSection: some View {
        if HealthKitManager.available {
            Section {
                Toggle("Save workouts to Apple Health", isOn: $healthSave)
                    .onChange(of: healthSave) { _, on in
                        HealthKitManager.shared.saveEnabled = on
                        if on { Task { try? await HealthKitManager.shared.requestAuthorization() } }
                    }
                NavigationLink("Import runs from Apple Health") { HealthImportView() }
                Toggle("Sync daily steps", isOn: $healthSteps)
                    .onChange(of: healthSteps) { _, on in Task { await setStepsSync(on) } }
                Toggle("Prefill med-bay sleep", isOn: $healthSleep)
                    .onChange(of: healthSleep) { _, on in Task { await setSleepPrefill(on) } }
                    .accessibilityIdentifier("sleepPrefillToggle")
            } header: { Text("Apple Health") } footer: {
                Text("Runs are saved as outdoor running workouts with their route; Forge, strength and mobility sessions and fitness trials as strength or flexibility workouts. Imports bring in runs from Apple Watch and other apps. Step sync fills in your daily steps goal. Sleep prefill suggests the med-bay sleep rating from last night's sleep; only the 1–5 rating is sent.")
            }
        }
    }

    private func setSleepPrefill(_ on: Bool) async {
        guard on != HealthSleep.shared.prefillEnabled else { return }
        guard on else {
            HealthSleep.shared.prefillEnabled = false
            return
        }
        do {
            try await HealthSleep.shared.requestAuthorization()
            HealthSleep.shared.prefillEnabled = true
        } catch {
            healthSleep = false
            app.handle(error)
        }
    }

    private func runTimingSection(_ user: User) -> some View {
        Section {
            NavigationLink { CityPickerView() } label: {
                LabeledContent("Run timing", value: user.profile.weatherCity ?? "Off")
            }
            .accessibilityIdentifier("runTimingRow")
        } header: { Text("Weather") } footer: {
            Text("Pick a city and the dashboard suggests the coolest window for your next run. Weather data by Open-Meteo.com.")
        }
    }

    @ViewBuilder
    private var installSection: some View {
        let expiration = SignatureExpiry.expiration
        let queued = app.offlineCount
        if SignatureExpiry.isShortLived(expiration) || queued > 0 {
            Section {
                if let expiration, SignatureExpiry.isShortLived(expiration) {
                    LabeledContent("App signature", value: SignatureExpiry.describe(expiration))
                    Toggle("Remind me to re-install", isOn: $expiryReminders)
                        .onChange(of: expiryReminders) { _, on in
                            SignatureExpiry.remindersEnabled = on
                            Task { await SignatureExpiry.reschedule(ask: on) }
                        }
                }
                if queued > 0 {
                    LabeledContent("Waiting to sync", value: "\(queued) workout\(queued == 1 ? "" : "s")")
                    AsyncButton { await app.syncOutbox() } label: { Text("Sync now") }
                }
            } header: { Text("This iPhone") } footer: {
                Text("Free sideloaded installs stop opening after 7 days. Reminders arrive a day and three hours before. Workouts saved without a connection upload automatically when you're back online.")
            }
        }
    }

    private func setStepsSync(_ on: Bool) async {
        guard on != HealthSteps.shared.syncEnabled else { return }
        guard on else {
            HealthSteps.shared.syncEnabled = false
            return
        }
        do {
            try await HealthSteps.shared.requestAuthorization()
            HealthSteps.shared.syncEnabled = true
            await app.syncHealthSteps(force: true)
        } catch {
            healthSteps = false
            app.handle(error)
        }
    }

    private var radioSection: some View {
        Section {
            if let s = spotify {
                if !s.configured {
                    Text("Spotify isn't set up on this server. Its admin can add a Spotify client ID (see the README).")
                        .foregroundStyle(Theme.textDim)
                } else if s.connected {
                    LabeledContent("Spotify", value: "Connected as \(s.displayName ?? "you")")
                    if !s.premium {
                        Text("Spotify Free: playlists open in the Spotify app. Premium lets Rebel Run start and control playback.")
                            .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    NavigationLink("Mission soundtracks") { SoundtrackView() }
                    Button("Disconnect Spotify", role: .destructive) {
                        Task { spotify = try? await SpotifyAPI.disconnect() }
                    }
                } else {
                    AsyncButton {
                        do {
                            switch try await SpotifyAuth.shared.connect() {
                            case .connected: app.show("Spotify connected.")
                            case .denied: app.show("Spotify connection cancelled.", error: true)
                            case .error: app.show("Couldn't connect Spotify. Try again.", error: true)
                            }
                        } catch {
                            if (error as NSError).domain != "com.apple.AuthenticationServices.WebAuthenticationSession" { app.handle(error) }
                        }
                        spotify = try? await SpotifyAPI.status()
                    } label: { Label("Connect Spotify", systemImage: "music.note") }
                }
            } else {
                ProgressView()
            }
        } header: { Text("Ship's radio") } footer: {
            Text("Spotify tokens stay encrypted on your server — never on this phone.")
        }
    }

    private func securitySection(_ user: User) -> some View {
        Section("Security") {
            if lock.available {
                Toggle("Lock with \(lock.biometryName)", isOn: Binding(get: { lock.enabled }, set: { on in Task { await lock.setEnabled(on) } }))
            }
            NavigationLink { PasskeysView() } label: { LabeledContent("Passkeys", value: "\(user.passkeyCount)") }
            NavigationLink("Signed-in devices") { SessionsView() }
            NavigationLink("Change password") { ChangePasswordView() }
            NavigationLink("Security log") { SecurityLogView() }
        }
    }

    private func calendarSection(_ user: User) -> some View {
        Section {
            if user.calendarEnabled {
                AsyncButton {
                    do {
                        let r: CalendarLink = try await app.api.post("/account/calendar")
                        if let w = r.webcalUrl, let url = URL(string: w) { await UIApplication.shared.open(url) }
                        await app.refreshUser()
                    } catch { app.handle(error) }
                } label: { Text("Subscribe again (new link)") }
                AsyncButton {
                    do {
                        let _: OK = try await app.api.delete("/account/calendar")
                        await app.refreshUser()
                        app.show("Calendar feed turned off.")
                    } catch { app.handle(error) }
                } label: { Text("Turn off calendar feed") }
            } else {
                AsyncButton {
                    do {
                        let r: CalendarLink = try await app.api.post("/account/calendar")
                        if let w = r.webcalUrl, let url = URL(string: w) { await UIApplication.shared.open(url) }
                        await app.refreshUser()
                    } catch { app.handle(error) }
                } label: { Label("Add missions to Calendar", systemImage: "calendar.badge.plus") }
            }
        } header: { Text("Calendar") } footer: {
            Text("A private, read-only feed of your missions. Making a new link revokes the old one.")
        }
    }

    private var dataSection: some View {
        Section("Your data") {
            if let exportURL {
                ShareLink(item: exportURL) { Label("Share export file", systemImage: "square.and.arrow.up") }
            } else {
                AsyncButton {
                    do {
                        let data = try await app.api.download("/account/export")
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rebel-run-export.json")
                        try data.write(to: url, options: [.atomic, .completeFileProtection])
                        exportURL = url
                    } catch { app.handle(error) }
                } label: { Label("Export everything (JSON)", systemImage: "arrow.down.doc") }
            }
            NavigationLink { DeleteAccountView() } label: { Text("Delete account").foregroundStyle(Theme.danger) }
        }
    }

    private func save(_ patch: [String: Any], _ message: String? = nil) {
        Task {
            do {
                try await app.updateProfile(patch)
                if let message { app.show(message) }
                await app.refreshDashboard()
                Notifications.shared.refreshIfEnabled(app: app)
            } catch { app.handle(error) }
        }
    }
}

struct BladePicker: View {
    @Environment(AppModel.self) private var app
    @State private var hangar = Remote<Hangar>("/hangar")

    var body: some View {
        ScrollView {
            RemoteView(remote: hangar) { h in
                VStack(spacing: 12) {
                    ForEach(h.items.filter { $0.category == "blade" }) { item in
                        Button {
                            guard item.owned else { return }
                            Task {
                                do {
                                    let updated: Hangar = try await app.api.post("/hangar/equip", ["code": item.code])
                                    hangar.value = updated
                                    await app.didChangeData()
                                } catch { app.handle(error) }
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Capsule().fill(Theme.blade(item.value)).frame(width: 60, height: 8).shadow(color: Theme.blade(item.value), radius: 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(AppFont.body(16, .semibold)).foregroundStyle(Theme.text)
                                    if !item.owned {
                                        Text(item.lockedReason ?? "Unlock in the hangar for \(item.cost) credits")
                                            .font(AppFont.body(12)).foregroundStyle(Theme.textFaint)
                                    }
                                }
                                Spacer()
                                if item.equipped { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok) }
                                else if !item.owned { Image(systemName: "lock.fill").foregroundStyle(Theme.textFaint) }
                            }
                            .holo(padding: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.gutter)
            }
        }
        .screen("Blade colour")
        .task { await hangar.refresh() }
    }
}

struct PasskeysView: View {
    @Environment(AppModel.self) private var app
    @State private var list = Remote<PasskeyList>("/auth/passkeys")
    @State private var adding = false
    @State private var password = ""
    @State private var passkeyName = "iPhone"
    @State private var service = PasskeyService()
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                if let keys = list.value?.passkeys {
                    if keys.isEmpty { Text("No passkeys yet.").foregroundStyle(Theme.textDim) }
                    ForEach(keys) { k in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(k.name).font(AppFont.body(16, .semibold))
                            Text("Added \(Fmt.dateTime(k.createdAt))\(k.lastUsedAt.map { " · used \(Fmt.dateTime($0))" } ?? "")")
                                .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                Task {
                                    do {
                                        let _: OK = try await app.api.delete("/auth/passkeys/\(k.id)")
                                        await list.refresh()
                                        await app.refreshUser()
                                    } catch { app.handle(error) }
                                }
                            }
                        }
                    }
                } else { ProgressView() }
            } footer: { Text("Swipe left to remove a passkey.") }
            Section {
                SecureField("Current password", text: $password).textContentType(.password)
                TextField("Name", text: $passkeyName)
                if let error { Text(error).foregroundStyle(Theme.danger).font(AppFont.body(14)) }
                AsyncButton {
                    error = nil
                    do {
                        try await service.register(api: app.api, password: password, name: passkeyName.isEmpty ? "iPhone" : passkeyName)
                        password = ""
                        app.show("Passkey added.")
                        await list.refresh()
                        await app.refreshUser()
                    } catch PasskeyService.PasskeyError.cancelled {
                    } catch { self.error = error.localizedDescription }
                } label: { Label("Add a passkey", systemImage: "person.badge.key.fill") }
                .disabled(password.isEmpty)
            } header: { Text("Add passkey") } footer: {
                Text("Sign in with Face ID instead of a password. Requires this app build to be linked to your server's domain (see the iOS README).")
            }
        }
        .screen("Passkeys")
        .task { await list.refresh() }
    }
}

struct SessionsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = Remote<SessionList>("/auth/sessions")

    var body: some View {
        Form {
            Section {
                ForEach(list.value?.sessions ?? []) { s in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(device(s.userAgent)).font(AppFont.body(16, .semibold))
                            if s.current { Chip(text: "This device", color: Theme.ok) }
                        }
                        Text("Signed in \(Fmt.dateTime(s.createdAt)) via \(s.method) · last seen \(Fmt.dateTime(s.lastSeenAt))")
                            .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                        if let ip = s.ip { Text(ip).font(AppFont.body(12)).foregroundStyle(Theme.textFaint) }
                    }
                    .swipeActions {
                        if !s.current {
                            Button("Sign out", role: .destructive) {
                                Task {
                                    do { let _: OK = try await app.api.delete("/auth/sessions/\(s.id)"); await list.refresh() } catch { app.handle(error) }
                                }
                            }
                        }
                    }
                }
            } footer: { Text("Swipe left to sign out another device.") }
            Section {
                AsyncButton {
                    do {
                        let _: [String: Int] = try await app.api.post("/auth/sessions/revoke-others")
                        await list.refresh()
                        app.show("Signed out everywhere else.")
                    } catch { app.handle(error) }
                } label: { Text("Sign out all other devices").foregroundStyle(Theme.danger) }
            }
        }
        .screen("Devices")
        .task { await list.refresh() }
        .refreshable { await list.refresh() }
    }

    private func device(_ ua: String?) -> String {
        guard let ua else { return "Unknown device" }
        if ua.contains("RebelRun-iOS") { return "Rebel Run for iPhone" }
        if ua.contains("iPhone") { return "iPhone · Safari" }
        if ua.contains("iPad") { return "iPad" }
        if ua.contains("Android") { return "Android" }
        if ua.contains("Mac") { return "Mac" }
        if ua.contains("Windows") { return "Windows" }
        return "Browser"
    }
}

struct ChangePasswordView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                SecureField("Current password", text: $current).textContentType(.password)
                SecureField("New password", text: $new).textContentType(.newPassword)
            } footer: { Text("At least 10 characters. Other devices will be signed out.") }
            if let error { Text(error).foregroundStyle(Theme.danger) }
            AsyncButton {
                error = nil
                do {
                    let _: OK = try await app.api.post("/auth/password", ["current_password": current, "new_password": new])
                    app.show("Password changed.")
                    dismiss()
                } catch { self.error = error.localizedDescription }
            } label: { Text("Change password") }
            .disabled(current.isEmpty || new.count < 10)
        }
        .screen("Password")
    }
}

struct SecurityLogView: View {
    @State private var log = Remote<SecurityLog>("/account/security-log")
    var body: some View {
        List(log.value?.events ?? [], id: \.self) { e in
            VStack(alignment: .leading, spacing: 3) {
                Text(e.event.replacingOccurrences(of: "_", with: " ").capitalized).font(AppFont.body(15, .semibold))
                Text("\(Fmt.dateTime(e.at))\(e.ip.map { " · \($0)" } ?? "")").font(AppFont.body(12)).foregroundStyle(Theme.textDim)
            }
            .listRowBackground(Theme.panel)
        }
        .screen("Security log")
        .task { await log.refresh() }
    }
}

struct DeleteAccountView: View {
    @Environment(AppModel.self) private var app
    @State private var password = ""
    @State private var confirm = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Text("This permanently deletes your account, plan, runs, routes and badges from the server. It can't be undone.")
                SecureField("Password", text: $password).textContentType(.password)
                if let error { Text(error).foregroundStyle(Theme.danger) }
                Button("Delete my account", role: .destructive) { confirm = true }.disabled(password.isEmpty)
            } footer: { Text("Export your data first if you want to keep a copy.") }
        }
        .screen("Delete account")
        .confirmationDialog("Delete your account forever?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete forever", role: .destructive) {
                Task {
                    do {
                        let _: OK = try await app.api.post("/account/delete", ["password": password])
                        app.signOutLocally()
                        TrackerStore.clear()
                        app.show("Account deleted.")
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
    }
}
