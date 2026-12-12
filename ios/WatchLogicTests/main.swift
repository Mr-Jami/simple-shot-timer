// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import Foundation
let gate = WatchCommandGate()
let message: [String: Any] = ["id": UUID().uuidString, "action": "start", "sent": 100.0]
assert(gate.reject(message, now: 100, foreground: false) == "Open Shot Timer app on iPhone.")
assert(gate.reject(message, now: 100, foreground: true) == nil)
assert(gate.reject(message, now: 100, foreground: true) != nil)
assert(gate.reject(["id": UUID().uuidString, "action": "start", "sent": 90.0], now: 100, foreground: true) != nil)
assert(!WatchDisplay.canStart(phase: "running", ready: true, fresh: true, pending: false))
assert(!WatchDisplay.canStart(phase: "idle", ready: true, fresh: false, pending: false))
assert(WatchDisplay.canStart(phase: "finished", ready: true, fresh: true, pending: false))
var lease = WatchIdleLease()
assert(lease.update(ready: true, current: false, runAwake: false) == true)
assert(lease.update(ready: false, current: true, runAwake: false) == false)
assert(lease.update(ready: false, current: true, runAwake: false) == nil)
assert(lease.update(ready: true, current: false, runAwake: false) == true)
assert(lease.update(ready: false, current: true, runAwake: true) == true)
print("Watch logic checks passed")