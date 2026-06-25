import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel
    @AppStorage("comb.theme") private var themeRaw = AppTheme.system.rawValue

    @State private var selection: Tab = .scan

    enum Tab: Hashable { case scan, statements, saved, settings }

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .system }

    var body: some View {
        TabView(selection: $selection) {
            ScanView(switchToStatements: { selection = .statements })
                .tabItem { Label("Scan", systemImage: "camera.viewfinder") }
                .tag(Tab.scan)

            StatementsView()
                .tabItem { Label("Statements", systemImage: "doc.text.magnifyingglass") }
                .tag(Tab.statements)

            SavedView()
                .tabItem { Label("Saved", systemImage: "dollarsign.circle") }
                .tag(Tab.saved)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .tint(.combAccent)
        .preferredColorScheme(theme.colorScheme)
        #if DEBUG
        .onAppear {
            switch ProcessInfo.processInfo.environment["COMB_SCREEN"] {
            case "statements": selection = .statements
            case "saved": selection = .saved
            case "settings": selection = .settings
            default: break
            }
        }
        #endif
    }
}
