import Foundation
import Testing
@testable import LazyReorderDemo

func content(_ marked: [ClosedRange<Int>], _ fingerprint: UInt64 = 0) -> FrameContent {
    FrameContent(marked: marked.map { PixelRange(top: $0.lowerBound, bottom: $0.upperBound) }, fingerprint: fingerprint)
}

func frame(_ at: Double, _ marked: [ClosedRange<Int>], _ fingerprint: UInt64 = 0) -> ScreenFrame {
    ScreenFrame(time: at, content: content(marked, fingerprint))
}
