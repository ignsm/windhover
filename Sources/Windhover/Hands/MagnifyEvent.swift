import CoreGraphics

enum MagnifyEvent {
    enum Phase: Int64 {
        case began = 1
        case changed = 2
        case ended = 4
    }

    private static let gestureType = CGEventType(rawValue: 29)
    private static let kindField = CGEventField(rawValue: 110)
    private static let amountField = CGEventField(rawValue: 113)
    private static let phaseField = CGEventField(rawValue: 132)
    private static let magnifyKind: Int64 = 8

    static func post(_ amount: Double, phase: Phase, at point: CGPoint?) {
        guard let type = gestureType, let kindField, let amountField, let phaseField,
              let event = CGEvent(source: nil) else { return }
        event.type = type
        if let point { event.location = point }
        event.setIntegerValueField(kindField, value: magnifyKind)
        event.setDoubleValueField(amountField, value: amount)
        event.setIntegerValueField(phaseField, value: phase.rawValue)
        event.post(tap: .cghidEventTap)
    }
}
