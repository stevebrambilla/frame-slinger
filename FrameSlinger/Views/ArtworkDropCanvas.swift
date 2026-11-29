import SwiftUI
import UniformTypeIdentifiers

struct ArtworkDropCanvas: View {
    let artwork: ArtworkItem?
    let matte: MatteOption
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
        .animation(.smooth(duration: 0.22), value: matte)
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
        let previewCG = artwork.previewCGImage(for: matte)
        let is4K = artwork.isNative4K(for: matte)

        return ZStack(alignment: .bottomLeading) {
            GeometryReader { proxy in
                let size = proxy.size
                ZStack {
                    if matte.isEnabled {
                        matteBoardBackground
                        mattedArtwork(previewCG, in: size)
                    } else {
                        Image(decorative: previewCG, scale: 1.0)
                            .resizable()
                            .aspectRatio(16.0 / 9.0, contentMode: .fill)
                            .frame(width: size.width, height: size.height)
                            .clipped()
                    }
                }
                .frame(width: size.width, height: size.height)
            }

            // Subtle floating metadata tag
            HStack(spacing: 8) {
                Text(artwork.filename)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text("·")
                    .foregroundStyle(.secondary)
                Text(artwork.dimensionsSummary(for: matte))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if is4K {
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

    private var matteBoardBackground: some View {
        ZStack {
            matte.resolvedColor.swiftUIColor

            // Subtle museum mat-board top lighting so the matte feels tactile rather than flat.
            LinearGradient(
                colors: [
                    Color.white.opacity(matte.resolvedColor.isDark ? 0.06 : 0.14),
                    Color.clear,
                    Color.black.opacity(matte.resolvedColor.isDark ? 0.16 : 0.07),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    @ViewBuilder
    private func mattedArtwork(_ cgImage: CGImage, in canvasSize: CGSize) -> some View {
        let w = canvasSize.width
        let h = canvasSize.height

        switch matte.style {
        case .none:
            EmptyView()

        case .modernThin:
            fixedOpeningArtwork(cgImage, width: w * 0.89, height: h * 0.89, isShadowbox: false)

        case .modern:
            fixedOpeningArtwork(cgImage, width: w * 0.78, height: h * 0.78, isShadowbox: false)

        case .modernWide:
            fixedOpeningArtwork(cgImage, width: w * 0.64, height: h * 0.64, isShadowbox: false)

        case .shadowbox:
            fixedOpeningArtwork(cgImage, width: w * 0.74, height: h * 0.74, isShadowbox: true)

        case .panoramic:
            fixedOpeningArtwork(cgImage, width: w * 0.87, height: h * 0.56, isShadowbox: false)

        case .flexible:
            let inset = min(w, h) * 0.11
            Image(decorative: cgImage, scale: 1.0)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: max(1, w - inset * 2), maxHeight: max(1, h - inset * 2))
                .overlay {
                    matteOpeningBevel(isShadowbox: false)
                }
        }
    }

    private func fixedOpeningArtwork(
        _ cgImage: CGImage,
        width: CGFloat,
        height: CGFloat,
        isShadowbox: Bool
    ) -> some View {
        Image(decorative: cgImage, scale: 1.0)
            .resizable()
            .scaledToFill()
            .frame(width: max(1, width), height: max(1, height))
            .clipped()
            .overlay {
                matteOpeningBevel(isShadowbox: isShadowbox)
            }
    }

    private func matteOpeningBevel(isShadowbox: Bool) -> some View {
        ZStack {
            if isShadowbox {
                // Deep recessed drop shadow cast from the shadowbox mat onto the artwork.
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.42), lineWidth: 2)
                    .overlay(alignment: .top) {
                        LinearGradient(
                            colors: [Color.black.opacity(0.48), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 18)
                    }
                    .overlay(alignment: .leading) {
                        LinearGradient(
                            colors: [Color.black.opacity(0.28), Color.clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 12)
                    }
                    .overlay(alignment: .trailing) {
                        LinearGradient(
                            colors: [Color.black.opacity(0.22), Color.clear],
                            startPoint: .trailing,
                            endPoint: .leading
                        )
                        .frame(width: 10)
                    }
            } else {
                // Subtle 45-degree paper mat-board bevel edge.
                Rectangle()
                    .strokeBorder(
                        Color.black.opacity(matte.resolvedColor.isDark ? 0.50 : 0.16),
                        lineWidth: 1
                    )
                    .overlay(alignment: .top) {
                        LinearGradient(
                            colors: [Color.black.opacity(0.16), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 5)
                    }
            }
        }
        .allowsHitTesting(false)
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
