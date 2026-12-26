import SwiftUI

public enum AppTab: Hashable, Sendable {
    case network
    case dns
    case tools
    case settings
}

public struct ContentView: View {
    @Binding public var selectedTab: AppTab
    @Environment(SharedStore.self) private var store

    public init(selectedTab: Binding<AppTab>) {
        self._selectedTab = selectedTab
    }

    public var body: some View {
        tabContent
            .tint(store.accentTheme.color)
            .preferredColorScheme(store.appearance.colorScheme)
    }

    @ViewBuilder
    private var tabContent: some View {
        let tabs = TabView(selection: $selectedTab) {
            NetworkView()
                .tabItem {
                    Label("Network", systemImage: "waveform.path.ecg")
                }
                .tag(AppTab.network)

            DnsView()
                .tabItem {
                    Label("DNS", systemImage: "server.rack")
                }
                .tag(AppTab.dns)

            ToolsView()
                .tabItem {
                    Label("Tools", systemImage: "wrench.and.screwdriver")
                }
                .tag(AppTab.tools)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(AppTab.settings)
        }

        if #available(iOS 18.0, *) {
            tabs.tabViewStyle(.sidebarAdaptable)
        } else {
            tabs
        }
    }
}
