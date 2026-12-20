import XCTest

@testable import DockPlus

final class DockProfileTests: XCTestCase {
    @MainActor
    private func makeSettings() throws -> DockSettings {
        let name = "DockPlusTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        store.set(["/Applications/Safari.app"], forKey: "pinnedApps")
        store.set(["/Users/me/Downloads"], forKey: "stacks")
        let settings = DockSettings(store: store)
        for isOn in DockSettings.widgetSwitches.values { settings[keyPath: isOn] = false }
        return settings
    }

    @MainActor
    func testEditsStayWithTheProfileTheyWereMadeIn() throws {
        let settings = try makeSettings()
        settings.showsClock = true
        settings.addProfile(named: "Work")
        settings.addProfile(named: "Personal")
        settings.pinnedApps = ["/Applications/Music.app"]
        settings.stacks = []
        settings.showsClock = false
        settings.showsWeather = true

        settings.switchProfile(to: "Work")
        XCTAssertEqual(settings.pinnedApps, ["/Applications/Safari.app"])
        XCTAssertEqual(settings.stacks, ["/Users/me/Downloads"])
        XCTAssertTrue(settings.showsClock)
        XCTAssertFalse(settings.showsWeather)

        settings.switchProfile(to: "Personal")
        XCTAssertEqual(settings.pinnedApps, ["/Applications/Music.app"])
        XCTAssertEqual(settings.stacks, [])
        XCTAssertFalse(settings.showsClock)
        XCTAssertTrue(settings.showsWeather)
    }

    @MainActor
    func testEachProfileKeepsItsWidgetOrderAndNoWidgetIsLost() throws {
        let settings = try makeSettings()
        settings.showsClock = true
        settings.showsWeather = true
        settings.widgetOrder = ["clock", "weather"] + canonicalWidgetOrder.filter { !["clock", "weather"].contains($0) }
        settings.addProfile(named: "Work")
        settings.addProfile(named: "Personal")
        settings.widgetOrder = canonicalWidgetOrder.reversed()

        settings.switchProfile(to: "Work")
        XCTAssertEqual(Array(settings.widgetOrder.prefix(2)), ["clock", "weather"])
        XCTAssertEqual(settings.widgetOrder.sorted(), canonicalWidgetOrder.sorted())
    }

    @MainActor
    func testSwitchingToAnUnknownOrTheActiveProfileChangesNothing() throws {
        let settings = try makeSettings()
        settings.addProfile(named: "Work")
        settings.pinnedApps = ["/Applications/Music.app"]
        let before = settings.portable
        settings.switchProfile(to: "Work")
        settings.switchProfile(to: "Holiday")
        XCTAssertEqual(settings.portable, before)
    }

    @MainActor
    func testTheActiveProfileIsDeletedOnlyWhenItIsTheLast() throws {
        let settings = try makeSettings()
        settings.addProfile(named: "Work")
        settings.addProfile(named: "Personal")
        settings.deleteProfile("Personal")
        XCTAssertEqual(settings.profiles.map(\.name), ["Work", "Personal"])
        settings.deleteProfile("Work")
        settings.deleteProfile("Personal")
        XCTAssertEqual(settings.profiles, [])
        XCTAssertEqual(settings.activeProfile, "")
        XCTAssertEqual(settings.pinnedApps, ["/Applications/Safari.app"])
    }

    @MainActor
    func testRenamingTheActiveProfileKeepsItActive() throws {
        let settings = try makeSettings()
        settings.addProfile(named: "Work")
        settings.renameProfile("Work", to: "Office")
        XCTAssertEqual(settings.profiles.map(\.name), ["Office"])
        XCTAssertEqual(settings.activeProfile, "Office")
    }

    @MainActor
    func testNamesAreTrimmedAndUnique() throws {
        let settings = try makeSettings()
        settings.addProfile(named: "Work")
        XCTAssertEqual(settings.availableProfileName("  Home "), "Home")
        XCTAssertNil(settings.availableProfileName("Work "))
        XCTAssertNil(settings.availableProfileName("  "))
    }

    @MainActor
    func testProfilesSurviveARelaunch() throws {
        let name = "DockPlusTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        store.set(["/Applications/Safari.app"], forKey: "pinnedApps")
        store.set([String](), forKey: "stacks")
        let settings = DockSettings(store: store)
        settings.addProfile(named: "Work")

        let relaunched = DockSettings(store: store)
        XCTAssertEqual(relaunched.profiles, settings.profiles)
        XCTAssertEqual(relaunched.activeProfile, "Work")
    }
}
