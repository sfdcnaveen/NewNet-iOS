import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@main
struct NewNetApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var store: SharedStore
    @State private var speedTest: SpeedTestService
    @State private var connectionProvider: ConnectionInfoProvider
    @State private var liveSampler: LiveSpeedSampler
    @State private var keepAwake: KeepAwakeManager
    @State private var selectedTab: AppTab = .network

    init() {
        let sharedStore = SharedStore()
        _store = State(initialValue: sharedStore)
        _speedTest = State(initialValue: SpeedTestService(store: sharedStore))
        _connectionProvider = State(initialValue: ConnectionInfoProvider(store: sharedStore))
        _liveSampler = State(initialValue: LiveSpeedSampler(store: sharedStore))
        _keepAwake = State(initialValue: KeepAwakeManager(store: sharedStore))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(selectedTab: $selectedTab)
                .environment(store)
                .environment(speedTest)
                .environment(connectionProvider)
                .environment(liveSampler)
                .environment(keepAwake)
                .tint(store.accentTheme.color)
                .preferredColorScheme(store.appearance.colorScheme)
                .onAppear {
                    applyWindowAppearance(store.appearance)
                }
                .onChange(of: store.appearance) { _, newAppearance in
                    applyWindowAppearance(newAppearance)
                }
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        keepAwake.handleSceneDidBecomeActive()
                        liveSampler.start()
                    case .background, .inactive:
                        liveSampler.stop()
                        store.writeWidgetSnapshotAndReload()
                    @unknown default:
                        break
                    }
                }
        }
    }

    private func applyWindowAppearance(_ appearance: AppAppearance) {
        #if canImport(UIKit)
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = appearance.userInterfaceStyle
            }
        }
        #endif
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "newnet" else { return }
        let host = url.host?.lowercased() ?? ""
        switch host {
        case "speedtest":
            selectedTab = .network
            speedTest.start(connectionType: connectionProvider.snapshot.transport.rawValue)
        case "keepawake":
            selectedTab = .network
            if keepAwake.isActive {
                keepAwake.setPreset(.off)
            } else {
                keepAwake.setPreset(.m30)
            }
        case "dns":
            selectedTab = .dns
        case "tools":
            selectedTab = .tools
        case "settings":
            selectedTab = .settings
        default:
            selectedTab = .network
        }
    }
}
