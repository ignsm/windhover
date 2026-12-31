import SwiftUI

struct ScreenArrangement: View {
    @Binding var mainIndex: Int
    let count: Int
    @State private var previewIndex: Int?
    @State private var dragOffset: CGFloat = 0

    private let tile = CGSize(width: 96, height: 62)
    private let spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(row.enumerated()), id: \.element) { position, screen in
                if screen == 0 {
                    mainTile.offset(x: dragOffset).zIndex(1).gesture(drag)
                } else {
                    Button { mainIndex = position } label: { extraTile(number: screen + 1) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Screen \(screen + 1). Move the main screen here")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: shownIndex)
    }

    private var shownIndex: Int { previewIndex ?? mainIndex }

    private var row: [Int] {
        let slots = ScreenArc.slots(count: count, mainIndex: shownIndex)
        return slots.indices.sorted { slots[$0] < slots[$1] }
    }

    private var mainTile: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(Color.accentColor)
            .overlay(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 7, topTrailingRadius: 7)
                    .fill(Color.white.opacity(0.92))
                    .frame(height: 9)
            }
            .overlay { Text("Main").font(.callout.weight(.semibold)).foregroundStyle(.white).padding(.top, 9) }
            .frame(width: tile.width, height: tile.height)
            .shadow(color: .black.opacity(dragOffset == 0 ? 0.12 : 0.3), radius: dragOffset == 0 ? 2 : 8, y: 2)
            .accessibilityElement()
            .accessibilityLabel("Main screen, position \(shownIndex + 1) of \(count)")
    }

    private func extraTile(number: Int) -> some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(Color.primary.opacity(0.14))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)) }
            .overlay { Text("\(number)").font(.callout.weight(.medium)).foregroundStyle(.secondary) }
            .frame(width: tile.width, height: tile.height)
            .contentShape(Rectangle())
    }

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
