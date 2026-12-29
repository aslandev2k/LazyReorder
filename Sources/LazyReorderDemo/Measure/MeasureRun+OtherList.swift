import CoreGraphics

/// `--measure library --lists across`: from the first group of one list to the first group of the other, and back.
extension MeasureRun {
    func planDragToOtherList(number: Int, model: DemoModel) throws -> PlannedDrag {
        guard let place = model.lists.place(of: item), place.group == 0 else { throw RunFailure("the item has left the first groups") }
        let isInFirst = place.list == \DemoLists.firstList
        guard let source = model.lists[keyPath: place.list].first, let target = (isInFirst ? model.secondList : model.firstList).first else { throw RunFailure("there is no other list") }
        let now = DropPlan(heights: source.items.prefix(60).map(\.height), heading: DemoGroup.headingHeight).slot(from: place.index, to: place.index)
        let plan = DropPlan(heights: target.items.prefix(60).map(\.height), heading: DemoGroup.headingHeight)
        let places = plan.destinationsFromOtherList(now, within: edge...(size.height - edge))
        guard !places.isEmpty else { throw RunFailure("nowhere to drag to in the other list") }
        // The same places in every run, as those of `DropPlan.destination`.
        let to = places[(number * 5 + 2) % places.count], row = plan.slot(from: to, to: to)
        var order = target.items.map(\.id)
        let next = order[to]
        order.insert(item, at: to)
        let secondX = pressX + size.width / 2
        return PlannedDrag(
            to: to, groupID: target.id, nextItemID: next,
            start: CGPoint(x: isInFirst ? pressX : secondX, y: (now.lowerBound + now.upperBound) / 2),
            // Well inside the upper half of the row it comes before.
            end: CGPoint(x: isInFirst ? secondX : pressX, y: row.lowerBound + (row.upperBound - row.lowerBound) / 4),
            rowBeforeDrag: now, order: Array(order.prefix(DragRecorder.orderLength)),
            expected: PixelRange(top: Int(row.lowerBound), bottom: Int(row.lowerBound + now.upperBound - now.lowerBound) - 1)
        )
    }
}
