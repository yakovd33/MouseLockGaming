import SwiftUI

struct GameCardView: View {
    let item: GameItem
    let onTap: () -> Void
    var onDelete: (() -> Void)? = nil

    @State private var thumbnail: ThumbnailResult?
    @State private var isLoadingThumbnail = false

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                thumbnailHeader
                cardFooter
            }
            .background(Color(hex: "141923"))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 6)
        }
        .buttonStyle(ConsoleCardButtonStyle())
        .contextMenu {
            Button {
                onTap()
            } label: {
                Label("Launch Game", systemImage: "play.fill")
            }

            if let onDelete {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete Bookmark", systemImage: "trash")
                }
            }
        }
        .task(id: item.urlString) {
            guard thumbnail == nil, !isLoadingThumbnail else { return }
            isLoadingThumbnail = true
            let result = await ThumbnailService.shared.thumbnail(for: item.urlString)
            await MainActor.run {
                self.thumbnail = result
                self.isLoadingThumbnail = false
            }
        }
    }

    private var thumbnailHeader: some View {
        ZStack {
            // Stylized gradient base
            LinearGradient(
                colors: item.gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle console mesh glow
            RadialGradient(
                colors: [Color.white.opacity(0.18), Color.clear],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 160
            )

            if let thumbnail {
                switch thumbnail.style {
                case .banner:
                    GeometryReader { geometry in
                        Image(uiImage: thumbnail.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                case .favicon:
                    Image(uiImage: thumbnail.image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 58, height: 58)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.black.opacity(0.32))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                                )
                        )
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: item.symbolName)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                }
            }

            // Bottom gradient scrim for readability
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.55)],
                startPoint: .center,
                endPoint: .bottom
            )

            // Top-right badge / custom delete button
            VStack {
                HStack {
                    Spacer()
                    if let onDelete {
                        Button(role: .destructive, action: onDelete) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Color.black.opacity(0.58), in: Circle())
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete \(item.title)")
                    }
                }
                Spacer()
                HStack {
                    Text(item.subtitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(
                            Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                        )
                    Spacer()
                }
            }
            .padding(10)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipped()
    }

    private var cardFooter: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(item.hostDisplay)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.52))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ConsoleCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .brightness(configuration.isPressed ? 0.05 : 0.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
