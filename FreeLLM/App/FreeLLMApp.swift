import SwiftUI
import UIKit

@main
struct FreeLLMApp: App {
    @StateObject private var directory = DirectoryStore()
    @StateObject private var keys = KeychainStore()
    @StateObject private var favorites = FavoritesStore()
    @AppStorage("themeMode") private var themeModeRaw = ThemeMode.system.rawValue

    init() {
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithTransparentBackground()
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(directory)
                .environmentObject(keys)
                .environmentObject(favorites)
                .tint(Ink.cinnabar)
                .preferredColorScheme((ThemeMode(rawValue: themeModeRaw) ?? .system).colorScheme)
        }
    }
}

struct RootView: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            DirectoryView()
                .tabItem { Label("目录", systemImage: "square.stack.3d.up") }
                .tag(0)
            ChatView()
                .tabItem { Label("试聊", systemImage: "bubble.left.and.bubble.right") }
                .tag(1)
            ProvidersView()
                .tabItem { Label("密钥", systemImage: "key.viewfinder") }
                .tag(2)
            SettingsView()
                .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
                .tag(3)
        }
    }
}
