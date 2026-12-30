import Darwin
import Foundation
import Testing

/// System-wide CPU utilization, including the test process. Compare with
/// a short sample before fixture preparation, outside the timed trials.
struct InteractionLoad {
    private let ticks: (UInt32, UInt32, UInt32, UInt32)

    init() throws {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var info = host_cpu_load_info_data_t()
        let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        try #require(result == KERN_SUCCESS && count == capacity)
        ticks = info.cpu_ticks
    }

    private func busyPercent() throws -> Double {
        let end = try InteractionLoad().ticks
        // Darwin CPU_STATE order is user, system, idle, nice. Each counter
        // may wrap independently, so widen after taking the difference.
        let busy = UInt64(end.0 &- ticks.0) + UInt64(end.1 &- ticks.1) + UInt64(end.3 &- ticks.3)
        let total = busy + UInt64(end.2 &- ticks.2)
        try #require(total > 0, "No CPU ticks during the measurement")
        return 100 * Double(busy) / Double(total)
    }

    static func baseline() async throws -> Double {
        let start = try InteractionLoad()
        try await Task.sleep(for: .seconds(2))
        return try start.busyPercent()
    }

    func report(_ name: String, baseline: Double) throws {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        print("load \(name) cores=\(cores) before=\(baseline) during=\(try busyPercent())")
    }
}
