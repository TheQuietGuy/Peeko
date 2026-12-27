import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Which display a window is on, for the views inside it.
@MainActor
@Observable
final class DisplayContext {
    var id: UInt32 = 0
    var metrics: ScreenMetrics = .sample
}

/// Places the island panel on a display and routes the pointer to the model. Normally there is
/// one; with "All displays" there is one per screen, and only the screen you're using (the
/// model's active display) handles the pointer, drags and keyboard. The others mirror it.
@MainActor
public final class IslandWindowController {
    private let model: IslandModel
    /// Set for one window per screen ("All displays"); nil for the single window that picks its
    /// screen from the Display setting.
    private let fixedDisplayID: UInt32?
    private let context = DisplayContext()
    private let panel = IslandPanel()
    private let hostingView: IslandHostingView<IslandRootView>
    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []

    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    private var isFileDragging = false
    private var documentWindowDrag = DocumentWindowDrag()
    private var documentDragTask: Task<Void, Never>?
    private var documentGestureStart: CGPoint?
    private var dragActivationTask: Task<Void, Never>?
    private var nativeDragTask: Task<Void, Never>?
    private var lastIdleDragChangeCount = NSPasteboard(name: .drag).changeCount
    private var scrollTotal: CGSize = .zero
    private var scrollHandled = false
    private var lastWheelStep = Date.distantPast
    private var workspaceObservers: [NSObjectProtocol] = []
    /// True while "Hide when an app is full screen" has the panel tucked away.
    private var hiddenForFullScreen = false
    private var fullScreenRecheck: Task<Void, Never>?
    private var screenRecheck: Task<Void, Never>?
    /// True while Peeko itself hands the keyboard back, so that isn't taken for a tap elsewhere.
    private var resigningOnPurpose = false

