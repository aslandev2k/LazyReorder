import Testing

/// Every test that opens a window lies in this suite, so that they run one at a time: two drags at once disturb each
/// other, and SwiftUI has one keyboard focus for all windows of an app that is not in front.
///
/// A page adds its own in a file of its folder: `extension HiddenWindowPageTests { struct KanbanDragTests { ... } }`.
@Suite(.serialized) enum HiddenWindowPageTests {}
