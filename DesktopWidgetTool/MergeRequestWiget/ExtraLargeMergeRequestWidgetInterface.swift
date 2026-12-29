//
//  ExtraLargeMergeRequestWidgetInterface.swift
//  GitLab
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI

struct ExtraLargeMergeRequestWidgetInterface: View {
    var mergeRequests: [UniversalMergeRequest]
    var accounts: [Account]
    var selectedView: QueryType

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MergeRequestWidgetHeader(count: mergeRequests.count, selectedView: selectedView)

            MergeRequestWidgetList(
                mergeRequests: mergeRequests,
                accounts: accounts,
                selectedView: selectedView
            )
        }
    }
}

#Preview {
    ExtraLargeMergeRequestWidgetInterface(
        mergeRequests: [.preview, .preview2, .preview3, .preview4],
        accounts: [.preview],
        selectedView: .authoredMergeRequests
    )
}
