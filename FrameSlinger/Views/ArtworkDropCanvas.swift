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
                        mattedArtwork(previewCG, isUncroppedNon16x9: artwork.wasCropped, in: size)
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

            // Shadowbox sits sunken inside the TV bezel, casting a tight outer perimeter shadow onto the matte.
            if matte.style == .shadowbox {
                outerSunkenMatteShadow
            }
        }
    }

    private var outerSunkenMatteShadow: some View {
        let isDarkMat = matte.resolvedColor.isDark
        let topAlpha: Double = isDarkMat ? 0.50 : 0.30
        let sideAlpha: Double = isDarkMat ? 0.32 : 0.18
        let bottomAlpha: Double = isDarkMat ? 0.22 : 0.10

        return Rectangle()
            .fill(Color.clear)
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [Color.black.opacity(topAlpha), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 9)
            }
            .overlay(alignment: .leading) {
                LinearGradient(
                    colors: [Color.black.opacity(sideAlpha), Color.clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 7)
            }
            .overlay(alignment: .trailing) {
                LinearGradient(
                    colors: [Color.black.opacity(sideAlpha), Color.clear],
                    startPoint: .trailing,
                    endPoint: .leading
                )
                .frame(width: 7)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [Color.black.opacity(bottomAlpha), Color.clear],
                    startPoint: .bottom,
                    endPoint: .top
                )
                .frame(height: 5)
            }
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func mattedArtwork(
        _ cgImage: CGImage,
        isUncroppedNon16x9: Bool,
        in canvasSize: CGSize
    ) -> some View {
        let w = canvasSize.width
        let h = canvasSize.height

        switch matte.style {
        case .none:
            EmptyView()

        case .modernThin:
            let border = h * 0.085
            fixedOpeningArtwork(cgImage, width: w - border * 2, height: h - border * 2, bevelStrength: 0.85)

        case .modern:
            // Consistent matte thickness on all four sides (top/bottom matches left/right).
            let border = h * 0.155
            fixedOpeningArtwork(cgImage, width: w - border * 2, height: h - border * 2, bevelStrength: 1.0)

        case .modernWide:
            // Slightly thicker wide mat with consistent thickness on all four sides.
            let border = h * 0.215
            fixedOpeningArtwork(cgImage, width: w - border * 2, height: h - border * 2, bevelStrength: 1.0)

        case .shadowbox:
            // On The Frame, Shadowbox float-mounts the picture with a slim inset all around
            // and casts a tight outer drop shadow from the picture onto the sunken matte board.
            let inset = h * 0.042
            Image(decorative: cgImage, scale: 1.0)
                .resizable()
                .scaledToFill()
                .frame(width: max(1, w - inset * 2), height: max(1, h - inset * 2))
                .clipped()
                .shadow(
                    color: .black.opacity(matte.resolvedColor.isDark ? 0.60 : 0.34),
                    radius: 6,
                    x: 0,
                    y: 3
                )
                .shadow(
                    color: .black.opacity(matte.resolvedColor.isDark ? 0.40 : 0.20),
                    radius: 1.5,
                    x: 0,
                    y: 1
                )

        case .flexible:
            // Even thin border across all 4 sides for 16:9 images; adaptive aspect-preserving
            // opening for non-16:9 artwork.
            let inset = h * 0.052
            if isUncroppedNon16x9 {
                Image(decorative: cgImage, scale: 1.0)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: max(1, w - inset * 2), maxHeight: max(1, h - inset * 2))
                    .overlay {
                        matteOpeningBevel(strength: 0.9)
                    }
            } else {
                Image(decorative: cgImage, scale: 1.0)
                    .resizable()
                    .scaledToFill()
                    .frame(width: max(1, w - inset * 2), height: max(1, h - inset * 2))
                    .clipped()
                    .overlay {
                        matteOpeningBevel(strength: 0.9)
                    }
            }
        }
    }

    private func fixedOpeningArtwork(
        _ cgImage: CGImage,
        width: CGFloat,
        height: CGFloat,
        bevelStrength: Double
    ) -> some View {
        Image(decorative: cgImage, scale: 1.0)
            .resizable()
            .scaledToFill()
            .frame(width: max(1, width), height: max(1, height))
            .clipped()
            .overlay {
                matteOpeningBevel(strength: bevelStrength)
            }
    }

    private func matteOpeningBevel(strength: Double) -> some View {
        let isDarkMat = matte.resolvedColor.isDark
        let bevelWidth: CGFloat = isDarkMat ? 2.5 : 2.0

        // Overhead gallery lighting on a light paper-core 45° mat bevel:
        // - Top bevel is softly shaded
        // - Side bevels are light, closely matching the bright bottom bevel
        let topEdgeColor = Color.black.opacity(min(1.0, (isDarkMat ? 0.38 : 0.18) * strength))
        let sideEdgeColor = Color.white.opacity(min(1.0, (isDarkMat ? 0.66 : 0.58) * strength))
        let bottomEdgeColor = Color.white.opacity(min(1.0, (isDarkMat ? 0.78 : 0.72) * strength))

        return ZStack {
            // Soft recessed shadow just below the top bevel edge.
            Rectangle()
                .fill(Color.clear)
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [Color.black.opacity((isDarkMat ? 0.22 : 0.10) * strength), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 5)
                }

            // 4-sided 45° cut bevel rim (softly shaded top, light sides closely matching bright bottom).
            Rectangle()
                .fill(Color.clear)
                .overlay(alignment: .top) {
                    topEdgeColor.frame(height: bevelWidth)
                }
                .overlay(alignment: .bottom) {
                    bottomEdgeColor.frame(height: bevelWidth)
                }
                .overlay(alignment: .leading) {
                    sideEdgeColor.frame(width: bevelWidth)
                }
                .overlay(alignment: .trailing) {
                    sideEdgeColor.frame(width: bevelWidth)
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
