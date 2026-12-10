//
//  AddAccountView.swift
//  GitLab
//
//  Created by Stef Kors on 10/08/2023.
//

import SwiftUI
import SQLiteData

struct AddAccountView: View {
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]
    @EnvironmentObject private var accountSlotStore: AccountSlotStore
    @EnvironmentObject private var noticeState: NoticeState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if accountSlotStore.canAddAccount(currentCount: accounts.count) {
                Text("Add account")
                    .font(.title2.weight(.semibold))

                AccountSetupView(onComplete: { dismiss() })
            } else {
                limitReached
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
#if os(macOS)
        .padding(24)
        .frame(width: 440)
#else
        .padding()
        .presentationDragIndicator(.hidden)
        .presentationDetents([.medium])
#endif
    }

    @ViewBuilder
    private var limitReached: some View {
        Text("Account limit reached")
            .font(.title2.weight(.semibold))

        Text("You are using \(accounts.count) of \(accountSlotStore.maxAllowedAccounts) accounts.")
            .foregroundStyle(.secondary)

        if let nextProduct = accountSlotStore.nextAccountSlotProduct {
            Text("Unlock one more permanent account slot for \(nextProduct.displayPrice) to use up to \(nextProduct.totalAccountCount) accounts.")
#if os(macOS)
            HStack {
                Button("Unlock Account Slot") {
                    Task { await purchaseNextSlot() }
                }
                .buttonStyle(.borderedProminent)

                Button("Restore Purchases") {
                    Task { await restorePurchases() }
                }
            }
#else
            Text("Extra account slots can be purchased on macOS and will unlock here automatically after restore.")
                .foregroundStyle(.secondary)
#endif
        } else if accountSlotStore.nextRequiredProductID != nil {
            AccountSlotStatusView()
        } else {
            Text("You have reached the maximum supported account limit.")
                .foregroundStyle(.secondary)
        }
    }

    @MainActor
    private func purchaseNextSlot() async {
        do {
            try await accountSlotStore.purchaseNextSlot()
            noticeState.addNotice(
                notice: NoticeMessage(
                    label: "Account slot purchased successfully.",
                    type: .information
                )
            )
        } catch AccountSlotStoreError.purchaseCancelled {
            return
        } catch {
            noticeState.addNotice(
                notice: NoticeMessage(
                    label: error.localizedDescription,
                    type: .error
                )
            )
        }
    }

    @MainActor
    private func restorePurchases() async {
        do {
            try await accountSlotStore.restorePurchases()
            noticeState.addNotice(
                notice: NoticeMessage(
                    label: "Purchases restored.",
                    type: .information
                )
            )
        } catch {
            noticeState.addNotice(
                notice: NoticeMessage(
                    label: error.localizedDescription,
                    type: .error
                )
            )
        }
    }
}

/// Shown instead of a purchase button while slot products load, or when the App Store has none to offer.
struct AccountSlotStatusView: View {
    @EnvironmentObject private var accountSlotStore: AccountSlotStore

    var body: some View {
        if accountSlotStore.purchaseOptionsAreUnavailable {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Extra account slots aren't available yet")
                    Text("The App Store didn't return any purchase options. Try again later.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button("Try Again") {
                    Task { await accountSlotStore.loadProducts() }
                }
            }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading purchase options…")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview("MacOS") {
    AddAccountView()
        .previewEnvironment()
}

#Preview("iOS") {
    VStack {
        Spacer()
    }
    .sheet(isPresented: .constant(true), content: {
        AddAccountView()
    })
}
