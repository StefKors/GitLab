//
//  AccountRow.swift
//  GitLab
//
//  Created by Stef Kors on 10/08/2023.
//

import SwiftUI

struct AccountRow: View {
    let account: Account

    private var host: String {
        if let url = URL(string: account.instance), let host = url.host() {
            // The API host is an implementation detail; show the product host
            return host == "api.github.com" ? "github.com" : host
        }
        return account.instance
    }

    private var authMethod: LocalizedStringKey {
        account.refreshToken != nil ? "Signed in with \(account.provider.rawValue)" : "Access token"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(host)
            HStack(spacing: 4) {
                Text(authMethod)
                Text("·")
                Text("Added \(account.createdAt.formatted(.relative(presentation: .named, unitsStyle: .wide)))")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    AccountRow(account: .preview)
        .scenePadding()
}
