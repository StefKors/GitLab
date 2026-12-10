//
//  OnboardingView.swift
//  GitLab
//

#if os(macOS)
import SwiftUI
import SQLiteData
import LaunchAtLogin

enum OnboardingWindow {
    static let id = "onboarding"
    static let completedKey = "Onboarding.completed"
}

/// First-run flow: welcome, connect an account, finish. Also reachable from the empty menu bar popover.
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OnboardingWindow.completedKey) private var completed = false
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]

    private enum Step: Int, CaseIterable {
        case welcome, connect, done
    }

    @State private var step: Step = .welcome

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomeStep(next: { go(to: .connect) }, skip: finish)
                    .transition(transition)
            case .connect:
                ConnectStep(back: { go(to: .welcome) }, skip: finish, connected: { go(to: .done) })
                    .transition(transition)
            case .done:
                DoneStep(accounts: accounts, finish: finish)
                    .transition(transition)
            }
        }
        .frame(width: 480, height: 600)
        .overlay(alignment: .bottom) {
            StepDots(current: step.rawValue, count: Step.allCases.count)
                .padding(.bottom, 20)
        }
        .onDisappear { completed = true }
    }

    private var transition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .offset(x: 24)),
                removal: .opacity.combined(with: .offset(x: -24))
            )
    }

    private func go(to next: Step) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.35)) {
            step = next
        }
    }

    private func finish() {
        completed = true
        dismiss()
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    static let iconSize: CGFloat = 128

    let next: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            ZStack {
                BlueprintGrid(spacing: WelcomeStep.iconSize * BlueprintGrid.iconGridFraction)
                    .frame(width: 480, height: 300)
                    .mask(
                        RadialGradient(colors: [.black, .clear], center: .center, startRadius: 20, endRadius: 190)
                    )
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: Self.iconSize, height: Self.iconSize)
                    .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
                    .accessibilityHidden(true)
            }
            .frame(height: 220)

            VStack(spacing: 10) {
                Text("Welcome to Merger")
                    .font(.system(size: 30, weight: .bold))
                Text("Your pull requests and merge requests from GitHub and GitLab, one click away in the menu bar.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 48)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                Button(action: next) {
                    Text("Get Started")
                        .frame(width: 200)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)

                Button("Not now", action: skip)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 64)
        }
    }
}

private struct ConnectStep: View {
    let back: () -> Void
    let skip: () -> Void
    let connected: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Connect an account")
                    .font(.system(size: 26, weight: .bold))
                Text("Choose where your code lives. You can add more accounts later in Settings.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 44)

            AccountSetupView(onComplete: connected)
                .padding(.top, 28)

            Spacer(minLength: 0)

            HStack {
                Button("Back", action: back)
                Spacer()
                Button("Skip for now", action: skip)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 56)
        }
        .padding(.horizontal, 44)
    }
}

private struct DoneStep: View {
    let accounts: [Account]
    let finish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color.blue.lighter(by: 12), Color.blue.darker(by: 12)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .blue.opacity(0.35), radius: 14, y: 8)
                }
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("You're all set")
                    .font(.system(size: 30, weight: .bold))
                Text("Merger lives in your menu bar. Click its icon to see what needs your attention.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 28)
            .padding(.horizontal, 48)

            if let account = accounts.first {
                HStack(spacing: 10) {
                    GitProviderView(provider: account.provider)
                        .frame(width: 20, height: 20)
                    AccountRow(account: account)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 64)
                .padding(.top, 28)
            }

            LaunchAtLogin.Toggle("Open Merger at login")
                .padding(.top, 20)

            Spacer(minLength: 0)

            Button(action: finish) {
                Text("Done")
                    .frame(width: 200)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.bottom, 64)
        }
    }
}

// MARK: - Pieces

private struct StepDots: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.accentColor : Color.secondary.opacity(0.35))
                    .frame(width: index == current ? 18 : 6, height: 6)
            }
        }
        .animation(.smooth(duration: 0.3), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

/// The blueprint grid from the app icon, extended past its edges.
/// Lines run through the view's center (where the icon sits) so they continue the icon's own grid.
private struct BlueprintGrid: View {
    /// Spacing of the icon's grid lines as a fraction of the full icon image (measured from MergerIcon.icns).
    static let iconGridFraction: CGFloat = 223.5 / 1024

    let spacing: CGFloat

    var body: some View {
        Canvas { context, size in
            var path = Path()
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let columns = Int(ceil(size.width / spacing / 2)) + 1
            let rows = Int(ceil(size.height / spacing / 2)) + 1

            for column in -columns...columns {
                let x = center.x + CGFloat(column) * spacing
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for row in -rows...rows {
                let y = center.y + CGFloat(row) * spacing
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.blue.opacity(0.28)), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

#Preview("Onboarding") {
    OnboardingView()
        .previewEnvironment()
}
#endif
