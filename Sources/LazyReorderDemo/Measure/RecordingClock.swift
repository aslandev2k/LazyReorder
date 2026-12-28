import Darwin

/// All times of a recording are seconds of the media clock (`CACurrentMediaTime`), which counts
/// the same ticks as the display time of a captured picture.
nonisolated enum RecordingClock {
    private static let secondsPerTick: Double = {
        var base = mach_timebase_info()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1e9
    }()

    static func seconds(ticks: UInt64) -> Double { Double(ticks) * secondsPerTick }

    /// Processor time this thread has used, in seconds. Waiting does not count, so a busy Mac does not blur it.
    static func threadCPUSeconds() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }
}
