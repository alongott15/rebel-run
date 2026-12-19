import SwiftUI

/// Colours for the feels-like heat bands.
enum HeatColors {
    static func color(_ level: String) -> Color {
        switch level {
        case "ok": return Theme.ok
        case "warm": return Theme.gold
        case "hot": return Theme.warn
        default: return Theme.danger
        }
    }
}

/// Required credit line for the free weather data.
struct WeatherAttribution: View {
    var attribution: Attribution?
    var body: some View {
        let name = attribution?.name ?? "Open-Meteo.com"
        let url = URL(string: attribution?.url ?? "https://open-meteo.com/") ?? URL(string: "https://open-meteo.com/")!
        HStack(spacing: 4) {
            Text("Weather data by").foregroundStyle(Theme.textFaint)
            Link(name, destination: url)
        }
        .font(AppFont.body(11))
    }
}

/// Feels-like temperature per hour, coloured by heat band, with the suggested window outlined.
struct HeatStripView: View {
    var day: WeatherDay
    var from: Int?
    var to: Int?

    var body: some View {
        let hours = day.hours.filter { $0.hour <= 21 }
        HStack(spacing: 2) {
            ForEach(hours) { h in
                let level = HeatBand.level(h.feels)
                let inWindow = from.map { h.hour >= $0 } == true && to.map { h.hour < $0 } == true
                VStack(spacing: 3) {
                    Text("\(Int(h.feels.rounded()))°")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(RoundedRectangle(cornerRadius: 4).fill(HeatColors.color(level).opacity(inWindow ? 0.55 : 0.22)))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(inWindow ? Theme.text : .clear, lineWidth: 1.5))
                    Text(h.hour % 3 == 0 ? String(format: "%02d", h.hour) : " ")
                        .font(.system(size: 9).monospacedDigit()).foregroundStyle(Theme.textFaint)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Feels-like temperatures from \(hours.first?.hour ?? 5):00 to \(hours.last?.hour ?? 21):00")
    }
}

/// Dashboard card: the coolest window for the next run in the pilot's city.
struct RunTimingCard: View {
    var city: String
    @Environment(AppModel.self) private var app
    @State private var weather: Weather?
    @State private var error: Error?
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Run timing · \(city)", systemImage: "sun.max.fill")
                    .font(AppFont.kicker(12)).foregroundStyle(Theme.textDim).textCase(.uppercase)
                Spacer()
                NavigationLink("Change") { CityPickerView() }
                    .font(AppFont.body(13, .semibold))
            }
            if loading && weather == nil {
                Text("Checking the skies…").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
            } else if let error, weather == nil {
                HStack {
                    Text(error.localizedDescription).font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    Spacer()
                    Button("Retry") { Task { await load() } }.buttonStyle(.bladeGhost)
                }
            } else if let a = weather?.advice {
                adviceView(a)
            } else if weather != nil {
                Text("No forecast window left for today or tomorrow.").font(AppFont.body(14)).foregroundStyle(Theme.textDim)
            }
            WeatherAttribution(attribution: weather?.attribution)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .holo()
        .accessibilityIdentifier("runTimingCard")
        .task(id: city) { await load() }
    }

