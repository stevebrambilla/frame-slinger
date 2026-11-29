import SwiftUI

@main
struct FrameSlingerApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup("Frame Slinger") {
            ContentView(appState: appState)
                .onOpenURL { url in
                    appState.loadArtwork(from: url)
                }
        }
        .defaultSize(width: 900, height: 640)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Artwork…") {
                    appState.presentOpenPanel()
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandMenu("Frame TV") {
                Button("Send to Frame TV") {
                    appState.sendArtwork()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!appState.canSend)

                Button(appState.showMatteTray ? "Hide Matte Options" : "Show Matte Options") {
                    appState.showMatteTray.toggle()
                }
                .keyboardShortcut("m", modifiers: .command)

                Divider()

                Button("Rescan Network") {
                    appState.startDiscovery()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(appState.isDiscovering)

                if appState.artwork != nil {
                    Divider()

                    Button("Clear Artwork") {
                        appState.clearArtwork()
                    }
                    .keyboardShortcut(.delete, modifiers: .command)
                }
            }
        }
    }
}
