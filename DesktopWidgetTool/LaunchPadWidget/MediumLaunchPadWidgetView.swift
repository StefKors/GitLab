//
//  MediumLaunchPadWidgetView.swift
//  DesktopWidgetToolExtension
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI

struct MediumLaunchPadWidgetView: View {
    nonisolated static let maxItems = 10

    let repos: [LaunchpadRepo]

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((1...Self.maxItems).reversed(), id: \.self) { count in
                WidgetLaunchPadRow(repos: repos, length: count)
            }
        }
    }
}

#Preview {
    MediumLaunchPadWidgetView(repos: [.preview, .preview2, .preview3])
}
