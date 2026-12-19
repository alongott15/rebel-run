import XCTest

/// Drives the real app against a local Rebel Run server (http://localhost:5000) and captures screenshots.
/// CI starts the Flask backend before running this; skipped when no server is reachable.
final class AppTourUITests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUpWithError() throws {
        continueAfterFailure = false
        // CI sets REBELRUN_TOUR=1 (via TEST_RUNNER_REBELRUN_TOUR): there the tour must run, never skip.
        let required = ProcessInfo.processInfo.environment["REBELRUN_TOUR"] == "1"
        var reachable = false
        // A freshly booted simulator can be slow over its first requests, so keep trying for a while on CI.
        for _ in 0..<(required ? 12 : 1) where !reachable {
            reachable = Self.serverAnswers()
            if !reachable && required { Thread.sleep(forTimeInterval: 2) }
        }
        guard reachable else {
            if required {
                throw NSError(domain: "AppTour", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "No Rebel Run server answered at localhost:5000"])
            }
            throw XCTSkip("No local Rebel Run server — skipping the UI tour")
        }
        app = XCUIApplication()
        addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            for label in ["Allow While Using App", "Allow Once", "Allow", "OK", "Not Now", "Don’t Allow"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app.launchArguments += ["-uiTesting"]
        app.launch()
    }

    private static func serverAnswers() -> Bool {
        let sem = DispatchSemaphore(value: 0)
        var ok = false
        var req = URLRequest(url: URL(string: "http://localhost:5000/api/auth/config")!)
        req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            ok = (resp as? HTTPURLResponse)?.statusCode == 200
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + 10)
        return ok
    }

    private func snap(_ name: String) {
        shot += 1
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = String(format: "%02d-%@", shot, name)
        a.lifetime = .keepAlways
        add(a)
    }

    private func tapWhenReady(_ e: XCUIElement, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "\(e) never appeared", file: file, line: line)
        let deadline = Date().addingTimeInterval(timeout)
        while !e.isHittable || !e.isEnabled, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        e.tap()
    }

    private func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    /// Taps a button that closes its screen, again if the first tap landed during an animation.
    private func tapUntilGone(_ e: XCUIElement) {
        for _ in 0..<4 where e.exists {
            if e.isHittable { e.tap() }
            pause(1.5)
        }
    }

    /// Taps a field until it has keyboard focus, then types.
    private func type(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(field) never appeared", file: file, line: line)
        for _ in 0..<4 {
            field.tap()
            pause(0.6)
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { break }
        }
        field.typeText(text)
    }

    /// Location permission alerts belong to SpringBoard.
    private func allowSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow While Using App", "Allow Once"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 2) { b.tap(); return }
        }
    }

    func testTour() throws {
        // Server setup
        let server = app.textFields["serverField"]
        XCTAssertTrue(server.waitForExistence(timeout: 20))
        snap("server-setup")
        type("http://localhost:5000", into: server)
        tapWhenReady(app.buttons["Connect"])

        // Enlist
        // A freshly booted simulator can take a while over its first request.
        tapWhenReady(app.segmentedControls.buttons["Enlist"], timeout: 60)
        type("Alon", into: app.textFields["nameField"])
        type("pilot\(Int(Date().timeIntervalSince1970))@rebel.run", into: app.textFields["emailField"])
        type("nebula runner 42 kilometres", into: app.secureTextFields["passwordField"])
        snap("enlist")
        tapWhenReady(app.buttons["authSubmit"])

        // Onboarding
        // Password hashing on a cold CI runner can take a while.
        XCTAssertTrue(app.staticTexts["Call sign".uppercased()].waitForExistence(timeout: 60) || app.buttons["Continue"].exists)
        app.buttons["Violet"].tap()
        snap("onboarding-pilot")
        tapWhenReady(app.buttons["Continue"])
        pause(1)
        tapWhenReady(app.buttons["Returning runner"].firstMatch.exists ? app.buttons["Returning runner"].firstMatch : app.staticTexts["Returning runner"])
        snap("onboarding-origin")
        tapWhenReady(app.buttons["Continue"])
        pause(1)
        type("Tel Aviv Marathon\n", into: app.textFields.firstMatch)
        pause(0.8)
        snap("onboarding-target")
        tapWhenReady(app.buttons["Continue"])
        pause(1)
        snap("onboarding-schedule")
        tapWhenReady(app.buttons["Continue"])
        XCTAssertTrue(app.staticTexts["Ally Sabo Renn · Boss Sandlord Grusk"].waitForExistence(timeout: 20))
        snap("onboarding-briefing")
        tapWhenReady(app.buttons["Engage hyperdrive"])

        // Opening crawl
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 20))
        pause(5)
        snap("crawl-logo")
        pause(10)
        snap("crawl")
        skip.tap()

        // Story transmissions
        let ack = app.buttons["Acknowledge"]
        XCTAssertTrue(ack.waitForExistence(timeout: 15))
        pause(3)
        snap("transmission-intro")
        ack.tap()
        XCTAssertTrue(ack.waitForExistence(timeout: 10))
        pause(3)
        snap("transmission-dunerra")
        ack.tap()

        // Command deck
        XCTAssertTrue(app.staticTexts["Med-bay"].waitForExistence(timeout: 15))
        pause(1.5)
        snap("dashboard")
        app.swipeUp()
        pause(1)
        snap("dashboard-scrolled")

        // Med-bay scan
        let scan = app.buttons["Start scan"]
        if scan.exists {
            scan.tap()
            for label in ["Good", "Light", "Charged"] { tapWhenReady(app.buttons[label].firstMatch) }
            snap("medbay-scan")
            tapWhenReady(app.buttons["Complete scan"])
            pause(2)
        }

        // Free run → launch bay → live → debrief → reward
        app.swipeDown()
        tapWhenReady(app.buttons["Free run"])
        allowSystemAlerts()
        XCTAssertTrue(app.buttons["Ignite"].waitForExistence(timeout: 10))
        pause(1.5)
        snap("launch-bay")
        app.buttons["Ignite"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 15))
        pause(33)
        snap("live-run")
        app.buttons["Pause"].tap()
        tapWhenReady(app.buttons["Finish run"])
        tapWhenReady(app.buttons["Finish & debrief"])
        XCTAssertTrue(app.staticTexts["Debrief"].waitForExistence(timeout: 10))
        app.buttons["4"].firstMatch.tap()          // effort, before the keyboard is up
        type("0.15", into: app.textFields.firstMatch)
        tapWhenReady(app.toolbars.buttons["Done"].exists ? app.toolbars.buttons["Done"] : app.buttons["Done"].firstMatch)
        snap("debrief")
        app.swipeUp()
        tapWhenReady(app.buttons["Save to logbook"])
        let cont = app.buttons["Continue"]
        if cont.waitForExistence(timeout: 15) {
            pause(1.5)
            snap("reward")
            cont.tap()
        }

        // Missions
        tapWhenReady(app.tabBars.buttons["Missions"])
        pause(2)
        snap("missions")

        // Logbook
        tapWhenReady(app.tabBars.buttons["Logbook"])
        pause(2)
        snap("logbook")

        // Galaxy
        tapWhenReady(app.tabBars.buttons["Galaxy"])
        pause(2)
        snap("galaxy-map")
        for section in ["Crew", "Hangar", "Badges"] {
            tapWhenReady(app.segmentedControls.buttons[section])
            pause(1.5)
            snap("galaxy-\(section.lowercased())")
        }

        // Settings
        tapWhenReady(app.tabBars.buttons["Settings"])
        pause(1.5)
        snap("settings")

        // Weight journey: opt in from Settings
        let what = app.buttons["What is it?"]
        for _ in 0..<6 where !what.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(what)
        let setupWeight = app.textFields["setupWeight"]
        XCTAssertTrue(setupWeight.waitForExistence(timeout: 15))
        pause(1)
        snap("weight-setup")
        app.swipeUp()
        type("82.4", into: setupWeight)
        tapWhenReady(app.toolbars.buttons["Done"].exists ? app.toolbars.buttons["Done"] : app.buttons["Done"].firstMatch)
        let startJourney = app.buttons["startWeightJourney"]
        for _ in 0..<3 where !startJourney.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(startJourney)
        XCTAssertTrue(app.textFields["weighInField"].waitForExistence(timeout: 20))
        pause(1.5)
        snap("weight-journey")
        app.swipeUp()
        pause(1)
        snap("weight-journey-fuel")

        // Training bay and a guided session
        let bay = app.buttons["trainingBay"]
        for _ in 0..<4 where !bay.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(bay)
        let startStrength = app.buttons["start_strength_a"]
        XCTAssertTrue(startStrength.waitForExistence(timeout: 15))
        pause(1.5)
        snap("training-bay")
        for _ in 0..<3 where !startStrength.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(startStrength)
        let begin = app.buttons["beginSession"]
        XCTAssertTrue(begin.waitForExistence(timeout: 15))
        pause(1)
        snap("session-ready")
        for _ in 0..<3 where !begin.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(begin)
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 10))
        pause(7)
        snap("session-player")
        tapWhenReady(app.buttons["End"])
        tapWhenReady(app.buttons["End session"])
        XCTAssertTrue(app.buttons["Discard"].waitForExistence(timeout: 10))
        pause(1)
        snap("session-complete")
        tapUntilGone(app.buttons["Discard"])

        // The command deck now carries the weight card
        tapWhenReady(app.tabBars.buttons["Base"])
        pause(2)
        app.swipeUp()
        pause(1)
        snap("dashboard-weight")

        // The Forge: make bodyweight training the main program
        tapWhenReady(app.tabBars.buttons["Settings"])
        pause(1)
        // The Settings tab is still on the training bay from earlier: go back to its first page.
        for _ in 0..<4 where !app.navigationBars["Settings"].exists {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            guard back.exists else { break }
            back.tap()
            pause(1)
        }
        let explore = app.buttons["exploreForge"]
        for _ in 0..<4 { app.swipeDown(); pause(0.3) }   // from the top of Settings, then down to the focus section
        for _ in 0..<8 where !explore.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(explore)
        let switchFocus = app.buttons["switchToBodyweight"]
        XCTAssertTrue(switchFocus.waitForExistence(timeout: 20))
        pause(1.5)
        snap("forge-pitch")
        for _ in 0..<6 where !switchFocus.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(switchFocus)
        tapWhenReady(app.buttons["Switch"].firstMatch)

        // Forgemaster Brakka's welcome
        let forgeAck = app.buttons["Acknowledge"]
        if forgeAck.waitForExistence(timeout: 15) {
            pause(3)
            snap("transmission-forge")
            forgeAck.tap()
        }
        tapWhenReady(app.tabBars.buttons["Forge"])
        let startTrial = app.buttons["startTrial"].firstMatch
        XCTAssertTrue(startTrial.waitForExistence(timeout: 20))
        pause(1.5)
        snap("forge-program")
        app.swipeUp()
        pause(1)
        snap("forge-levels")
        app.swipeUp()
        pause(1)
        snap("forge-trials-steps")

        // Baseline fitness trial: count push-ups, start the squat minute, then enter the rest by hand
        for _ in 0..<4 where !startTrial.isHittable { app.swipeDown(); pause(0.5) }
        tapWhenReady(startTrial)
        let beginTrial = app.buttons["beginTrial"]
        XCTAssertTrue(beginTrial.waitForExistence(timeout: 20))
        pause(1)
        snap("trial-intro")
        for _ in 0..<3 where !beginTrial.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(beginTrial)
        tapWhenReady(app.buttons["trialNext"])                  // skip the warm-up
        let counter = app.buttons["tapCounter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        for _ in 0..<14 { counter.tap() }
        pause(1)
        snap("trial-pushups")
        tapWhenReady(app.buttons["trialNext"])                  // push-ups done
        tapWhenReady(app.buttons["trialNext"])                  // "I'm ready" after the rest
        tapWhenReady(app.buttons["startTimer"])
        if counter.waitForExistence(timeout: 5) { for _ in 0..<27 { counter.tap() } }
        pause(1)
        snap("trial-squats")
        tapWhenReady(app.buttons["End"])
        let saveTrial = app.buttons["saveTrial"]
        XCTAssertTrue(saveTrial.waitForExistence(timeout: 10))
        pause(1)
        snap("trial-review")
        for _ in 0..<3 where !saveTrial.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(saveTrial)
        let trialDone = app.buttons["trialDone"]
        XCTAssertTrue(trialDone.waitForExistence(timeout: 20))
        pause(2)
        snap("trial-levels")
        for _ in 0..<4 where !trialDone.isHittable { app.swipeUp(); pause(0.5) }
        tapWhenReady(trialDone)

        // A Forge session from the program card, with a harder swap mid-move
        let startSession = app.buttons["startForgeSession"].firstMatch
        if startSession.waitForExistence(timeout: 15) {
            for _ in 0..<4 where !startSession.isHittable { app.swipeUp(); pause(0.5) }
            tapWhenReady(startSession)
            let beginForge = app.buttons["beginSession"]
            XCTAssertTrue(beginForge.waitForExistence(timeout: 20))
            pause(1)
            snap("forge-session-ready")
            for _ in 0..<4 where !beginForge.isHittable { app.swipeUp(); pause(0.5) }
            tapWhenReady(beginForge)
            let harder = app.buttons["swapHarder"]
            for _ in 0..<10 where !harder.exists {
                if app.buttons["Skip"].exists { app.buttons["Skip"].tap() }
                pause(0.8)
            }
            if harder.exists {
                pause(1)
                snap("forge-session-player")
                if harder.isEnabled { harder.tap() }
                pause(1.5)
                snap("forge-session-harder")
            }
            tapWhenReady(app.buttons["End"])
            tapWhenReady(app.buttons["End session"])
            XCTAssertTrue(app.buttons["Discard"].waitForExistence(timeout: 10))
            tapUntilGone(app.buttons["Discard"])
        }

        // The command deck in bodyweight focus
        tapWhenReady(app.tabBars.buttons["Base"])
        pause(2)
        snap("dashboard-forge")
        app.swipeUp()
        pause(1)
        snap("dashboard-forge-scrolled")

        // Heat-aware run timing (last, so earlier screenshot numbers stay put). Live weather on CI:
        // if the weather service can't be reached the tour simply ends here.
        tapWhenReady(app.tabBars.buttons["Settings"])
        app.tabBars.buttons["Settings"].tap()   // a second tap returns to the top of Settings
        pause(1)
        for _ in 0..<3 { app.swipeDown(); pause(0.3) }
        let timing = app.buttons["runTimingRow"]
        for _ in 0..<8 where !timing.isHittable { app.swipeUp(); pause(0.5) }   // list rows only exist once on screen
        guard timing.exists && timing.isHittable else { return }
        timing.tap()
        let search = app.textFields["citySearch"]
        guard search.waitForExistence(timeout: 10) else { return }
        type("Tel Aviv", into: search)
        let option = app.buttons["cityOption"].firstMatch
        guard option.waitForExistence(timeout: 20) else { return }
        pause(1)
        snap("run-timing-city")
        option.tap()
        pause(2)
        tapWhenReady(app.tabBars.buttons["Base"])
        for _ in 0..<3 { app.swipeDown(); pause(0.3) }
        let card = app.descendants(matching: .any)["runTimingCard"].firstMatch
        if card.waitForExistence(timeout: 20) {
            for _ in 0..<2 where !card.isHittable { app.swipeUp(); pause(0.5) }
            pause(4)   // the forecast loads after the card appears
            snap("dashboard-run-timing")
        }
    }
}
