import Foundation
import Testing
@testable import NotchKit

struct PowerAndPickUpTests {
    @Test func theBatteryReadsThePowerMeter() throws {
        let battery = try #require(BatteryInfo.parse([
            "CurrentCapacity": 80, "MaxCapacity": 100, "ExternalConnected": true, "IsCharging": true,
            "Voltage": 12_000, "InstantAmperage": 4_000, "FullyCharged": false,
            "AdapterDetails": ["Watts": 70],
            "PowerTelemetryData": ["SystemLoad": 11_000, "SystemPowerIn": 60_000],
        ]))
        #expect(battery.systemWatts == 11 && battery.wattsIn == 60 && battery.watts == 48)
        #expect(BatteryText.flow(battery) == "60 W in · Mac 11.0 W · battery +48.0 W")
        #expect(BatteryText.reason(battery) == nil)
    }

    @Test func onBatteryThereIsNothingComingIn() throws {
        let battery = try #require(BatteryInfo.parse([
            "CurrentCapacity": 50, "MaxCapacity": 100, "ExternalConnected": false,
            "PowerTelemetryData": ["SystemLoad": 8_200, "SystemPowerIn": 0],
        ]))
        #expect(battery.wattsIn == nil)
        #expect(BatteryText.flow(battery) == "Mac 8.2 W")
    }

    @Test func pluggedInButNotChargingIsExplained() {
        var battery = BatteryInfo(level: 80, isCharging: false, onPower: true)
        #expect(BatteryText.reason(battery)?.short == "Holding at 80%")
        battery.fullyCharged = true
        #expect(BatteryText.reason(battery)?.short == "Full")
        battery = BatteryInfo(level: 60, isCharging: false, onPower: true, watts: -6, adapterWatts: 30)
        #expect(BatteryText.reason(battery)?.short == "Charger too weak")
        #expect(BatteryText.reason(battery)?.detail.contains("30 W") == true)
        #expect(BatteryText.reason(BatteryInfo(level: 60, isCharging: false, onPower: false)) == nil)
    }

    @Test func appsAreRankedByPowerWritesAndMemory() {
        // 4 J over 2 s is 2 W; 1 MB over 2 s is 500 kB/s; 1 kB a second is under the bar.
        let power = StatsMath.topProcesses(old: [1: 0, 2: 0], new: [1: 4_000_000_000, 2: 10], names: [:], seconds: 2, minimum: 0.05)
        #expect(power.map(\.pid) == [1] && power.first?.value == 2)
        let writes = StatsMath.topProcesses(old: [1: 0, 2: 0], new: [1: 1_000_000, 2: 2_000], names: [:], seconds: 2, unit: 1, minimum: 1024)
        #expect(writes.map(\.pid) == [1] && writes.first?.value == 500_000)
        let memory = StatsMath.largest([1: 100, 2: 300, 3: 200], limit: 2)
        #expect(memory.map(\.pid) == [2, 3])
    }

    @Test func pickUpOffersOnlyAfterARealBreak() {
        let left = Date(timeIntervalSince1970: 1_000_000)
        let spot = PickUpSpot(app: "Pages", bundleID: "com.apple.iWork.Pages", title: "Report", left: left)
        #expect(!PickUpPolicy.shouldOffer(spot, now: left.addingTimeInterval(60), frontmostBundleID: nil))
        #expect(PickUpPolicy.shouldOffer(spot, now: left.addingTimeInterval(14 * 60), frontmostBundleID: "com.apple.Safari"))
        // Already back in it, or gone overnight: nothing to offer.
        #expect(!PickUpPolicy.shouldOffer(spot, now: left.addingTimeInterval(14 * 60), frontmostBundleID: "com.apple.iWork.Pages"))
        #expect(!PickUpPolicy.shouldOffer(spot, now: left.addingTimeInterval(13 * 3600), frontmostBundleID: nil))
        #expect(PickUpPolicy.awayText(14 * 60) == "14 min ago" && PickUpPolicy.awayText(2 * 3600 + 60) == "2 h ago")
    }

    @Test func pickUpNamesTheDocumentFirst() {
        let left = Date()
        #expect(PickUpSpot(app: "Pages", bundleID: "p", title: "Report — Edited", document: URL(fileURLWithPath: "/tmp/Essay.pages"), left: left).detail == "Essay")
        #expect(PickUpSpot(app: "Xcode", bundleID: "x", title: "Peeko.swift", left: left).detail == "Peeko.swift")
        #expect(PickUpSpot(app: "Notes", bundleID: "n", title: "Notes", left: left).detail == nil)
        #expect(!PickUpPolicy.isWorthRemembering(bundleID: "com.apple.loginwindow", ownBundleID: "me"))
        #expect(!PickUpPolicy.isWorthRemembering(bundleID: "me", ownBundleID: "me"))
        #expect(PickUpPolicy.isWorthRemembering(bundleID: "com.apple.dt.Xcode", ownBundleID: "me"))
    }
}

