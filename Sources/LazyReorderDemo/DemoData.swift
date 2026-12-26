import Foundation

struct DemoItem: Identifiable, Equatable {
    let id: Int
    let height: CGFloat
    let hue: Double
    var title: String { "Item \(id)" }
}

struct DemoGroup: Identifiable {
    let id: Int
    var items: [DemoItem]
    var title: String { items.isEmpty ? "Group \(id + 1), empty" : "Group \(id + 1)" }

    /// The same list every time: items of different heights, spread over the groups, the last group empty.
    static func sample(items count: Int, groups groupCount: Int) -> [DemoGroup] {
        let heights: [CGFloat] = [28, 44, 32, 96, 60, 28, 160, 40]
        let filled = max(1, groupCount - 1)
        return (0..<groupCount).map { group in
            let ids = group < filled ? Array(count * group / filled ..< count * (group + 1) / filled) : []
            return DemoGroup(id: group, items: ids.map { id in
                DemoItem(id: id, height: heights[id % heights.count], hue: Double(id % 24) / 24)
            })
        }
    }
}
