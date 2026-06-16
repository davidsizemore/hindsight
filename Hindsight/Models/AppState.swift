import Foundation
import AppKit
import SwiftUI
import ServiceManagement
import IOKit.pwr_mgt

class AppState: NSObject, ObservableObject {
    /// Set in `init`; lets the app delegate consult break state when deciding
    /// whether a quit should be allowed. Weak — the app holds the strong ref.
    static weak var shared: AppState?

    @Published var isPaused: Bool = false          // user-initiated pause
    @Published var isOnCall: Bool = false          // auto-pause: camera/mic in use
    @Published var showingBreakModal: Bool = false
    @Published var dismissButtonEnabled: Bool = false
    @Published var currentQuote: Quote
    @Published var remainingWaitTime: TimeInterval = 0
    @Published private(set) var timeUntilNextBreak: TimeInterval = 0
    @Published var launchAtLogin: Bool = false {
        didSet { updateLaunchAtLogin() }
    }
    @Published var useTerminalStyle: Bool = false

    private var breakTimer: Timer?
    private var waitTimer: Timer?
    private var updateTimer: Timer?
    #if DEBUG
    private let breakInterval: TimeInterval = 30 // 30 seconds for testing
    #else
    private let breakInterval: TimeInterval = 20 * 60 // 20 minutes
    #endif

    private var breakWindows: [NSWindow] = []
    private var sleepObserver: Any?
    private var wakeObserver: Any?
    private var isAsleep = false
    private var preventSleepAssertionID: IOPMAssertionID = 0

    private let meetingMonitor = MeetingMonitor()
    private var activity: NSObjectProtocol?

    /// True while a break is on screen — used to block quitting mid-break.
    var isBreakActive: Bool { showingBreakModal }

    override init() {
        self.currentQuote = QuoteManager.shared.getRandomQuote()
        super.init()
        AppState.shared = self

        setupSleepWakeHandlers()
        setupMeetingMonitor()
        startUpdateTimer()
        updateRunState()

        #if DEBUG
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            self.showBreak()
        }
        #endif

        // Check current launch at login status
        #if !DEBUG
        launchAtLogin = SMAppService.mainApp.status == .enabled
        #endif

        // Allow system sleep when the app is idle.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated,
            reason: "Break timer active"
        )
    }

    // MARK: - Timers & run state

    /// Starts or stops the break timer based on all the reasons we might not
    /// want breaks right now. Breaks run only when the user hasn't paused, the
    /// machine is awake, and there's no active call.
    private func updateRunState() {
        if !isPaused && !isOnCall && !isAsleep {
            startBreakTimer()
        } else {
            breakTimer?.invalidate()
            breakTimer = nil
        }
        updateTimeUntilNextBreak()
    }

    private func startBreakTimer() {
        breakTimer?.invalidate()
        breakTimer = Timer.scheduledTimer(withTimeInterval: breakInterval, repeats: false) { [weak self] _ in
            self?.showBreak()
        }
    }

    private func startUpdateTimer() {
        guard updateTimer == nil else { return }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateTimeUntilNextBreak()
        }
    }

    func pauseTimer() {
        isPaused = true
        updateRunState()
    }

    func resumeTimer() {
        isPaused = false
        updateRunState()
    }

    private func setupSleepWakeHandlers() {
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.isAsleep = true
            self?.updateRunState()
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.isAsleep = false
            self?.updateRunState()
        }
    }

    private func setupMeetingMonitor() {
        meetingMonitor.onChange = { [weak self] inCall in
            guard let self else { return }
            self.isOnCall = inCall
            self.updateRunState()
        }
        meetingMonitor.start()
    }

    // MARK: - Sleep assertions

    private func preventSleep() {
        var assertionID: IOPMAssertionID = 0
        let reason = "Break in progress" as CFString
        let success = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID)
        if success == kIOReturnSuccess {
            preventSleepAssertionID = assertionID
        }
    }

    private func allowSleep() {
        if preventSleepAssertionID != 0 {
            IOPMAssertionRelease(preventSleepAssertionID)
            preventSleepAssertionID = 0
        }
    }

    // MARK: - Break presentation

    func showBreak() {
        guard !showingBreakModal else { return }

        // Prevent sleep while the break is on screen.
        preventSleep()

        currentQuote = QuoteManager.shared.getRandomQuote()
        remainingWaitTime = dismissDelay
        dismissButtonEnabled = false

        withAnimation(.easeOut(duration: 0.3)) {
            showingBreakModal = true
        }
        showBreakWindows()

        // Drive the countdown bar.
        waitTimer?.invalidate()
        let interval: TimeInterval = 0.05
        waitTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            guard let self else { return }
            withAnimation(.linear(duration: interval)) {
                self.remainingWaitTime -= interval
                if self.remainingWaitTime <= 0 {
                    self.remainingWaitTime = 0
                    timer.invalidate()
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + dismissDelay) { [weak self] in
            self?.waitTimer?.invalidate()
            withAnimation(.easeInOut(duration: 0.3)) {
                self?.dismissButtonEnabled = true
            }
        }
    }

    func dismissBreak() {
        waitTimer?.invalidate()
        withAnimation(.easeIn(duration: 0.3)) {
            showingBreakModal = false
        }
        hideBreakWindows()
        allowSleep()
        // Schedule the next break starting from now.
        updateRunState()
    }

    /// A borderless overlay window that still accepts the Return-key shortcut.
    private final class BreakWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }

    /// Covers every display edge-to-edge so the user can't see or click around
    /// the break. The break card is shown only on the primary display.
    private func showBreakWindows() {
        teardownBreakWindows()

        let primary = NSScreen.main
        for screen in NSScreen.screens {
            let window = BreakWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false)
            window.setFrame(screen.frame, display: true)
            window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            // Non-opaque so the behind-window frosted-glass blur can sample the
            // live desktop. The window still intercepts all input.
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false

            let host = NSHostingView(
                rootView: BreakOverlayView(showsCard: screen == primary)
                    .environmentObject(self))
            host.frame = window.contentLayoutRect
            host.autoresizingMask = [.width, .height]
            window.contentView = host

            window.alphaValue = 0
            window.makeKeyAndOrderFront(nil)
            window.animator().alphaValue = 1
            breakWindows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hideBreakWindows() {
        let windows = breakWindows
        breakWindows.removeAll()
        guard !windows.isEmpty else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            for window in windows { window.animator().alphaValue = 0 }
        } completionHandler: {
            for window in windows { window.orderOut(nil) }
        }
    }

    private func teardownBreakWindows() {
        for window in breakWindows { window.orderOut(nil) }
        breakWindows.removeAll()
    }

    // MARK: - Helpers

    var dismissDelay: TimeInterval {
        #if DEBUG
        return 5 // 5 seconds for testing
        #else
        return 30 // 30 seconds
        #endif
    }

    private func updateTimeUntilNextBreak() {
        guard let breakTimer else {
            timeUntilNextBreak = breakInterval
            return
        }
        timeUntilNextBreak = max(0, breakTimer.fireDate.timeIntervalSinceNow)
    }

    private func updateLaunchAtLogin() {
        #if DEBUG
        print("Debug mode: Launch at login settings not modified")
        #else
        if launchAtLogin {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        #endif
    }

    deinit {
        meetingMonitor.stop()
        teardownBreakWindows()
        if let sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver)
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        breakTimer?.invalidate()
        waitTimer?.invalidate()
        updateTimer?.invalidate()
        allowSleep()
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
    }
}
