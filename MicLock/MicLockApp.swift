import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct MicLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var audioManager = AudioDeviceManager()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(audioManager: audioManager)
        } label: {
            Image(systemName: audioManager.isLocked ? "lock.fill" : "lock.open.fill")
        }
    }
}
