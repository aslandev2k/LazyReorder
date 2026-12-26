import Testing

/// Suites that keep the main thread busy or watch it: one after the other, never beside each other.
@Suite(.serialized) enum MainThreadTests {}
