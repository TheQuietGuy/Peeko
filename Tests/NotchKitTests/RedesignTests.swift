import Foundation
import Testing
@testable import NotchKit

@MainActor
@Suite("Redesign")
struct RedesignTests {
    @Test func settingsReopensOnTheLastPane() {
        let defaults = UserDefaults(suiteName: "test.settings.\(UUID())")!

        SettingsNavigation(defaults: defaults).navigateTo(selection: .nowPlaying, generalPage: .overview)
        #expect(SettingsNavigation(defaults: defaults).selection == .nowPlaying)

        // The update pane only exists while an update does, so it's never the one reopened.
        SettingsNavigation(defaults: defaults).navigateTo(selection: .softwareUpdate, generalPage: .overview)
        #expect(SettingsNavigation(defaults: defaults).selection == .nowPlaying)
    }

    private func model() -> IslandModel {
        let defaults = UserDefaults(suiteName: "redesign-\(UUID().uuidString)")!
        return IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil), notes: NotesStore(defaults: defaults))
    }

    @Test func swipingMovesAlongTheStripAndSkipsSwitches() {
        let model = model()
        model.settings.featureShortcuts = [.files, .keepAwake, .clipboard]
        model.showTab(.home)
        model.swipeTab(forward: true)
        #expect(model.presentation.homeTab == .tray)
        #expect(model.tabStep == 1)
        model.swipeTab(forward: true)
        #expect(model.presentation.homeTab == .clipboard, "Keep Awake is a switch, not a page")
        #expect(!model.keepAwake.isOn)
        model.swipeTab(forward: true)
        #expect(model.presentation.homeTab == .clipboard, "nothing past the last page")
        model.swipeTab(forward: false)
        #expect(model.presentation.homeTab == .tray)
        #expect(model.tabStep == -1)
    }

    @Test func aMeetingAboutToStartLeadsHome() {
        let model = model()
        model.settings.calendarEnabled = true
        model.settings.timerEnabled = true
        model.settings.homeWidgets = [.timer, .today]
        model.calendar.access = .granted
        let now = Date()
        model.calendar.events = [CalendarEvent(id: "m", title: "Stand-up", start: now.addingTimeInterval(2 * 3600), end: now.addingTimeInterval(3 * 3600))]
        #expect(HomeSection.sections(for: model).map(\.id) == ["timer", "calendar"])
        model.calendar.events = [CalendarEvent(id: "m", title: "Stand-up", start: now.addingTimeInterval(10 * 60), end: now.addingTimeInterval(40 * 60))]
        #expect(HomeSection.sections(for: model).map(\.id) == ["calendar", "timer"])
    }
}