    public init(model: IslandModel, displayID: UInt32? = nil) {
        self.model = model
        fixedDisplayID = displayID
        hostingView = IslandHostingView(rootView: IslandRootView(model: model, display: context))
        // The window size is ours to set; SwiftUI must never resize it to fit its content.
        hostingView.sizingOptions = []
        hostingView.onMouseMoved = { [weak self] in self?.pointerChanged() }
        hostingView.onDraggingEntered = { [weak self] sender in
            self?.updateNativeDrag(sender) ?? []
        }
        hostingView.onDraggingUpdated = { [weak self] sender in
            self?.updateNativeDrag(sender) ?? []
        }
        hostingView.onDraggingExited = { [weak self] in self?.endNativeDrag() }
        hostingView.onPerformDrag = { [weak self] sender in
            guard let self else { return false }
            let urls = FileDropReader.urls(from: sender.draggingPasteboard)
            let destination = self.dropDestination(at: self.windowPoint())
            self.endNativeDrag()
            guard let destination else { return false }
            return self.model.acceptDrop(urls, into: destination)
        }
        panel.contentView = hostingView
        updateScreen()
        installMonitors()
        observeEnvironment()
        observeLayout()
        observeKeyboard()
        observePrivacy()
        showPanel()
        #if DEBUG
        // QA: re-read the real pointer position, as a mouse move would.
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("DynamicNotch.debug.pointer"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerChanged() }
        })
        #endif
    }

    public func tearDown() {
        model.hiddenDisplays.remove(context.id)
        dragActivationTask?.cancel()
        dragActivationTask = nil
        nativeDragTask?.cancel()
        nativeDragTask = nil
        cancelDocumentDrag()
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        workspaceObservers.removeAll()
        fullScreenRecheck?.cancel()
        screenRecheck?.cancel()
        panel.orderOut(nil)
    }

    // MARK: Placement

    private var isActive: Bool { model.activeDisplayID == context.id }

    /// Makes this window's screen the one in use when the pointer comes near it.
    private func activateIfPointerHere() -> Bool {
        guard panel.frame.insetBy(dx: -8, dy: -8).contains(NSEvent.mouseLocation) else { return false }
        return model.activate(display: context.id, metrics: context.metrics)
    }

    private func chooseScreen() -> NSScreen? {
        if let fixedDisplayID {
            return NSScreen.screens.first { Self.displayID($0) == fixedDisplayID }
        }
        switch model.settings.display {
        case .specific(let uuid):
            return NSScreen.screens.first { Self.uuid($0) == uuid } ?? Self.builtIn
        case .automatic, .all:
            return Self.builtIn
        case .followPointer:
            let pointer = NSEvent.mouseLocation
            return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
                ?? NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
                ?? NSScreen.screens.first
        case .main:
            return NSScreen.screens.first
        }
    }

    private func updateScreen() {
        guard let chosen = chooseScreen() else {
            panel.orderOut(nil)
            return
        }
        screen = chosen
        let metrics = ScreenMetrics(screen: chosen)
        let id = Self.displayID(chosen)
        if context.id != id { context.id = id }
        if context.metrics != metrics { context.metrics = metrics }
        if fixedDisplayID == nil {
            model.useOnly(display: id, metrics: metrics)
        } else if isActive {
            model.activate(display: id, metrics: metrics)
        }
        reposition()
        showPanel()
    }

    /// NSScreen objects are recreated freely; the display ID identifies the physical display.
    static func displayID(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Survives reconnecting and restarting, unlike the display ID.
    static func uuid(_ screen: NSScreen) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID(screen))?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }

    static var builtIn: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.screens.first { ScreenMetrics(screen: $0).systemIsland }
            ?? NSScreen.screens.first
    }

    private func reposition() {
        guard let screen else { return }
        let engine = model.engine(for: context.metrics)
        let size = engine.windowSize
        let frame = NSRect(
            x: screen.frame.minX + engine.windowOriginX,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        ).integral
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
    }

    private func observeLayout() {
        withObservationTracking {
            _ = model.engine(for: context.metrics)
            _ = model.settings.display
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wanted = self.chooseScreen()
                if wanted.map(Self.displayID) != self.screen.map(Self.displayID) {
                    self.updateScreen()
                } else {
                    self.reposition()
                }
                self.observeLayout()
            }
        }
    }

    /// Notes, and Clipboard while its search is open, take the keyboard and hand it straight back
    /// when they close.
    /// The panel never activates the app, so the app you were in stays in front.
    private func observeKeyboard() {
        let wantsKeyboard = isActive && (model.presentation == .notes
            || (model.presentation == .clipboard && model.isSearchingClipboard)
            || (model.presentation == .nook(.weather) && model.weatherNeedsCity)
            || (model.presentation == .nook(.countdowns) && model.isAddingCountdown)
            || (model.presentation == .tray && model.toolbox?.needsKeyboard == true)
            || model.presentation == .nook(.ask)
            // The studio plays from the keyboard, Musical Typing style.
            || (model.presentation == .nook(.studio) && model.studioMode.usesKeyboard))
        // The elongated Home has Notes and To-dos inline: the panel may take the keyboard, but
        // only once you click into one of them, so the app you were in keeps it until then.
        let mayType = isActive && model.presentation == .home && model.settings.appearance.nookLayout == .elongated
        if wantsKeyboard {
            panel.acceptsKeyboard = true
            panel.makeKey()
        } else if mayType {
            panel.acceptsKeyboard = true
        } else {
            if panel.isKeyWindow {
                resigningOnPurpose = true
                panel.resignKey()
                resigningOnPurpose = false
            }
            panel.acceptsKeyboard = false
        }
        withObservationTracking {
            _ = isActive && model.presentation == .notes
            _ = model.presentation == .nook(.ask)
            _ = model.isSearchingClipboard
            _ = model.presentation == .nook(.weather) && model.weatherNeedsCity
            _ = model.presentation == .nook(.countdowns) && model.isAddingCountdown
            _ = model.presentation == .tray && model.toolbox?.needsKeyboard == true
            _ = model.presentation == .nook(.studio) && model.studioMode.usesKeyboard
            _ = model.presentation == .home && model.settings.appearance.nookLayout == .elongated
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeKeyboard() }
        }
    }

    private func observeEnvironment() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        })
        // Touch Macs: a tap outside the panel never reaches the global monitor, but it does take
        // the keyboard away from it, or bring another app forward. Either counts as a tap outside.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.resigningOnPurpose, self.isActive else { return }
                self.model.outsideClick()
            }
        })
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                guard let self, self.isActive, !self.isFileDragging,
                      pid != ProcessInfo.processInfo.processIdentifier else { return }
                self.model.outsideClick()
            }
        })
        // Spaces and full-screen changes can reorder windows; keep the panel on top.
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullScreen() }
        })
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullScreen() }
        })
    }

    /// macOS 27.2 can rearrange displays in steps after an external monitor connects, so place
    /// the window now and again once things have settled.
    private func screensChanged() {
        updateScreen()
        screenRecheck?.cancel()
        screenRecheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.updateScreen()
        }
    }

    /// Brings the panel to the front unless full screen has it tucked away.
    private func showPanel() {
        guard !hiddenForFullScreen, screen != nil else { return }
        panel.orderFrontRegardless()
    }

    /// Checks now, again once a Space switch has finished animating (the full-screen window only
    /// lands after it), and a few seconds on, for games that open their window after loading.
    private func updateFullScreen() {
        applyFullScreen()
        fullScreenRecheck?.cancel()
        fullScreenRecheck = Task { @MainActor [weak self] in
            for delay in [600, 2_000, 5_000] as [Int] {
                try? await Task.sleep(for: .milliseconds(delay))
                guard !Task.isCancelled else { return }
                self?.applyFullScreen()
            }
        }
    }

    private func applyFullScreen() {
        let hide = model.settings.hideInFullScreen && frontAppIsFullScreen()
        guard hide != hiddenForFullScreen else {
            if !hide { showPanel() }
            return
        }
        hiddenForFullScreen = hide
        if hide { model.hiddenDisplays.insert(context.id) } else { model.hiddenDisplays.remove(context.id) }
        if hide {
            panel.orderOut(nil)
        } else {
            showPanel()
        }
    }

    private func frontAppIsFullScreen() -> Bool {
        guard let screen,
              let primary = NSScreen.screens.first,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let windows = info.compactMap { entry -> FullScreenDetector.Window? in
            guard let layer = entry[kCGWindowLayer as String] as? Int,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { return nil }
            return FullScreenDetector.Window(layer: layer, bounds: bounds)
        }
        let display = FullScreenDetector.windowListRect(forScreenFrame: screen.frame, primaryHeight: primary.frame.height)
        return FullScreenDetector.isFullScreen(windows: windows, display: display, cameraInset: screen.safeAreaInsets.top)
    }

    /// Screen-capture exclusion and the full-screen switch follow Settings live.
    private func observePrivacy() {
        panel.sharingType = model.settings.hideFromScreenCapture ? .none : .readOnly
        applyFullScreen()
        withObservationTracking {
            _ = model.settings.hideFromScreenCapture
            _ = model.settings.hideInFullScreen
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observePrivacy() }
        }
    }

    // MARK: Pointer

    private func installMonitors() {
        let pointerEvents: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp,
        ]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents, handler: { [weak self] event in
            // AppKit calls monitors on the main thread.
            nonisolated(unsafe) let event = event
            MainActor.assumeIsolated { self?.handle(event, isLocal: false) }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: pointerEvents.union(.scrollWheel), handler: { [weak self] event in
            nonisolated(unsafe) let event = event
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                if event.type == .scrollWheel {
                    return self.handleScroll(event) || self.scrollSideways(event)
                }
                self.handle(event, isLocal: true)
                return false
            }
            return consumed ? nil : event
        }) {
            monitors.append(local)
        }
    }

    private func windowPoint() -> CGPoint {
        let location = NSEvent.mouseLocation
        return CGPoint(x: location.x - panel.frame.minX, y: panel.frame.maxY - location.y)
    }

    /// With "follow the pointer", hop to the display the pointer moved to, but never while
    /// something is open or being dragged, so nothing jumps away from under the user.
    private func followPointerIfNeeded() {
        guard model.settings.display == .followPointer, !isFileDragging, documentDragTask == nil,
              !model.presentation.isExpandedFamily, let current = screen else { return }
        let pointer = NSEvent.mouseLocation
        guard !NSMouseInRect(pointer, current.frame, false),
              NSScreen.screens.contains(where: { NSMouseInRect(pointer, $0.frame, false) }) else { return }
        updateScreen()
    }

    private func pointerChanged() {
        model.notePointerMoved()
        followPointerIfNeeded()
        // Another screen is in use: this window just mirrors it, unless the pointer arrives here.
        guard isActive || activateIfPointerHere() else {
            if !panel.ignoresMouseEvents { panel.ignoresMouseEvents = true }
            return
        }
        // Most pointer movement happens far from the notch. Skip the layout work there unless
        // something still needs to be switched off.
        let location = NSEvent.mouseLocation
        let nearWindow = panel.frame.insetBy(dx: -8, dy: -8).contains(location)
        // A pending reveal still needs to hear that the pointer left, however fast it went.
        if !nearWindow, !isFileDragging, !model.isDocumentWindowDrag, panel.ignoresMouseEvents, !model.isHoveringPill,
           !model.isHoveringNotch, !model.isRevealPending {
            return
        }
        let wantsMouse = model.pointerMoved(to: windowPoint())
        // A window move is owned by the source app, not an NSDraggingSession. Keep its mouse
        // events passing through the overlay until release; the global monitor/poller handles it.
        if model.isDocumentWindowDrag {
            panel.ignoresMouseEvents = true
            return
        }
        let shouldAcceptMouse = wantsMouse || isFileDragging || model.isFileDragNear || model.isDocumentWindowDrag
        if panel.ignoresMouseEvents == shouldAcceptMouse {
            panel.ignoresMouseEvents = !shouldAcceptMouse
        }
    }

    private func handle(_ event: NSEvent, isLocal: Bool) {
        guard isActive || activateIfPointerHere() else { return }
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if event.type == .leftMouseDown {
                dragChangeCount = NSPasteboard(name: .drag).changeCount
                lastIdleDragChangeCount = dragChangeCount
                cancelDocumentDrag()
                if model.settings.trayEnabled, (!isLocal || event.window !== panel) {
                    documentGestureStart = NSEvent.mouseLocation
                    watchDocumentDrag()
                }
                watchDragActivation()
            }
            // Clicks in other apps, and in our own Settings window, are outside the notch.
            if !isLocal || event.window !== panel {
                model.outsideClick()
            }
        case .leftMouseDragged:
            updateFileDrag()
        case .leftMouseUp:
            finishDocumentDrag()
            // AppKit completes a native drop after delivering mouse-up. Its destination
            // callbacks (or the delayed release fallback) clear that session.

        default:
            break
        }
        pointerChanged()
    }

    private func dropDestination(at point: CGPoint) -> IslandModel.DropZone? {
        DropPolicy.destination(at: point, content: model.layout.content,
            tray: model.settings.trayEnabled,
            airDrop: model.settings.airDropEnabled && !model.isDocumentWindowDrag)
    }

    private func updateNativeDrag(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isActive || activateIfPointerHere() else { return [] }
        let urls = FileDropReader.urls(from: sender.draggingPasteboard)
        guard model.acceptsFileDrops, !model.isDraggingFromTray, !urls.isEmpty else { return [] }
        cancelDocumentDrag()
        if !isFileDragging { isFileDragging = true; watchForDragEnd() }
        model.fileDragChanged(isDragging: true, at: windowPoint())
        let destination = dropDestination(at: windowPoint())
        model.setTargeted(destination, destination != nil)
        pointerChanged()
        if destination == .airDrop, !urls.contains(where: \.isFileURL) { return [] }
        return destination == nil ? [] : .copy
    }

    private func endNativeDrag() {
        nativeDragTask?.cancel()
        nativeDragTask = nil
        isFileDragging = false
        guard isActive else { return }
        model.fileDragChanged(isDragging: false, at: nil)
        model.setTargeted(nil, false)
        pointerChanged()
    }

    private func updateFileDrag() {
        guard isActive else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragChangeCount,
              !FileDropReader.urls(from: pasteboard).isEmpty, !model.isDraggingFromTray else { return }
        cancelDocumentDrag()
        if !isFileDragging { isFileDragging = true; watchForDragEnd() }
        model.fileDragChanged(isDragging: true, at: windowPoint())
    }

    /// Some source applications consume mouse-drag events in a tracking loop. Detect their
    /// pasteboard/held-button state independently, without relying on a global drag callback.
    /// Runs only while the button is held: every drag starts with a mouse-down.
    private func watchDragActivation() {
        guard dragActivationTask == nil else { return }
        dragActivationTask = Task { @MainActor [weak self] in
            defer { self?.dragActivationTask = nil }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, let self, NSEvent.pressedMouseButtons & 1 != 0 else { return }
                guard self.isActive, self.model.acceptsFileDrops, !self.model.isDraggingFromTray else { continue }
                // A press on the notch itself is a click or hold on its buttons, never a document
                // window being dragged in. The notch doesn't take focus, so the frontmost app
                // check alone let a long press there show the Tray drop view.
                if !self.isFileDragging, self.documentGestureStart == nil, !self.isPointerOnNotch,
                   NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    self.dragChangeCount = self.lastIdleDragChangeCount
                    if self.model.settings.trayEnabled {
                        self.documentGestureStart = NSEvent.mouseLocation
                        self.watchDocumentDrag()
                    }
                }
                self.updateFileDrag()
                if self.isFileDragging {
                    self.model.fileDragChanged(isDragging: true, at: self.windowPoint())
                    self.pointerChanged()
                }
            }
        }
    }

    private func watchDocumentDrag() {
        documentDragTask?.cancel()
        documentDragTask = Task { @MainActor [weak self] in
            var began: Date?
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                guard self.isActive else { self.cancelDocumentDrag(); return }
                if NSEvent.pressedMouseButtons & 1 == 0 { self.finishDocumentDrag(); return }
                guard self.model.settings.trayEnabled, !self.isFileDragging else { self.cancelDocumentDrag(); return }
                let missingAccess = !DocumentWindowDrag.hasAccess
                let pointerMoved = self.documentGestureStart.map {
                    DocumentDragPolicy.hasMoved(from: $0, to: NSEvent.mouseLocation)
                } == true
                // Most presses are clicks or text selections: ask the app under the pointer about
                // its window only once the pointer moves, and give up if the window doesn't follow.
                // The gesture stays parked until mouse-up, so nothing asks again meanwhile.
                if !missingAccess, began == nil {
                    guard pointerMoved else { continue }
                    began = .now
                    guard self.documentWindowDrag.begin(at: NSEvent.mouseLocation) else { return }
                }
                let moved = missingAccess ? pointerMoved : self.documentWindowDrag.hasMoved
                if !moved, let began, Date.now.timeIntervalSince(began) > 0.4 { return }
                self.model.isDocumentWindowDrag = moved
                self.model.fileDragChanged(isDragging: moved, at: self.windowPoint())
                let destination: IslandModel.DropZone? = moved && self.documentDropRegion.contains(self.windowPoint()) ? .tray : nil
                self.model.setTargeted(destination, destination != nil)
                self.pointerChanged()
            }
        }
    }

    /// The pointer is over the visible notch, where the panel takes clicks.
    private var isPointerOnNotch: Bool {
        !panel.ignoresMouseEvents && panel.frame.contains(NSEvent.mouseLocation)
    }

    private var documentDropRegion: CGRect {
        DocumentDragPolicy.dropRegion(activation: model.engine.dropZone, pill: model.layout.pill)
    }

    private func finishDocumentDrag() {
        guard documentDragTask != nil else { return }
        let overTarget = documentDropRegion.contains(windowPoint())
        let missingAccess = !DocumentWindowDrag.hasAccess && overTarget
            && documentGestureStart.map { DocumentDragPolicy.hasMoved(from: $0, to: NSEvent.mouseLocation) } == true
        let shouldStore = documentWindowDrag.hasMoved && overTarget
        documentGestureStart = nil
        documentDragTask?.cancel()
        documentDragTask = nil
        model.isDocumentWindowDrag = false
        model.fileDragChanged(isDragging: false, at: nil)
        model.setTargeted(nil, false)
        guard shouldStore else {
            documentWindowDrag.reset()
            if missingAccess {
                model.showDropFailure("Accessibility access is required to read the document in a moved window.")
                DocumentWindowDrag.requestAccess()
            }
            pointerChanged()
            return
        }
        // Retain the captured session while asynchronous resolution completes.
        let session = documentWindowDrag
        documentWindowDrag = DocumentWindowDrag()
        Task { @MainActor [weak self] in
            let result = await session.resolve()
            guard let self, self.model.settings.trayEnabled else { return }
            if let url = result.url { _ = self.model.acceptDrop([url], into: .tray) }
            else if let message = result.message { self.model.showDropFailure(message) }
        }
        pointerChanged()
    }

    private func cancelDocumentDrag() {
        documentDragTask?.cancel()
        documentDragTask = nil
        documentGestureStart = nil
        documentWindowDrag.reset()
        // The drag state belongs to the screen in use; a mirroring window leaves it alone.
        if isActive, model.isDocumentWindowDrag {
            model.isDocumentWindowDrag = false
            model.fileDragChanged(isDragging: false, at: nil)
            model.setTargeted(nil, false)
        }
    }

    private func watchForDragEnd() {
        guard nativeDragTask == nil else { return }
        nativeDragTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                if NSEvent.pressedMouseButtons & 1 == 0 {
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    if NSEvent.pressedMouseButtons & 1 == 0 { self.endNativeDrag(); return }
                }
            }
        }
    }

    /// Two-finger gestures over the notch, one action per gesture:
    /// sideways skips songs when music is in front (otherwise swaps activities), pulling down
    /// opens the notch and pushing up closes it. Home and its tabs keep their own scrolling.
    private func handleScroll(_ event: NSEvent) -> Bool {
        guard isActive else { return false }
        let presentation = model.presentation
        guard model.isHoveringPill || model.isHoveringNotch else { return false }
        if let tab = presentation.homeTab {
            return handlePageSwipe(event, on: tab)
        }
        let accepts: Bool = switch presentation {
        case .hidden, .idle, .compact, .expanded: true
        default: false
        }
        guard accepts else { return false }
        // Momentum after a swipe belongs to the swipe that was already handled.
        if event.momentumPhase != [] {
            return true
        }
        let isTrackpadGesture = event.phase != []
        if isTrackpadGesture, event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            scrollTotal = .zero
            scrollHandled = false
        }
        if isTrackpadGesture {
            scrollTotal.width += event.scrollingDeltaX
            scrollTotal.height += event.scrollingDeltaY
            guard !scrollHandled else { return true }
            if abs(scrollTotal.width) > 30, abs(scrollTotal.width) > abs(scrollTotal.height) {
                scrollHandled = true
                model.swipe(forward: scrollTotal.width < 0)
            } else if abs(scrollTotal.height) > 24, abs(scrollTotal.height) > abs(scrollTotal.width) {
                scrollHandled = true
                model.pull(open: Self.fingersMovedDown(scrollTotal.height, event))
            }
        } else if Date().timeIntervalSince(lastWheelStep) > 0.4 {
            // A mouse wheel has no phases: one step per notch, with a short cooldown.
            lastWheelStep = Date()
            if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
                model.swipe(forward: event.scrollingDeltaX < 0)
            } else if event.scrollingDeltaY != 0 {
                model.pull(open: Self.fingersMovedDown(event.scrollingDeltaY, event))
            }
        }
        return true
    }

    /// Rows that run sideways (the file tools, clips, countdowns) also move with a mouse wheel,
    /// which has no other way to reach the end of them. A trackpad (its scrolls have phases) swipes.
    private func scrollSideways(_ event: NSEvent) -> Bool {
        guard isActive, model.presentation.homeTab != nil, event.phase == [], event.momentumPhase == [], abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let scroll = Self.sidewaysScroller(at: event.locationInWindow, in: event.window) else { return false }
        Self.scroll(scroll, by: event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 12)
        return true
    }

    /// The row under the pointer, unless something in it scrolls up and down itself.
    static func sidewaysScroller(at point: CGPoint, in window: NSWindow?) -> NSScrollView? {
        var view = window?.contentView?.hitTest(point)
        while let current = view {
            if let scroll = current as? NSScrollView, let content = scroll.documentView {
                if content.frame.height > scroll.contentSize.height + 1 { return nil }
                if content.frame.width > scroll.contentSize.width + 1 { return scroll }
            }
            view = current.superview
        }
        return nil
    }

    static func scroll(_ scroll: NSScrollView, by delta: CGFloat) {
        guard let content = scroll.documentView else { return }
        let end = max(0, content.frame.width - scroll.contentSize.width)
        scroll.contentView.scroll(to: CGPoint(x: min(end, max(0, scroll.contentView.bounds.minX - delta)), y: scroll.contentView.bounds.minY))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// On an open page a sideways trackpad swipe moves along the strip. Everything else, and
    /// pages that scroll sideways themselves, keep their own scrolling.
    private func handlePageSwipe(_ event: NSEvent, on tab: HomeTab) -> Bool {
        let scrollsSideways: Bool = switch tab {
        case .clipboard, .tray, .countdowns: true
        case .home: model.settings.appearance.nookLayout == .elongated
        default: false
        }
        // A mouse wheel has no phases to tell a swipe from scrolling, so it only scrolls.
        guard !scrollsSideways, event.phase != [] || event.momentumPhase != [] else { return false }
        if event.momentumPhase != [] { return scrollHandled }
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            scrollTotal = .zero
            scrollHandled = false
        }
        scrollTotal.width += event.scrollingDeltaX
        scrollTotal.height += event.scrollingDeltaY
        if scrollHandled { return true }
        guard abs(scrollTotal.width) > 30, abs(scrollTotal.width) > 2 * abs(scrollTotal.height) else { return false }
        scrollHandled = true
        model.swipeTab(forward: scrollTotal.width < 0)
        return true
    }

    /// Scroll deltas follow the fingers with natural scrolling and are reversed without it.
    private static func fingersMovedDown(_ deltaY: CGFloat, _ event: NSEvent) -> Bool {
        event.isDirectionInvertedFromDevice ? deltaY > 0 : deltaY < 0
    }
}
