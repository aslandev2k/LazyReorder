import Foundation
import Testing
@testable import LazyReorderDemo

struct RunPlaceTests {
    private let area = CGRect(x: 0, y: 50, width: 1000, height: 800)
    private func origin(_ point: CGPoint?) -> CGPoint {
        RunApp.windowOrigin(window: CGSize(width: 400, height: 330), content: CGSize(width: 400, height: 300), in: area, holding: point, at: CGPoint(x: 100, y: 200))
    }

    @Test func windowIsPutUnderThePointer() {
        #expect(origin(nil) == CGPoint(x: 300, y: 285))
        // 100 from the left and 200 from the top of the content is 100 from its bottom.
        #expect(origin(CGPoint(x: 500, y: 400)) == CGPoint(x: 400, y: 300))
        #expect(origin(CGPoint(x: 0, y: 849)) == CGPoint(x: 0, y: 520))
    }

    /// A row under the real pointer is hovered, whatever a check does.
    @Test(arguments: [(500, 450, 0), (499, 450, 600), (690, 300, 0), (310, 600, 600), (20, 450, 300), (500, 830, 300)] as [(CGFloat, CGFloat, CGFloat)])
    func windowIsPutBesideThePointer(x: CGFloat, y: CGFloat, left: CGFloat) {
        let size = CGSize(width: 400, height: 330), pointer = CGPoint(x: x, y: y)
        let origin = RunApp.windowOrigin(window: size, content: CGSize(width: 400, height: 300), in: area, holding: nil, at: .zero, beside: pointer)
        #expect(origin == CGPoint(x: left, y: 285) && !CGRect(origin: origin, size: size).contains(pointer))
    }

    /// Wherever the pointer is, the probe's window fits under it and the pointer is away from where the item goes.
    @Test(arguments: [(5, 60), (995, 60), (5, 840), (995, 840), (500, 450)] as [(CGFloat, CGFloat)])
    func probeStaysAwayFromThePointer(x: CGFloat, y: CGFloat) {
        let screen = CGRect(x: 0, y: 50, width: 1000, height: 1100), pointer = CGPoint(x: x, y: y * 1100 / 800)
        let layout = EventDeliveryProbe.Layout(pointer: pointer, screen: screen)
        #expect(layout.canTellApart(underPointer: layout.pointerRow))
        let anchor = CGPoint(x: layout.isListLeft ? 140 : 420, y: 36 + (CGFloat(layout.pointerRow) + 0.5) * 40)
        let origin = RunApp.windowOrigin(window: CGSize(width: 560, height: 512), content: CGSize(width: 560, height: 480), in: screen, holding: pointer, at: anchor)
        let row = Int(((480 - (pointer.y - origin.y) - 36) / 40).rounded(.down))
        #expect(layout.canTellApart(underPointer: row), "over row \(row)")
        #expect((pointer.x - origin.x < 280) == layout.isListLeft)
        #expect(!layout.canTellApart(underPointer: layout.wanted + 1) && !layout.canTellApart(underPointer: nil))
    }

    @Test func probeTellsWhoDecidedThePlace() {
        #expect(EventDeliveryResult.ofListDrag(landed: 5, wanted: 5, underPointer: 9) == .works)
        #expect(EventDeliveryResult.ofListDrag(landed: 8, wanted: 5, underPointer: 9) == .pointerDecides)
        #expect(EventDeliveryResult.ofListDrag(landed: 1, wanted: 5, underPointer: 9) == .elsewhere)
        #expect(EventDeliveryResult.ofListDrag(landed: nil, wanted: 5, underPointer: 9) == .nothing)
        #expect(EventDeliveryResult.ofOwnDrag(translation: CGSize(width: 30, height: 199), wanted: CGSize(width: 30, height: 200)) == .works)
        #expect(EventDeliveryResult.ofOwnDrag(translation: .zero, wanted: CGSize(width: 30, height: 200)) == .elsewhere)
        #expect(EventDeliveryResult.ofOwnDrag(translation: nil, wanted: .zero) == .nothing)
    }
}
