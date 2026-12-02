import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if !Bundle.main.bundlePath.hasSuffix(".app"),
           let appIcon = ResourceLoader.nsImage(named: "app_icon") {
            NSApp.applicationIconImage = appIcon
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct GoPlayMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = MouseViewModel()

    var body: some Scene {
        Window("HUAWEI GoPlay", id: "main") {
            DashboardView(viewModel: viewModel)
                .preferredColorScheme(.light)
                .frame(minWidth: 940, minHeight: 600)
        }
        .defaultSize(width: 1024, height: 640)

        MenuBarExtra {
            MenuBarView(viewModel: viewModel)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: viewModel.menuBarSymbolName)
                Text(viewModel.menuBarLabelText)
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.menu)
    }
}
