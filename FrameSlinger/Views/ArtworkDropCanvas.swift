import SwiftUI
import UniformTypeIdentifiers

struct ArtworkDropCanvas: View {
    let artwork: ArtworkItem?
    let isDropTargeted: Bool
    let onChooseImage: () -> Void

    var body: some View {
        ZStack {
            frameBezel
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
        }
        .animation(.smooth(duration: 0.25), value: artwork?.id)
        .animation(.smooth(duration: 0.18), value: isDropTargeted)
    }

    private var frameBezel: some View {
        let cornerRadius: CGFloat = 16
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return ZStack {
            if let artwork {
                artworkPreview(artwork)
            } else {
                shape
                    .fill(Color.primary.opacity(0.04))
                emptyDropPrompt
            }

            if isDropTargeted {
                dropHighlightOverlay
            }
        }
        .clipShape(shape)
        .overlay {
            shape
                .strokeBorder(
                    isDropTargeted
                        ? Color.accentColor
                        : Color.white.opacity(artwork == nil ? 0.10 : 0.16),
                    lineWidth: isDropTargeted ? 2 : 1
                )
        }
        .shadow(color: .black.opacity(artwork == nil ? 0.08 : 0.30), radius: 22, y: 10)
    }

    private func artworkPreview(_ artwork: ArtworkItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(decorative: artwork.previewImage, scale: 1.0)
                .resizable()
                .aspectRatio(16.0 / 9.0, contentMode: .fill)

            // Subtle floating metadata tag
            HStack(spacing: 8) {
                Text(artwork.filename)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text("·")
                    .foregroundStyle(.secondary)
                Text(artwork.dimensionsSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if artwork.is4K {
                    Text("4K")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(.primary.opacity(0.45), lineWidth: 1)
                        }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: Capsule())
            .padding(14)
        }
    }

    private var emptyDropPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.artframe")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.secondary)

            Text("Drop Artwork Here")
                .font(.title2.weight(.semibold))

            Button("Choose Image…", systemImage: "folder", action: onChooseImage)
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.top, 4)
        }
        .padding(32)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(24)
    }

    private var dropHighlightOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial.opacity(0.65))

            VStack(spacing: 10) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(Color.accentColor)
                Text("Release to Preview on Frame TV")
                    .font(.headline)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .glassEffect(.regular.tint(Color.accentColor.opacity(0.18)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .transition(.opacity)
    }
}
