//
//  UserAvatarView.swift
//  GitLab
//
//  Created by Stef Kors on 10/10/2024.
//

import SwiftUI
import NukeUI
import Nuke

extension Approval {
    /// GitLab returns uploaded avatars as a path relative to the instance
    func pictureURL(for account: Account?) -> URL? {
        if let picture, picture.host() == nil, let instance = account?.instance {
            return URL(string: instance + picture.absoluteString) ?? picture
        }

        return picture
    }
}

struct UserAvatarView: View {
    let author: Approval
    let account: Account?

    @Environment(\.isInWidget) private var isInWidget

    @Environment(\.widgetImages) private var widgetImages

    private var url: URL? {
        author.pictureURL(for: account)
    }

    var body: some View {
        VStack {
            if isInWidget, let avatarUrl = url, let data = widgetImages[avatarUrl], let image = PlatformImage(data: data) {
                Image(platformImage: image)
                    .resizable()
            } else {
                // Previously we used account.instace to create the base url
                LazyImage(url: url) { state in
                    if let image = state.image {
                        image
                            .resizable()
                            .transition(.opacity.combined(with: .scale).combined(with: .blurReplace))
                    }  else {
                        if let name = (author.name ?? author.username)?.first {
                            Text(String(name))
                                .foregroundStyle(.primary)
                                .frame(width: 14, height: 14, alignment: .center)
                                .font(.system(size: 8, weight: .semibold))
                                .textCase(.uppercase)
                                .contentTransition(.interpolate)
                        } else {
                            Text(Image(systemName: "person.fill"))
                                .foregroundStyle(.primary)
                                .foregroundStyle(.secondary)
                                .font(.system(size: 8, weight: .semibold))
                                .clipShape(Circle())
                                .frame(width: 14, height: 14)
                        }
                    }
                }
            }
        }
        .aspectRatio(contentMode: .fill)
        .background {
            Circle()
                .stroke(lineWidth: 1)
                .foregroundStyle(.primary)
        }
        .overlay(content: {
            Circle()
                .stroke(lineWidth: 2)
                .foregroundStyle(.primary)
        })
        .clipShape(Circle())
        .frame(width: 14, height: 14)
        .help((author.name ?? author.username) ?? "")
    }
}

#Preview {
    VStack {
        UserAvatarView(author: .preview, account: .preview)

        HStack(spacing: -4) {
            UserAvatarView(author: .preview, account: .preview)
            UserAvatarView(author: .preview2, account: .preview)
            UserAvatarView(author: .preview3, account: .preview)
        }

        HStack(spacing: -4) {
            UserAvatarView(author: .preview3, account: .preview)
            UserAvatarView(author: .preview4, account: .preview)
            UserAvatarView(author: .preview3, account: .preview)
        }

    }.scenePadding()
}
