import SwiftUI
import KerfData

/// Root settings layout. Custom sidebar + scrollable detail pane. Replaces
/// SwiftUI's stock `NavigationSplitView` so we get full control over chrome,
/// padding, dividers, and selection visuals.
public struct SettingsView: View {
    public enum Tab: String, CaseIterable, Identifiable {
        case general    = "settings.tab.general"
        case provider   = "settings.tab.provider"
        case shortcuts  = "settings.tab.shortcuts"
        case appRules   = "settings.tab.appRules"
        case scenes     = "settings.tab.scenes"
        case history    = "settings.tab.history"

        public var id: String { rawValue }

        /// Localized display name shown in the sidebar and as the
        /// detail-pane title. `rawValue` is the L10n key; resolving it
        /// here keeps the call sites a single property access.
        public var displayName: String { L10n.t(rawValue) }

        var systemImage: String {
            switch self {
            case .general:   return "gearshape"
            case .provider:  return "cloud"
            case .shortcuts: return "keyboard"
            case .appRules:  return "app.badge"
            case .scenes:    return "wand.and.stars"
            case .history:   return "clock.arrow.circlepath"
            }
        }
    }

    @State private var selected: Tab = .general

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(
                selection: $selected,
                items: Tab.allCases.map {
                    SettingsSidebar<Tab>.Item(
                        id: $0,
                        label: $0.displayName,
                        systemImage: $0.systemImage
                    )
                },
                footer: footer
            )

            Divider().opacity(0.4)

            detail
        }
        .frame(minWidth: 820, minHeight: 560)
    }

    @ViewBuilder
    private var detail: some View {
        ZStack(alignment: .top) {
            Color(nsColor: .textBackgroundColor).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    detailTitle
                    Group {
                        switch selected {
                        case .general:   GeneralTab()
                        case .provider:  ProviderTab()
                        case .shortcuts: ShortcutsTab()
                        case .appRules:  AppRulesTab()
                        case .scenes:    ScenesTab()
                        case .history:   HistoryTab()
                        }
                    }
                }
                .padding(.horizontal, 48)
                .padding(.top, 36)
                .padding(.bottom, 48)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var detailTitle: some View {
        Text(selected.displayName)
            .font(.system(size: 28, weight: .semibold))
            .tracking(-0.5)
            .foregroundStyle(.primary)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text("v0.1.0")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.tertiary)
            Spacer(minLength: 0)
        }
    }
}
