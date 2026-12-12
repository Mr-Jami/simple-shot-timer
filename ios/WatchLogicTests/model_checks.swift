import Foundation
var testSuites: [String] = []
func freshDefaults() -> UserDefaults {
    let name = "WatchModelTests.\(UUID().uuidString)"
    testSuites.append(name)
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}
defer {
    for name in testSuites { UserDefaults(suiteName: name)!.removePersistentDomain(forName: name) }
}
func drain() { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
func snapshot(_ phase: String, sent: Double = Date().timeIntervalSince1970) -> [String: Any] {
    ["phase": phase, "ready": true, "canStart": true, "sent": sent, "observed": sent, "count": 1, "first": 2210, "total": 2210]
}
// UI placeholders must not create phone observations or freshness.
let results = WatchModel(defaults: freshDefaults())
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
let lifecycle = WatchModel(defaults: freshDefaults())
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
let recovery = WatchModel(defaults: freshDefaults())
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
let model = WatchModel(defaults: freshDefaults())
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
        let recovered = WatchModel(defaults: freshDefaults())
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
// An accepted running -> finished observation qualifies, including zero shots.
let tipDefaults = freshDefaults()
let tip = WatchModel(defaults: tipDefaults)
tip.active = true
func observeTip(_ phase: String, ready: Bool = true, canStart: Bool = true) {
    var value = snapshot(phase)
    value["count"] = 0
    value["ready"] = ready
    value["canStart"] = canStart
    tip.session(WCSession.default, didReceiveMessage: value)
    drain()
}
assert(!tip.showDoubleTapTip)
var staleFinish = snapshot("finished")
staleFinish["observed"] = Date().timeIntervalSince1970 - 10
tip.session(WCSession.default, didReceiveMessage: staleFinish)
drain()
assert(!tip.tipOffered && !tip.fresh)
observeTip("idle")
tip.send("start")
WCSession.default.reply?(["accepted": false, "error": "Start cancelled.", "state": snapshot("idle")])
drain()
assert(!tip.tipOffered && !tip.showDoubleTapTip, "Failed start does not qualify")
observeTip("finished")
assert(!tip.showDoubleTapTip, "Initial finished snapshot is not a completed observed session")
observeTip("countdown")
observeTip("finished")
assert(!tip.showDoubleTapTip, "Cancelled countdown is not a run")
observeTip("running", canStart: false)
assert(!tip.showDoubleTapTip)
observeTip("finished")
assert(tip.showDoubleTapTip, "Phone or watch operated zero-shot run qualifies")
let reopenedTip = WatchModel(defaults: tipDefaults)
reopenedTip.active = true
assert(!reopenedTip.showDoubleTapTip, "Persisted offer still requires fresh eligible results")
reopenedTip.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(reopenedTip.tipOffered && !reopenedTip.tipDismissed && reopenedTip.showDoubleTapTip, "Earned offer survives relaunch with fresh finished results")
reopenedTip.dismissDoubleTapTip()
assert(!reopenedTip.showDoubleTapTip)
let dismissedTip = WatchModel(defaults: tipDefaults)
dismissedTip.active = true
dismissedTip.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(!dismissedTip.showDoubleTapTip, "Dismissal survives relaunch")
// Help covering an active scene must block both gesture and direct commands.
for phase in ["idle", "countdown", "running", "finished"] {
    observeTip(phase)
    tip.helpPresented = true
    let count = WCSession.default.messages.count
    assert(!tip.canPerformPrimaryAction && !tip.showDoubleTapTip)
    tip.performPrimaryAction()
    tip.send("start")
    tip.send("stop")
    assert(WCSession.default.messages.count == count)
    tip.helpPresented = false
    assert(tip.canPerformPrimaryAction)
}
for reason in ["pending", "stale", "notReady", "countdown", "running"] {
    observeTip("finished")
    if reason == "pending" { tip.pending = "test" }
    if reason == "stale" { tip.fresh = false }
    if reason == "notReady" { tip.state["ready"] = false }
    if ["countdown", "running"].contains(reason) { observeTip(reason) }
    assert(!tip.showDoubleTapTip, "Hide the offer during \(reason)")
    tip.pending = nil
}
// Explicit phone reset/readiness changes cancel an uncompleted observation.
for interruption in ["idle", "notReady"] {
    let candidate = WatchModel(defaults: freshDefaults())
    candidate.active = true
    candidate.session(WCSession.default, didReceiveMessage: snapshot("running"))
    drain()
    var interrupted = snapshot("idle")
    interrupted["ready"] = interruption != "notReady"
    candidate.session(WCSession.default, didReceiveMessage: interrupted)
    drain()
    candidate.session(WCSession.default, didReceiveMessage: snapshot("finished"))
    drain()
    assert(!candidate.showDoubleTapTip && !candidate.tipOffered)
}
// A live run may finish on iPhone while the wrist is down.
let wristDefaults = freshDefaults()
let wrist = WatchModel(defaults: wristDefaults)
wrist.active = true
for _ in 0..<2 {
    wrist.session(WCSession.default, didReceiveMessage: snapshot("running"))
    drain()
    wrist.active = false
    wrist.session(WCSession.default, didReceiveMessage: snapshot("finished"))
    drain()
    let preWakeFinish = snapshot("finished")
    wrist.active = true
    wrist.session(WCSession.default, didReceiveMessage: preWakeFinish)
    drain()
    assert(!wrist.fresh && !wrist.showDoubleTapTip, "Pre-wake cache cannot show the tip or enable commands")
    wrist.send("sync")
    WCSession.default.reply?(["accepted": true, "state": snapshot("finished")])
    drain()
    assert(wrist.canStart && wrist.tipOffered && wrist.showDoubleTapTip,
           "Fresh wake completion must offer the tip after an observed run")
}
// Waking while still running can establish a new continuous observation sequence.
wrist.session(WCSession.default, didReceiveMessage: snapshot("running"))
drain()
wrist.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(wrist.showDoubleTapTip)
wrist.active = false
wrist.active = true
wrist.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(wrist.showDoubleTapTip, "Once earned, wrist lowering does not erase the current-process offer")
// A transport gap hides controls, but must not erase informational run history.
let gap = WatchModel(defaults: freshDefaults())
gap.active = true
let edgeRun = snapshot("running")
gap.session(WCSession.default, didReceiveMessage: edgeRun)
drain()
gap.fresh = false // Transport invalidated without a new phone observation.
gap.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(gap.showDoubleTapTip, "Fresh finished after a transport gap completes the observed run")
// WatchBridge masks every in-flight command (including STOP) as preparing/not-ready.
let stopTip = WatchModel(defaults: freshDefaults())
stopTip.active = true
stopTip.session(WCSession.default, didReceiveMessage: snapshot("running"))
drain()
stopTip.send("stop")
var preparing = snapshot("preparing")
preparing["ready"] = false
preparing["canStart"] = false
stopTip.session(WCSession.default, didReceiveMessage: preparing)
drain()
assert(!stopTip.showDoubleTapTip && !stopTip.canPerformPrimaryAction)
WCSession.default.reply?(["accepted": true, "state": snapshot("finished")])
drain()
assert(stopTip.showDoubleTapTip, "Bridge STOP preparing push must not erase the observed run")
// Dismissal lasts through scene changes, sync, Help and subsequent runs.
wrist.dismissDoubleTapTip()
wrist.active = false
wrist.active = true
wrist.send("sync")
WCSession.default.reply?(["state": snapshot("finished")])
drain()
wrist.helpPresented = true
wrist.helpPresented = false
for phase in ["running", "finished"] {
    wrist.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
}
assert(wrist.tipDismissed && !wrist.showDoubleTapTip)
let relaunched = WatchModel(defaults: wristDefaults)
assert(relaunched.tipOffered && relaunched.tipDismissed)
relaunched.active = true
relaunched.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(!relaunched.showDoubleTapTip)
for phase in ["running", "finished"] {
    relaunched.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
}
assert(!relaunched.showDoubleTapTip, "Dismissed tip stays dismissed after relaunch and new runs")
gap.helpPresented = true
assert(!gap.showDoubleTapTip)
gap.helpPresented = false
assert(gap.showDoubleTapTip, "Learn how does not dismiss the offer")
// A separate clean app-data domain models a new install, never a new build token.
let newInstall = WatchModel(defaults: freshDefaults())
assert(!newInstall.tipOffered && !newInstall.tipDismissed)
newInstall.active = true
newInstall.session(WCSession.default, didReceiveMessage: snapshot("finished"))
drain()
assert(!newInstall.showDoubleTapTip, "Clean installation cannot earn from initial finished")
for phase in ["running", "finished"] {
    newInstall.session(WCSession.default, didReceiveMessage: snapshot(phase))
    drain()
}
assert(newInstall.showDoubleTapTip, "New app data can earn onboarding independently")
print("Watch model recovery, primary control, modal and install-lifetime tip checks passed")
