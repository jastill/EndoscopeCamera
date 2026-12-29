import SwiftUI

@main
struct EndoscopeApp: App {
    @StateObject private var camera = CameraModel()
    @StateObject private var library = PhotoLibrary()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingHelp = false

    var body: some Scene {
        #if os(macOS)
        Window("NookCam", id: "main") {
            content
                .frame(minWidth: 560, minHeight: 460)
                // The camera keeps streaming unless told to stop.
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in camera.stop() }
        }
        .defaultSize(width: 860, height: 740)
        .commands {
            CommandGroup(replacing: .help) { Button("NookCam Help") { showingHelp = true }.keyboardShortcut("?") }
        }
        #else
        WindowGroup {
            content
                // Otherwise the phone locks while you're looking at the live view.
                .onChange(of: camera.state) { _, state in UIApplication.shared.isIdleTimerDisabled = state == .streaming }
                .onChange(of: scenePhase) { _, phase in
                if phase == .active { camera.start() } else if phase == .background { camera.stop() }
            }
        }
        #endif
    }

    private var content: some View {
        ContentView(showingHelp: $showingHelp)
            .environmentObject(camera)
            .environmentObject(library)
            .onAppear { camera.start() }
    }
}
