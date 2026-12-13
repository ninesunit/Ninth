import Foundation
import os
#if canImport(UIKit)
import UIKit
#endif

/// Memory + thermal snapshot. Used by the probe, the AI lab and bug reports.
struct MemorySnapshot: Sendable, Codable, Hashable {
    /// Physical RAM on the device.
    var physicalBytes: UInt64
    /// What this process is currently charged for (what jetsam looks at).
    var footprintBytes: UInt64
    /// How much more this process may allocate before iOS kills it.
    var availableBytes: UInt64

    /// footprint + available ≈ the per-app memory limit iOS gave us.
    var estimatedLimitBytes: UInt64 { footprintBytes + availableBytes }

    static func current() -> MemorySnapshot {
        MemorySnapshot(
            physicalBytes: ProcessInfo.processInfo.physicalMemory,
            footprintBytes: DeviceStats.footprint(),
            availableBytes: DeviceStats.availableMemory()
        )
    }

    var summary: String {
        "footprint \(DeviceStats.format(footprintBytes)), available \(DeviceStats.format(availableBytes)), limit ≈ \(DeviceStats.format(estimatedLimitBytes)), RAM \(DeviceStats.format(physicalBytes))"
    }
}

enum DeviceStats {
    static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    static func availableMemory() -> UInt64 {
        #if os(iOS) && !targetEnvironment(simulator)
        return UInt64(os_proc_available_memory())
        #else
        // os_proc_available_memory returns 0 on the simulator; report "unknown" as 0.
        return 0
        #endif
    }

    static func format(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory)
    }

    static var thermalStateDescription: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    static var isLowPowerMode: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
}
