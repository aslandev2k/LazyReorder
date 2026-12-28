import SwiftUI

/// What follows the pointer: the request as a boarding pass, torn off at its right edge. It is drawn anew and is not the
/// picture of the row, so it is as small as a label and says more than the row does: the gate that would take it here.
struct SupportBoardingPass: View {
    let request: SupportRequest
    let drag: SupportDragState

    var body: some View {
        HStack(spacing: 0) {
            SupportPassGate(drag: drag).frame(width: 46)
            Line().stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])).frame(width: 1.5)
            VStack(alignment: .leading, spacing: -1) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(verbatim: "\(request.id)").font(SupportFont.heavy(23))
                    Text(request.topic.title.uppercased()).font(SupportFont.bold(13))
                    Spacer(minLength: 0)
                    Text(request.timeLeft)
                        .font(SupportFont.bold(15))
                        .padding(.horizontal, request.isUrgent ? 5 : 0)
                        .background((request.isUrgent ? SupportPaint.amber : .clear).color)
                }
                Text(request.subject).font(SupportFont.medium(14)).lineLimit(1)
            }
            .padding(.leading, 9)
            .padding(.trailing, 14)
        }
        .foregroundStyle(SupportPaint.ink.color)
        .frame(width: 252, height: 54)
        .background(SupportPaint.paper.color)
        .clipShape(TornEdge())
        .background { TornEdge().fill(.black.opacity(0.55)).offset(x: 3, y: 4) }
        // A picture drawn anew is held at the same part of its height as the row was. With clear space above, the pointer
        // and the line are mostly over the paper and not across its words.
        .padding(.top, 72)
    }

    private nonisolated struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            }
        }
    }

    /// Paper that was torn, not cut: teeth of uneven depth.
    nonisolated struct TornEdge: Shape {
        private static let depths: [CGFloat] = [1, 5, 2, 6, 3, 5, 0, 4, 2, 6, 1, 4, 2]

        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                for (place, depth) in Self.depths.enumerated() {
                    path.addLine(to: CGPoint(x: rect.maxX - depth, y: rect.minY + rect.height * CGFloat(place) / CGFloat(Self.depths.count - 1)))
                }
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

/// The gate under the pointer, on a flap. An X where nothing would take the request.
private struct SupportPassGate: View {
    let drag: SupportDragState

    var body: some View {
        VStack(spacing: 1) {
            Text("GATE").font(SupportFont.bold(10)).foregroundStyle(SupportPaint.warmWhite.color)
            SupportFlapCount(text: gate, cellCount: 1, size: SupportFlapSize(letterSize: 26, width: 26, height: 30), ink: .ink, flap: .signal, delay: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SupportPaint.ink.color)
    }

    private var gate: String {
        switch drag.takingListID {
        case .person(let personID): "\(personID)"
        case .queue: "Q"
        case nil: "X"
        }
    }
}

#Preview {
    SupportBoardingPass(
        request: SupportRequest(id: 47_919, subject: "Whole team is locked out", customer: "Sundial Hotels", topic: .login, plan: "Corp", minutesLeft: 9, isUrgent: true),
        drag: SupportDragState()
    )
    .padding(40)
    .background(SupportPaint.graphite.color)
    .preferredColorScheme(.dark)
}
