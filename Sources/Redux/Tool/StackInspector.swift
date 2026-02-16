//
//  StackInspector.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/05.
//

import Darwin

/// Debug-only utility for monitoring thread stack usage during store operations.
/// Enabled via `@TaskLocal` flag; logs stack pointer and bytes used at tagged checkpoints.
enum StackInspector {
    @TaskLocal static var isEnabled = false

    @inline(__always)
    static func currentSP() -> UInt {
        var x = 0
        return UInt(bitPattern: withUnsafePointer(to: &x) { UnsafeRawPointer($0) })
    }

    static func stackBase() -> UInt {
        let pthread = pthread_self()
        let base = pthread_get_stackaddr_np(pthread)
        return UInt(bitPattern: base)
    }

    static func stackSize() -> UInt {
        let pthread = pthread_self()
        return UInt(pthread_get_stacksize_np(pthread))
    }

    static func usedBytes() -> UInt {
        let base = stackBase()
        let sp = currentSP()
        return base &- sp
    }

    static func log(_ tag: String) {
        guard isEnabled else { return }
        let sp = currentSP()
        let used = usedBytes()
        print("🧵 [\(tag)] SP=0x\(String(sp, radix: 16)) used=\(used) bytes")
    }
}
