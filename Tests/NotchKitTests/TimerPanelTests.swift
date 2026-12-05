import AppKit
import Foundation
import Testing
@testable import NotchKit

@Suite("Stopwatch")
struct StopwatchTests {
    @Test func countsOnlyWhileRunning() {
        let start = Date(timeIntervalSince1970: 1000)
        var watch = Stopwatch()
        watch.start(now: start)
        #expect(watch.elapsed(at: start.addingTimeInterval(10)) == 10)
        watch.pause(now: start.addingTimeInterval(10))
        #expect(watch.elapsed(at: start.addingTimeInterval(60)) == 10)
        watch.start(now: start.addingTimeInterval(60))
        #expect(watch.elapsed(at: start.addingTimeInterval(65)) == 15)
        #expect(watch.isRunning)
    }

    @Test func formatsTenths() {
        #expect(StopwatchFormat.text(7.46) == "0:07.4")
        #expect(StopwatchFormat.text(3723) == "1:02:03")
    }
}

@Suite("Calendar panel")
struct CalendarPanelTests {
    @Test func scrollingDatesStayWithinLoadedRangeAcrossMonthAndDST() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let days = CalendarRules.browsableDays(at: date, calendar: calendar)
        let range = CalendarRules.loadRange(at: date, calendar: calendar)
        #expect(days.count >= 30)
        #expect(days.first == range.start)
        #expect(days.contains(date))
        #expect(days.allSatisfy { $0 >= range.start && $0 < range.end })
        #expect(Set(days).count == days.count)
        #expect(calendar.date(byAdding: .day, value: 1, to: days.last!) == range.end)
    }

    @Test func calendarHasRoomForSixWeeks() {
        let layout = LayoutEngine(screen: .sample, appearance: .standard)
        let height = layout.expandedContentHeight(for: .nook(.calendar), home: HomeContent())!
        #expect(height >= 180)
    }

    @Test func monthStartsOnTheRightWeekday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        // 1 October 2026 is a Thursday.
        let date = calendar.date(from: DateComponents(year: 2026, month: 10, day: 22))!
        let month = MonthLayout(containing: date, calendar: calendar)
        #expect(month.cells.prefix(4).allSatisfy { $0 == nil })
        #expect(month.cells[4] == 1)
        #expect(month.cells.compactMap { $0 }.count == 31)
        #expect(month.today == 22)
        #expect(month.weekdaySymbols.count == 7)
    }

    @Test func upcomingSkipsWhatsOver() {
        let now = Date(timeIntervalSince1970: 100_000)
        let events = (0..<5).map { index in
            CalendarEvent(id: "\(index)", title: "E\(index)", start: now.addingTimeInterval(Double(index - 1) * 3600), end: now.addingTimeInterval(Double(index - 1) * 3600 + 1800))
        }
        let upcoming = CalendarRules.upcoming(in: events, at: now, limit: 3)
        #expect(upcoming.map(\.id) == ["1", "2", "3"])
    }
}

@Suite("Downloads")
struct DownloadRulesTests {
    @Test func skipsPartialAndHiddenFiles() {
        #expect(DownloadRules.isFinishedName("Report.pdf"))
        #expect(!DownloadRules.isFinishedName("Report.pdf.crdownload"))
        #expect(!DownloadRules.isFinishedName("Movie.mp4.download"))
        #expect(!DownloadRules.isFinishedName(".DS_Store"))
    }
}

@MainActor
@Suite("Timer panel and gestures")
struct TimerPanelModelTests {
    private func makeModel() -> IslandModel {
        let defaults = UserDefaults(suiteName: "NotchTests-\(UUID().uuidString)")!
        return IslandModel(
            settings: SettingsStore(defaults: defaults),
            tray: TrayStore(folder: nil),
            clipboard: ClipboardMonitor(pasteboard: NSPasteboard(name: NSPasteboard.Name("NotchTests-\(UUID().uuidString)"))),
            notes: NotesStore(defaults: defaults)
        )
    }

