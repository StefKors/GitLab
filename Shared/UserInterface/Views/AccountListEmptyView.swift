//
//  AccountListEmptyView.swift
//  GitLab
//
//  Created by Stef Kors on 10/08/2023.
//

import SwiftUI

struct AccountListEmptyView: View {
    var onAdd: () -> Void = {}

    var body: some View {
        EmptyStateView(
            systemImage: "person.crop.circle.badge.plus",
            title: "No accounts yet",
            message: "Connect GitHub or GitLab to see your pull requests and merge requests."
        ) {
            Button("Add Account", action: onAdd)
                .buttonStyle(.borderedProminent)
        }
    }
}

#Preview {
    AccountListEmptyView()
}
