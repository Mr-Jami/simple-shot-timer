import Foundation
func drain() { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
func snapshot(_ phase: String, sent: Double = Date().timeIntervalSince1970) -> [String: Any] {
    ["phase": phase, "ready": true, "canStart": true, "sent": sent, "observed": sent, "count": 1, "first": 2210, "total": 2210]
}
// UI placeholders must not create phone observations or freshness.
let results = WatchModel()
let placeholders = ["Shots 0", "First —", "Total —"]
assert(results.resultLines == placeholders, "No snapshot still shows three separate result lines")
assert(results.state.isEmpty && !results.fresh, "Rendering cannot fabricate a fresh observation")
results.state = ["count": 0, "first": 0, "total": 0]
assert(results.resultLines == placeholders, "Zero shots has no measured first or total")
results.state = snapshot("running")
assert(results.resultLines == ["Shots 1", "First 2.21", "Total 2.21"], "One shot has no undefined split")
results.state = ["count": 2, "first": 2210, "total": 2500, "split": 290]
assert(results.resultLines == ["Shots 2", "First 2.21", "Total 2.50", "Last split 0.29"])
results.fresh = false
assert(results.resultLines.count == 4, "Keep actual prior results when stale")
results.state = ["count": 2, "first": -1, "split": NSNull()]
assert(results.resultLines == ["Shots 2", "First —", "Total —"], "Missing and negative metrics use em dashes")
results.state = ["count": 2, "first": 0, "total": 0, "split": 0]
assert(results.resultLines == ["Shots 2", "First 0.00", "Total 0.00", "Last split 0.00"])
results.state = ["count": 1, "split": 100]
assert(results.resultLines == ["Shots 1", "First —", "Total —"], "A split requires at least two recognized shots")
results.state = ["first": 100]
assert(results.resultLines == placeholders, "Metrics alone do not invent a shot count")
results.state = ["count": 0]
assert(results.resultLines == placeholders, "Reset removes prior results even while stale")
// Exercise actual snapshot acceptance, completion, disconnect and a new run.
let lifecycle = WatchModel()
lifecycle.active = true
assert(lifecycle.status == "Connecting…" && lifecycle.resultLines == placeholders)
assert(!lifecycle.resultsAreStale && lifecycle.state.isEmpty && !lifecycle.fresh)
WCSession.default.isReachable = true
var emptyRun = snapshot("idle")
emptyRun["count"] = 0
emptyRun["first"] = NSNull()
emptyRun["total"] = NSNull()
lifecycle.session(WCSession.default, didReceiveMessage: emptyRun)
drain()
assert(lifecycle.fresh && lifecycle.resultLines == placeholders && !lifecycle.resultsAreStale)
lifecycle.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
let finalLines = ["Shots 1", "First 2.21", "Total 2.21"]
assert(lifecycle.status == "FINISHED" && lifecycle.resultLines == finalLines)
WCSession.default.isReachable = false
lifecycle.sessionReachabilityDidChange(WCSession.default)
drain()
assert(lifecycle.resultsAreStale && lifecycle.resultLines == finalLines)
WCSession.default.isReachable = true
var newRun = snapshot("countdown")
newRun["count"] = 0
newRun["first"] = NSNull()
newRun["total"] = NSNull()
lifecycle.session(WCSession.default, didReceiveMessage: newRun)
drain()
assert(lifecycle.fresh && !lifecycle.resultsAreStale && lifecycle.resultLines == placeholders)
lifecycle.fresh = false
assert(!lifecycle.resultsAreStale, "No measured results in this run to mark stale")
results.state = ["count": 2, "first": NSNull(), "total": -1, "split": -1]
assert(results.resultLines == ["Shots 2", "First —", "Total —"])
let recovery = WatchModel()
recovery.active = true
let opened = Date()
assert(recovery.status == "Connecting…" && !recovery.showRetry)
recovery.updateConnection(now: opened.addingTimeInterval(2.9))
assert(!recovery.showRetry)
recovery.updateConnection(now: opened.addingTimeInterval(3.1))
assert(recovery.showRetry && recovery.status == "Check iPhone connection")
WCSession.default.isReachable = true
var unavailable = snapshot("idle")
unavailable["ready"] = false
recovery.session(WCSession.default, didReceiveMessage: unavailable)
drain()
assert(!recovery.showRetry && recovery.status == "Open Shot Timer app on iPhone.")
recovery.updateConnection(now: Date().addingTimeInterval(3.1))
assert(recovery.showRetry && !recovery.canPerformPrimaryAction)
recovery.send("sync")
let retryCount = WCSession.default.messages.count
recovery.send("sync")
assert(WCSession.default.messages.count == retryCount && recovery.pendingAction == "sync")
WCSession.default.failure?(NSError(domain: "retry", code: 1))
drain()
assert(recovery.showRetry, "Failed retry must not restart the initial connection grace period")
recovery.send("sync")
WCSession.default.reply?(["accepted": true, "state": snapshot("idle")])
drain()
assert(!recovery.showRetry)
recovery.sessionReachabilityDidChange(WCSession.default)
drain()
assert(!recovery.showRetry)
recovery.updateConnection(now: Date().addingTimeInterval(3.1))
assert(recovery.showRetry)
recovery.active = false
recovery.active = true
assert(recovery.connecting && !recovery.showRetry)
recovery.updateConnection(now: Date().addingTimeInterval(3.1))
assert(recovery.showRetry, "Wake requires fresh communication within its own grace period")
var wakeCache = snapshot("idle")
wakeCache["observed"] = Date().timeIntervalSince1970 - 10
recovery.session(WCSession.default, didReceiveMessage: wakeCache)
drain()
assert(recovery.showRetry && !recovery.fresh, "Cached state cannot hide recovery UI")
recovery.session(WCSession.default, didReceiveMessage: snapshot("idle"))
drain()
assert(!recovery.showRetry)
let model = WatchModel()
model.active = true
WCSession.default.isReachable = false
model.send("sync")
assert(model.error.isEmpty, "Connection status already supplies the recovery instruction")
WCSession.default.isReachable = true
model.session(WCSession.default, didReceiveMessage: snapshot("running"))
drain()
assert(model.fresh && model.phase == "running" && !model.canStart)
assert(model.error.isEmpty, "Fresh running snapshot must clear obsolete unavailable warning")
let beforeSleep = snapshot("finished")
model.active = false
model.session(WCSession.default, didReceiveMessage: beforeSleep)
drain()
assert(!model.fresh && !model.canStart, "Sleeping watch must not regain freshness")
model.active = true
model.session(WCSession.default, didReceiveMessage: beforeSleep)
drain()
assert(!model.fresh && !model.canStart, "Pre-wake snapshot must not enable START")
model.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(model.canStart)
let older = snapshot("running", sent: Date().timeIntervalSince1970 - 1)
model.session(WCSession.default, didReceiveMessage: older)
drain()
assert(model.phase == "finished", "Late running snapshot must not overwrite finished")
WCSession.default.isReachable = false
model.sessionReachabilityDidChange(WCSession.default)
drain()
model.session(WCSession.default, didReceiveMessage: snapshot("idle"))
drain()
assert(!model.fresh && !model.canStart, "Disconnected delivery cannot establish freshness")
WCSession.default.isReachable = true
model.active = false
model.active = true
model.session(WCSession.default, didReceiveMessage: snapshot("idle"))
drain()
var busy = snapshot("finished")
busy["canStart"] = false
model.session(WCSession.default, didReceiveMessage: busy)
drain()
assert(!model.canStart, "Finished is not restart-ready while phone still owns teardown")
let messagesBefore = WCSession.default.messages.count
model.send("start")
assert(WCSession.default.messages.count == messagesBefore, "Stale or busy Start must be blocked at send")
model.active = false
model.active = true
var cached = snapshot("finished")
cached["observed"] = Date().timeIntervalSince1970 - 10
model.session(WCSession.default, didReceiveMessage: cached)
drain()
assert(!model.fresh && !model.canStart, "Native sync cannot relabel cached Flutter state fresh")
// Reply from an older command must not replace a newer pushed phone result.
model.session(WCSession.default, didReceiveMessage: snapshot("idle"))
drain()
model.send("start")
let oldReply = WCSession.default.reply!
let runningReply = snapshot("running")
model.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
oldReply(["accepted": true, "state": runningReply])
drain()
assert(model.phase == "finished" && model.canStart)
model.send("start")
WCSession.default.reply?(["accepted": false, "error": "Start cancelled. Check iPhone.", "state": snapshot("idle")])
drain()
model.session(WCSession.default, didReceiveMessage: snapshot("idle"))
drain()
assert(model.error == "Start cancelled. Check iPhone.", "Do not clear real command failures as transport recovery")
let duplicate = snapshot("idle")
model.session(WCSession.default, didReceiveMessage: duplicate)
drain()
RunLoop.main.run(until: Date().addingTimeInterval(4.1))
assert(!model.fresh && !model.canStart)
model.session(WCSession.default, didReceiveMessage: duplicate)
drain()
assert(!model.fresh, "Duplicate snapshots must not renew freshness")
// Stop uses the same guarded path for touch and the primary hand gesture.
for phase in ["countdown", "running"] {
    model.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
    model.fresh = false
    let blockedCount = WCSession.default.messages.count
    model.send("stop")
    assert(WCSession.default.messages.count == blockedCount, "Stale Stop must be blocked in the model")
    model.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
    model.send("stop")
    assert(WCSession.default.messages.count == blockedCount + 1)
    model.send("stop")
    assert(WCSession.default.messages.count == blockedCount + 1, "Pending Stop cannot repeat")
    WCSession.default.reply?(["accepted": true, "state": snapshot("finished")])
    drain()
    assert(model.canStart)
}
for phase in ["idle", "finished", "countdown", "running"] {
    model.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
    assert(model.status == ["idle": "READY TO TIME SHOTS", "finished": "FINISHED", "countdown": "STAND BY", "running": "LISTENING FOR SHOTS"][phase]!)
    let action = ["countdown", "running"].contains(phase) ? "stop" : "start"
    assert(model.primaryAction == action && model.canPerformPrimaryAction)
    for reason in ["stale", "disconnected", "notReady", "inactive"] {
        model.fresh = reason != "stale"
        WCSession.default.isReachable = reason != "disconnected"
        model.state["ready"] = reason != "notReady"
        model.active = reason != "inactive"
        let count = WCSession.default.messages.count
        model.performPrimaryAction()
        assert(WCSession.default.messages.count == count, "Blocked primary must not send: \(reason)")
        model.active = true
        WCSession.default.isReachable = true
        model.session(WCSession.default, didReceiveMessage: snapshot(phase))
        drain()
    }
    model.performPrimaryAction()
    assert(model.pendingAction == action)
    assert(model.status == (action == "start" ? "STARTING…" : "STOPPING…"))
    assert(model.phase == phase, "Sending must not invent an acknowledged phone phase")
    assert(!model.canPerformPrimaryAction)
    WCSession.default.reply?(["accepted": true, "state": snapshot(action == "start" ? "running" : "finished")])
    drain()
    assert(model.pendingAction == nil)
}
model.send("sync")
assert(model.status == "Refreshing…" && !model.canPerformPrimaryAction)
WCSession.default.reply?(["accepted": true, "state": snapshot("idle")])
drain()
model.send("start")
WCSession.default.failure?(NSError(domain: "test", code: 1))
drain()
assert(model.pendingAction == nil && model.status == "Connecting…")
model.updateConnection(now: Date().addingTimeInterval(3.1))
assert(model.showRetry && model.status == "Check iPhone connection")
// Readiness rejections are contextual, not permanent command failures.
for instruction in ["Keep iPhone unlocked with app open.", "Open Timer on iPhone.", "Open Shot Timer app on iPhone."] {
    for phase in ["idle", "countdown", "running", "finished"] {
        let recovered = WatchModel()
        recovered.active = true
        recovered.send("sync")
        var notReady = snapshot("idle")
        notReady["ready"] = false
        WCSession.default.reply?(["accepted": false, "error": instruction, "state": notReady])
        drain()
        assert(recovered.status == "Open Shot Timer app on iPhone.")
        assert(!recovered.error.contains("unlocked"), "Normalize legacy phone guidance")
        var ready = snapshot(phase)
        ready["canStart"] = ["idle", "finished"].contains(phase)
        recovered.session(WCSession.default, didReceiveMessage: ready)
        drain()
        assert(recovered.error.isEmpty, "Fresh ready state must remove readiness guidance in \(phase)")
        assert(recovered.canPerformPrimaryAction)
        // A late rejection cannot resurrect guidance after a newer ready push.
        recovered.send("sync")
        let oldState = notReady
        recovered.session(WCSession.default, didReceiveMessage: snapshot(phase))
        drain()
        WCSession.default.reply?(["accepted": false, "error": instruction, "state": oldState])
        drain()
        assert(recovered.error.isEmpty, "Late readiness rejection must not override current ready state")
    }
}
print("Watch model recovery and primary control checks passed")
