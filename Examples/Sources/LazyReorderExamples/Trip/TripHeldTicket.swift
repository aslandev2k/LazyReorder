import LazyReorder
import SwiftUI

/// What is in the hand: the ticket alone, cut out of the library's picture of its row, tilted, with its
/// length on the stub, light on dark. Where it is refused the stub has a cross and the ticket is struck through.
struct TripHeldTicket: View {
    let entry: TripEntry
    let rowPicture: LazyReorderHeldRowPicture
    /// The row it was taken from. `nil`: from the ideas.
    let layout: TripRowLayout?
    let notes: TripDragNotes

    var body: some View {
        rowPicture
            .mask { onTicket { shape in shape } whenCut: { Rectangle() } }
            .overlay {
                if notes.isRefused { onTicket { shape in strikes.clipShape(shape) } whenCut: { strikes.clipped() } }
            }
            // It falls from the ticket, as all else is cut away by now.
            .shadow(color: .black.opacity(0.5), radius: 12, y: 9)
            // Within the ticket, so that it covers nothing of the one below.
            .overlay {
                onTicket { shape in
                    badge.frame(width: shape.stubWidth).frame(maxWidth: .infinity, alignment: .trailing).clipShape(shape)
                } whenCut: {
                    badge.frame(width: TripTicket.stubWidth).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .rotationEffect(.degrees(-1.5))
    }

    private var strikes: some View { TripStrikes().stroke(TripInk.roof.color, lineWidth: 2) }

    private var badge: some View {
        ZStack {
            Rectangle().fill((notes.isRefused ? TripInk.roof : TripInk.deep).color)
            if notes.isRefused {
                Image(systemName: "xmark").font(.system(size: 18, weight: .black))
            } else {
                Text(TripTime.lengthText(minutes: entry.minutes)).font(TripType.light(layout == nil ? 16 : 21))
            }
        }
        .foregroundStyle(TripInk.paper.color)
    }

    /// Lays something over the ticket in the library's picture of the row. That has only the part of the row that was seen,
    /// and does not say whether the upper or the lower edge of the list cut the rest off, so nobody knows where the ticket
    /// is in it then: such a picture is shown as it is.
    private func onTicket<Content: View, Cut: View>(
        @ViewBuilder _ content: @escaping (TripTicketShape) -> Content, @ViewBuilder whenCut cut: @escaping () -> Cut
    ) -> some View {
        GeometryReader { area in
            if area.size.height < (layout?.height ?? TripRow.ideaHeight) - 1 {
                cut().frame(width: area.size.width, height: area.size.height)
            } else {
                let ticket = TripRow.ticketFrame(inRowOfSize: area.size, layout: layout)
                content(TripTicketShape(stubWidth: layout == nil ? TripTicket.ideaStubWidth : TripTicket.stubWidth))
                    .frame(width: ticket.width, height: ticket.height)
                    .offset(x: ticket.minX, y: ticket.minY)
            }
        }
    }
}

nonisolated private struct TripStrikes: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 14) {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            }
        }
    }
}

/// The page's own line: a thread with a bead in the color of the light at that hour, and the time it would start. The
/// library draws it above the picture in the hand, so the time is never hidden. A view of its own, since the library
/// evaluates the line only when its length or its group changes, and the time changes from row to row.
struct TripDropThread: View {
    let length: CGFloat
    let isInDay: Bool
    let notes: TripDragNotes

    var body: some View {
        let landing = notes.landingAtLine
        HStack(spacing: 0) {
            if isInDay {
                Text(landing?.starts.text ?? "")
                    .font(TripType.light(26))
                    .foregroundStyle(TripInk.deep.color)
                    .frame(width: 82, height: 32)
                    .background(TripInk.paper.color)
                    .padding(.leading, 18)
            }
            Circle()
                .fill((landing.map { TripLight.sky(at: $0.starts) } ?? TripInk.cobalt).color)
                .strokeBorder(TripInk.paper.color, lineWidth: 3)
                .background { Circle().fill(TripInk.deep.color).padding(-1.5) }
                .frame(width: 20, height: 20)
                .padding(.leading, isInDay ? 0 : 2)
            Rectangle()
                .fill(TripInk.paper.color)
                .frame(height: 3)
                .background { Rectangle().fill(TripInk.deep.color).padding(.vertical, -1.5) }
        }
        .padding(.trailing, 16)
        .frame(width: length)
    }
}

/// Tells the page which row the line is at: only the row knows. It draws nothing.
struct TripLineReader: View {
    let entryID: TripEntry.ID
    let notes: TripDragNotes

    var body: some View {
        LazyReorderRowReader { row in
            let edge = row.dropLineEdge
            Color.clear.onChange(of: edge, initial: true) { notes.noteLine(at: edge, of: entryID) }
        }
        .allowsHitTesting(false)
    }
}
