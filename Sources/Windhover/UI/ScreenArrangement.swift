import SwiftUI

struct ScreenArrangement: View {
    @Binding var mainIndex: Int
    let count: Int
    @State private var previewIndex: Int?
    @State private var dragOffset: CGFloat = 0

    private let tile = CGSize(width: 96, height: 62)
    private let spacing: CGFloat = 0

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(row.enumerated()), id: \.element) { position, screen in
                if screen == 0 {
                    mainTile.offset(x: dragOffset).zIndex(1).gesture(drag)
                } else {
                    Button { mainIndex = position } label: { extraTile }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Extra screen. Move the main screen here")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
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
            .overlay { Text("Main").font(.callout.weight(.semibold)).foregroundStyle(.white) }
            .frame(width: tile.width, height: tile.height)
            .padding(4)
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.red, lineWidth: 2.5) }
            .shadow(color: .black.opacity(dragOffset == 0 ? 0 : 0.3), radius: 8, y: 2)
            .accessibilityElement()
            .accessibilityLabel("Main screen, position \(shownIndex + 1) of \(count)")
    }

    private var extraTile: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(Color.primary.opacity(0.14))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)) }
            .frame(width: tile.width, height: tile.height)
            .padding(4)
            .contentShape(Rectangle())
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                let stride = tile.width + 8 + spacing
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
