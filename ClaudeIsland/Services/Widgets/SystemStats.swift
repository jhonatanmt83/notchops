//
//  SystemStats.swift
//  NotchOps
//
//  CPU load and battery level
//

import Combine
import Darwin
import Foundation
import IOKit.ps

@MainActor
final class SystemStats: ObservableObject {
    @Published private(set) var cpu: Double?
    @Published private(set) var battery: Battery?

    struct Battery: Equatable {
        let level: Double
        let isCharging: Bool
    }

    struct Ticks: Equatable {
        let busy: UInt64
        let total: UInt64
    }

    private var previous: Ticks?
    private let host = mach_host_self()

    func refresh() {
        if let ticks = readTicks() {
            if let previous { cpu = Self.load(from: previous, to: ticks) ?? cpu }
            previous = ticks
        }
        battery = Self.readBattery()
    }

    static func load(from old: Ticks, to new: Ticks) -> Double? {
        guard new.total > old.total, new.busy >= old.busy else { return nil }
        return Double(new.busy - old.busy) / Double(new.total - old.total)
    }

    private func readTicks() -> Ticks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        // User, system, idle, nice
        let ticks = info.cpu_ticks
        let busy = UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3)
        return Ticks(busy: busy, total: busy + UInt64(ticks.2))
    }

    /// Nil on Macs without a battery
    private static func readBattery() -> Battery? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = info[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = info[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return Battery(
                level: Double(current) / Double(maximum),
                isCharging: info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            )
        }
        return nil
    }
}