    @ViewBuilder
    private func adviceView(_ a: WeatherAdvice) -> some View {
        let when = a.isToday ? "today" : "tomorrow"
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(a.mission.map { "\($0.title), \(when)" } ?? "Best time to run \(when)")
                    .font(AppFont.display(18)).foregroundStyle(Theme.text)
                HStack(spacing: 4) {
                    Text("\(a.window.start)–\(a.window.end)").font(AppFont.body(14, .semibold).monospacedDigit()).foregroundStyle(Theme.text)
                    Text("· feels like \(Int(a.window.feelsMax.rounded()))°C" + (a.window.uvMax >= 3 ? " · UV \(Int(a.window.uvMax.rounded()))" : ""))
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                }
            }
            Spacer(minLength: 6)
            Chip(text: HeatBand.label(a.level), color: HeatColors.color(a.level))
        }
        if let day = weather?.days.first(where: { $0.date == a.date }) {
            HeatStripView(day: day, from: a.window.startHour, to: a.window.startHour + max(1, Int((Double(a.minutes) / 60).rounded(.up))))
        }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(a.tips, id: \.self) { tip in
                HStack(alignment: .top, spacing: 6) {
                    Text("•").foregroundStyle(Theme.textFaint)
                    Text(tip).fixedSize(horizontal: false, vertical: true)
                }
                .font(AppFont.body(13)).foregroundStyle(Theme.text)
            }
        }
        Text("Sunrise \(a.sunrise) · sunset \(a.sunset) · about \(a.minutes) min out")
            .font(AppFont.body(12)).foregroundStyle(Theme.textDim)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            weather = try await app.api.get("/weather")
            error = nil
        } catch {
            self.error = error
            app.handle(error, silent: true)
        }
    }
}

/// Pick a city (never GPS). Only its rounded coordinates are stored and sent to the weather service.
struct CityPickerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [WeatherPlace]?
    @State private var searchError: String?
    @State private var saving = false

    private var current: String? { app.user?.profile.weatherCity ?? app.dashboard?.weather?.name }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Heat-aware run timing")
                    Text("Pick your city and the dashboard suggests the coolest window for your next run, with heat, UV and darkness tips. Only the city is stored (rounded to about 1 km); your location is never read.")
                        .font(AppFont.body(14)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    if let current {
                        HStack {
                            Label(current, systemImage: "sun.max.fill").font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                            Spacer()
                            Button("Turn off") { Task { await clear() } }
                                .buttonStyle(.bladeGhost).disabled(saving)
                                .accessibilityIdentifier("weatherOff")
                        }
                    }
                }
                .holo()

                VStack(alignment: .leading, spacing: 10) {
                    FieldLabel(text: "City")
                    TextField(current == nil ? "Search a city, e.g. Tel Aviv" : "Search another city", text: $query)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .holoField()
                        .accessibilityIdentifier("citySearch")
                    if let searchError {
                        Text(searchError).font(AppFont.body(13)).foregroundStyle(Theme.warn)
                    }
                    if let results, results.isEmpty {
                        Text("No places found.").font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                    }
                    ForEach(results ?? []) { p in
                        Button { Task { await choose(p) } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                                    Text(p.region).font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Theme.textFaint)
                            }
                            .padding(.vertical, 10).padding(.horizontal, 12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.space1.opacity(0.6)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(saving)
                        .accessibilityIdentifier("cityOption")
                    }
                    WeatherAttribution(attribution: nil)
                }
                .holo()
            }
            .padding(Theme.gutter)
        }
        .screen("Run timing")
        .task(id: query) { await search() }
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else { results = nil; searchError = nil; return }
        try? await Task.sleep(for: .milliseconds(350))
        if Task.isCancelled { return }
        do {
            let r: WeatherPlaces = try await app.api.get("/weather/places", query: [URLQueryItem(name: "q", value: String(term.prefix(60)))])
            if Task.isCancelled { return }
            results = r.places
            searchError = nil
        } catch {
            if Task.isCancelled { return }
            searchError = error.localizedDescription
        }
    }

    private func choose(_ p: WeatherPlace) async {
        saving = true
        defer { saving = false }
        do {
            let _: WeatherLocationResponse = try await app.api.put("/weather/location", WeatherLocation(name: p.name, lat: p.lat, lon: p.lon))
            await app.refreshUser()
            await app.refreshDashboard()
            app.show("Run timing set for \(p.name).")
            dismiss()
        } catch {
            app.handle(error)
        }
    }

    private func clear() async {
        saving = true
        defer { saving = false }
        do {
            let _: WeatherLocationResponse = try await app.api.delete("/weather/location")
            await app.refreshUser()
            await app.refreshDashboard()
            app.show("Run timing turned off.")
        } catch {
            app.handle(error)
        }
    }
}
