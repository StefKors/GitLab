//
//  MediumMergeRequestWidgetInterface.swift
//  GitLab
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI

struct MediumMergeRequestWidgetInterface: View {
    var mergeRequests: [UniversalMergeRequest]
    var accounts: [Account]
    var selectedView: QueryType

    private var providers: [GitProvider] {
        Array(Set(accounts.compactMap { $0.provider }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MergeRequestWidgetHeader(count: mergeRequests.count, selectedView: selectedView)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(mergeRequests.prefix(5)), id: \.id) { request in
                    let account = accounts.first(where: { $0.id == request.accountsId })
                    WidgetMRRowIcon(request: request, providers: providers, account: account)
                }
            }
        }
        .frame(alignment: .top)
    }
}

#Preview {
    VStack {
        GroupBox {
            MediumMergeRequestWidgetInterface(
                mergeRequests: [.preview, .preview4, .preview3, .preview2],
                accounts: [.preview],
                selectedView: .reviewRequestedMergeRequests
            )
            .padding(20)
        }

        GroupBox {
            MediumMergeRequestWidgetInterface(
                mergeRequests: [.preview, .previewGitHub, .preview3, .preview2],
                accounts: [.preview, .previewGitHub],
                selectedView: .authoredMergeRequests
            )
            .padding(20)
        }
    }
    .scenePadding()
}

#Preview {
    MediumMergeRequestWidgetInterface(
        mergeRequests: [.preview, .preview2, .preview3, .preview4],
        accounts: [.preview],
        selectedView: .authoredMergeRequests
    )
}
