//
//  SettingsView.swift
//
//
//  Created by Stef Kors on 21/07/2022.
//

import SwiftUI

struct SettingsView: View {

    enum Tabs: String, Hashable, CaseIterable {
        case general
        case account

        var title: LocalizedStringKey {
            switch self {
            case .general: "General"
            case .account: "Accounts"
            }
        }

        var systemImage: String {
            switch self {
            case .general: "gearshape.fill"
            case .account: "person.2.fill"
            }
        }

        var fill: Color {
            switch self {
            case .general: .gray.darker(by: 15)
            case .account: .blue.darker(by: 15)
            }
        }
    }

    @State private var selectedTab: Tabs

    init(selectedTab: Tabs = .general) {
        _selectedTab = State(initialValue: selectedTab)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selectedTab) {
                    ForEach(Tabs.allCases, id: \.self) { tab in
                        SwiftUI.Label {
                            Text(tab.title)
                        } icon: {
                            SettingsIconChip(systemImage: tab.systemImage, fill: tab.fill, size: 22)
                        }
                        .tag(tab)
                    }
                }
                .scrollContentBackground(.hidden)
                .listStyle(.sidebar)
                .padding(.top, 20)

                SettingsAboutFooter()
            }
            .frame(width: 180)

            Divider()

            ZStack {
                switch selectedTab {
                case .general: GeneralSettingsView()
                case .account: AccountSettingsView()
                }
            }
        }
    }
}

/// App identity at the bottom of the sidebar: icon, name and version.
private struct SettingsAboutFooter: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        return "Version \(short)"
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Merger")
                    .font(.callout.weight(.semibold))
                Text(version)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    SettingsView()
}