    @Test func panelsOpenInTheNook() {
        let model = makeModel()
        model.showTab(.timers)
        #expect(model.presentation == .nook(.timers))
        #expect(model.presentation.homeTab?.isPanel == true)
        model.showTab(.home)
        #expect(model.presentation == .home)
    }

    @Test func startsWhatThePanelShows() {
        let model = makeModel()
        model.timerPanelMode = .timer
        model.timerPanelMinutes = 7
        model.startFromPanel()
        #expect(model.timer.timer?.duration == TimeInterval(7 * 60))
        model.cancelTimer()

        model.timerPanelMode = .focus
        model.focusPanelMinutes = 40
        model.startFromPanel()
        #expect(model.timer.timer?.mode == .focus)
        #expect(model.timer.timer?.duration == TimeInterval(40 * 60))
        model.cancelTimer()

        model.timerPanelMode = .stopwatch
        model.startFromPanel()
        #expect(model.activeActivities.contains(.stopwatch))
        #expect(model.presentation == .compact(primary: .stopwatch, secondary: nil))
        model.resetStopwatch()
        #expect(!model.activeActivities.contains(.stopwatch))
    }

    @Test func pullingOpensAndCloses() {
        let model = makeModel()
        model.pull(open: true)
        #expect(model.presentation == .home)
        model.pull(open: false)
        #expect(model.presentation == .hidden(peek: false))
        model.stopwatch.start()
        model.pull(open: true)
        #expect(model.presentation == .expanded(.stopwatch))
        model.resetStopwatch()
    }

    @Test func swipingSwapsActivitiesWhenMusicIsntInFront() {
        let model = makeModel()
        model.timer.start(duration: 300)
        model.stopwatch.start()
        #expect(model.presentation == .compact(primary: .timer, secondary: .stopwatch))
        model.swipe(forward: true)
        #expect(model.presentation == .compact(primary: .stopwatch, secondary: .timer))
        model.cancelTimer()
        model.resetStopwatch()
    }
}

@Suite("Focus log and peeko links")
struct FocusAndLinkTests {
    @Test func countsTodayAndTheStreak() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 22)))
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        var log = FocusLog()
        #expect(log.streak(on: today, calendar: calendar) == 0)
        log.add(minutes: 25, on: day(-3), calendar: calendar)
        log.add(minutes: 25, on: day(-2), calendar: calendar)
        log.add(minutes: 50, on: day(-1), calendar: calendar)
        // Not started today yet: yesterday's run still counts.
        #expect(log.streak(on: today, calendar: calendar) == 3)
        log.add(minutes: 25, on: today, calendar: calendar)
        log.add(minutes: 25, on: today, calendar: calendar)
        #expect(log.minutes(on: today, calendar: calendar) == 50)
        #expect(log.streak(on: today, calendar: calendar) == 4)
        // A missed day breaks it.
        #expect(log.streak(on: day(2), calendar: calendar) == 0)
        // Old days are dropped.
        log.add(minutes: 5, on: day(70), calendar: calendar)
        #expect(log.days.count == 1)
    }

    @Test func readsPeekoLinks() throws {
        func link(_ text: String) -> PeekoLink? { URL(string: text).flatMap(PeekoLink.init) }
        #expect(link("peeko://timer?minutes=10") == .timer(minutes: 10))
        #expect(link("peeko://timer?minutes=99999") == .timer(minutes: 1440))
        #expect(link("peeko://timer") == nil)
        #expect(link("peeko://focus") == .focus(minutes: nil))
        #expect(link("peeko://done?title=Build") == .done(title: "Build", succeeded: true))
        #expect(link("peeko://done?title=Tests&ok=0") == .done(title: "Tests", succeeded: false))
        #expect(link("peeko://done?title=%0A") == nil)
        #expect(link("peeko://open/countdowns") == .open(.countdowns))
        #expect(link("peeko://open/nothing") == nil)
        // Nothing a web page could use to show the camera or your copies, or to change settings.
        for name in ["mirror", "clipboard", "scratchpad", "calendar", "reminders", "files", "keepAwake", "aiUsage", "weather"] {
            #expect(link("peeko://open/\(name)") == nil, "\(name)")
        }
        #expect(link("https://open/weather") == nil)
    }
}
