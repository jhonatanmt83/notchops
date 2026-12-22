//
//  SystemStats.swift
//  NotchOps
//
//  CPU load and memory in use
//

import Combine
import Darwin
import Foundation

@MainActor
final class SystemStats: ObservableObject {
    @Published private(set) var cpu: Double?
    @Published private(set) var memory: Memory?

    struct Memory: Equatable {
        let used: UInt64
        let total: UInt64
        var share: Double { total == 0 ? 0 : min(1, Double(used) / Double(total)) }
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
        memory = readMemory() ?? memory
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

    /// Same sum as "Memory Used" in Activity Monitor: apps, wired and compressed
    private func readMemory() -> Memory? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let apps = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        let pages = apps + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        return Memory(used: pages * UInt64(getpagesize()), total: Foundation.ProcessInfo.processInfo.physicalMemory)
    }
}
