//
//  GeneralSettingsView.swift
//  GitLab
//
//  Created by Stef Kors on 08/11/2024.
//

import SwiftUI
import LaunchAtLogin

enum RequestLanguageType: String, Codable, CaseIterable, Identifiable {
    case mergeRequest = "Merge Request"
    case pullRequest = "Pull Request"
    case auto = "Automatic"
    var id: Self { self }
}


struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: SettingsState

    @State private var isSettingActivationPolicy: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsTitleView(label: "General", systemImage: "gear", fill: .gray.darker(by: 15))
                .padding()
                .padding(.leading, 4)

            Divider()

            Form {
                Section {
                    LaunchAtLogin.Toggle("Open at login")

                    Toggle(isOn: $settings.activationPolicy) {
                        SettingRowLabel(
                            title: "Show in Dock",
                            detail: "Merger always lives in the menu bar. Turn this on to also show it in the Dock."
                        )
                    }
                    .disabled(isSettingActivationPolicy)
                    .onChange(of: settings.activationPolicy) { oldValue, newValue in
                        isSettingActivationPolicy = true
                        /// Wait until the dock icon's appearance/disappearance animation completes before allowing to toggle it again.
                        /// Otherwise, there is a chance of having multiple app icons in the dock :)
                        Task {
                            try? await Task.sleep(nanoseconds: NSEC_PER_MSEC * 150)
                            isSettingActivationPolicy = false
                        }
                    }
                } header: {
                    Text("Startup")
                        .foregroundStyle(.secondary)
                }

                Section {
                    Toggle(isOn: $settings.showShareButton) {
                        SettingRowLabel(
                            title: "Show share button",
                            detail: "Adds a button to each row that copies a link to the request."
                        )
                    }

                    Picker(selection: $settings.requestLanguage) {
                        ForEach(RequestLanguageType.allCases) { type in
                            if type == .auto {
                                (Text(type.rawValue) + Text(" (\(settings.language.rawValue))").foregroundStyle(.secondary))
                                    .tag(type)
                            } else {
                                Text(type.rawValue).tag(type)
                            }
                        }
                    } label: {
                        Text("Request type")
                    }

                    Text("Automatic follows the naming of your first account: pull requests for GitHub, merge requests for GitLab.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("Merge Requests")
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .groupBoxStyle(PlainGroupBoxStyle())
        }
    }
}

/// A setting's name with a quieter explanation underneath.
struct SettingRowLabel: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    GeneralSettingsView()
}
