import AppKit
import ImageIO
import SwiftUI

struct ScreenArrangement: View {
    @Binding var mainIndex: Int
    let count: Int
    @State private var previewIndex: Int?
    @State private var dragOffset: CGFloat = 0

    private let tile = CGSize(width: 96, height: 62)
    private let spacing: CGFloat = 8

    var body: some View {
        HStack(alignment: .top, spacing: spacing) {
            ForEach(Array(row.enumerated()), id: \.element) { position, screen in
                if screen == 0 {
                    mainTile.offset(x: dragOffset).zIndex(1).gesture(drag)
                } else {
                    Button { mainIndex = position } label: { screenTile(isMain: false) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Extra screen. Move the main screen here")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: shownIndex)
    }

    private var shownIndex: Int { previewIndex ?? mainIndex }

    private var row: [Int] {
        let slots = ScreenArc.slots(count: count, mainIndex: shownIndex)
        return slots.indices.sorted { slots[$0] < slots[$1] }
    }

    private var mainTile: some View {
        VStack(spacing: 6) {
            screenTile(isMain: true)
                .shadow(color: .black.opacity(dragOffset == 0 ? 0.18 : 0.35), radius: dragOffset == 0 ? 2 : 8, y: 2)
            Text("Main").font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement()
        .accessibilityLabel("Main screen, position \(shownIndex + 1) of \(count)")
    }

    private func screenTile(isMain: Bool) -> some View {
        ZStack(alignment: .top) {
            if let wallpaper = Self.wallpaper {
                Image(nsImage: wallpaper).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: tile.width, height: tile.height)
            } else {
                Color.accentColor
            }
            if isMain {
                Rectangle().fill(Color.white.opacity(0.9)).frame(height: 7)
            }
        }
        .frame(width: tile.width, height: tile.height)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.25)) }
        .contentShape(Rectangle())
    }

    private static let wallpaper: NSImage? = {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 400] as CFDictionary
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: thumbnail, size: .zero)
    }()

    private var drag: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                let stride = tile.width + spacing
                let target = min(max(mainIndex + Int((value.translation.width / stride).rounded()), 0), count - 1)
                previewIndex = target
                dragOffset = value.translation.width - CGFloat(target - mainIndex) * stride
            }
            .onEnded { _ in
                if let previewIndex { mainIndex = previewIndex }
                previewIndex = nil
                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { dragOffset = 0 }
            }
    }
}
