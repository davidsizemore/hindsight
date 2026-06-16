//
//  HindsightApp.swift
//  Hindsight
//
//  Created by David Sizemore on 2/4/25.
//

import SwiftUI

@main
struct HindsightApp: App {
    @StateObject private var appState = AppState()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            MenuBarIcon()
        }
        .menuBarExtraStyle(.window)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide dock icon — this is a menu bar accessory app.
        NSApp.setActivationPolicy(.accessory)
    }

    /// Block quitting (including ⌘Q) while a break is on screen, so the break
    /// can't be skipped by quitting the app.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if AppState.shared?.isBreakActive == true {
            NSSound.beep()
            return .terminateCancel
        }
        return .terminateNow
    }
}
