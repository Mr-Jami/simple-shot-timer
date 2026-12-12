// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import Foundation

final class WatchCommandGate {
    private var seen: [String: Double] = [:]
    func reject(_ message: [String: Any], now: Double, foreground: Bool) -> String? {
        guard foreground else { return "Open Shot Timer app on iPhone." }
        guard let id = message["id"] as? String, UUID(uuidString: id) != nil,
              let sent = message["sent"] as? Double, sent.isFinite,
              now - sent >= -2, now - sent <= 5,
              let action = message["action"] as? String,
              ["start", "stop", "sync"].contains(action) else { return "Invalid or expired command." }
        seen = seen.filter { now - $0.value < 10 }
        guard seen[id] == nil else { return "Duplicate command ignored." }
        seen[id] = now
        return nil
    }
}

/// Restore the previous idle policy, without undoing a newly started run's lock.
struct WatchIdleLease {
    private var previous: Bool?
    mutating func update(ready: Bool, current: Bool, runAwake: Bool) -> Bool? {
        if ready {
            if previous == nil { previous = current }
            return true
        }
        guard let saved = previous else { return nil }
        previous = nil
        return saved || runAwake
    }
}

enum WatchDisplay {
    static func canStart(phase: String, ready: Bool, fresh: Bool, pending: Bool) -> Bool {
        ready && fresh && !pending && ["idle", "finished"].contains(phase)
    }
}