@MainActor
struct PickUpServiceTests {
    final class Clock { var now = Date(timeIntervalSince1970: 1_000_000) }

    func make(_ clock: Clock, front: @escaping () -> PickUpService.FrontApp?, locked: @escaping () -> Bool = { false }) -> (PickUpService, () -> [PickUpSpot]) {
        let service = PickUpService()
        var offered: [PickUpSpot] = []
        service.frontApp = front
        service.now = { clock.now }
        service.windowOf = { _ in ("Report", nil) }
        service.isLocked = locked
        service.onReturn = { offered.append($0) }
        service.start()
        return (service, { offered })
    }

    @Test func oneCardAfterUnlockingNotOnTheLockScreen() {
        let clock = Clock()
        var front: PickUpService.FrontApp? = .init(bundleID: "com.apple.iWork.Pages", name: "Pages", pid: 1)
        var locked = false
        let (service, offered) = make(clock, front: { front }, locked: { locked })
        defer { service.stop() }
        service.leave()            // display sleeps
        locked = true
        front = .init(bundleID: "com.apple.loginwindow", name: "loginwindow", pid: 2)
        service.leave()            // then locks: the first spot stays
        clock.now += 20 * 60
        service.woke()             // wakes onto the lock screen
        #expect(offered().isEmpty)
        locked = false
        service.come()             // unlocks
        service.come()
        #expect(offered().map(\.app) == ["Pages"] && offered().first?.title == "Report")
    }

    @Test func aCallOffersWhatCameBeforeTheCallApp() {
        let clock = Clock()
        var front: PickUpService.FrontApp? = .init(bundleID: "com.apple.dt.Xcode", name: "Xcode", pid: 1)
        let (service, offered) = make(clock, front: { front })
        defer { service.stop() }
        front = .init(bundleID: "us.zoom.xos", name: "zoom.us", pid: 3)
        service.appActivated()
        service.callChanged(active: true, app: "us.zoom.xos")
        clock.now += 30 * 60
        service.callChanged(active: false)
        #expect(offered().map(\.app) == ["Xcode"])
    }
}

@MainActor
struct AnchorTests {
    @Test func aLabelledStopwatchIsAnAnchor() {
        let service = StopwatchService()
        service.begin(label: "  write the intro \n")
        #expect(service.label == "write the intro" && service.stopwatch?.isRunning == true)
        service.pause()
        #expect(service.label == "write the intro")
        service.reset()
        #expect(service.label == nil && !service.isActive)
        service.begin(label: "   ")
        #expect(service.label == nil && service.isActive)
    }

    @Test func theAnchorHangsUnderTheStopwatchOnly() {
        let layout = LayoutEngine(screen: ScreenMetrics(size: CGSize(width: 1470, height: 956), notch: CGRect(x: 645, y: 0, width: 180, height: 32), menuBarHeight: 32), appearance: .standard)
        let anchored = HomeContent(hasAnchor: true)
        #expect(layout.compactLyricsHeight(for: .stopwatch, home: anchored) > 0)
        #expect(layout.compactLyricsHeight(for: .stopwatch, home: HomeContent()) == 0)
        #expect(layout.compactLyricsHeight(for: .timer, home: anchored) == 0)
    }

    @Test func pickUpRemembersWhatYouSaidYouWereDoing() {
        let clock = PickUpServiceTests.Clock()
        let service = PickUpService()
        var offered: [PickUpSpot] = []
        service.frontApp = { .init(bundleID: "com.apple.iWork.Pages", name: "Pages", pid: 1) }
        service.now = { clock.now }
        service.windowOf = { _ in (nil, nil) }
        service.intent = { "write the intro" }
        service.onReturn = { offered.append($0) }
        service.start()
        defer { service.stop() }
        service.leave()
        clock.now += 10 * 60
        service.frontApp = { .init(bundleID: "com.apple.Safari", name: "Safari", pid: 2) }
        service.come()
        #expect(offered.first?.intent == "write the intro")
    }
}
