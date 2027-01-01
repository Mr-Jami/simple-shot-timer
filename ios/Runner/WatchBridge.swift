// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import Flutter
import UIKit
import WatchConnectivity
import AVFoundation

final class WatchBridge: NSObject, WCSessionDelegate {
    private let channel: FlutterMethodChannel
    private let gate = WatchCommandGate()
    private var state: [String: Any] = ["phase": "idle", "ready": false]
    private var observed = 0.0
    private var revision = 0
    private var pendingID: String?
    private var pending: Bool { pendingID != nil }
    private var idleLease = WatchIdleLease()
    private var observers: [NSObjectProtocol] = []
    private var phoneActive: Bool {
        UIApplication.shared.applicationState == .active && UIApplication.shared.isProtectedDataAvailable
    }
    private var foreground: Bool {
        phoneActive && AVAudioSession.sharedInstance().recordPermission == .granted
    }
    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "cc.jami.simpleshottimer/watch", binaryMessenger: messenger)
        super.init()
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return result(nil) }
            switch call.method {
            case "ready":
                guard let id = call.arguments as? String else { return result(false) }
                result(self.pendingID == id && self.foreground)
            case "state":
                self.state = call.arguments as? [String: Any] ?? [:]
                self.observed = Date().timeIntervalSince1970
                self.publish()
                result(nil)
            default: result(FlutterMethodNotImplemented)
            }
        }
        for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification,
                     UIApplication.protectedDataWillBecomeUnavailableNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.publish(forceUnavailable: name != UIApplication.didBecomeActiveNotification)
            })
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    private func snapshot(forceUnavailable: Bool = false) -> [String: Any] {
        var value = state
        let screenReady = !forceUnavailable && (state["ready"] as? Bool == true) && !pending
        value["ready"] = screenReady && foreground
        // Only the phone requests access. Explain the next step without enabling remote commands.
        if screenReady && phoneActive {
            switch AVAudioSession.sharedInstance().recordPermission {
            case .undetermined: value["micHint"] = "watch.micFirst"
            case .denied: value["micHint"] = "watch.micDenied"
            default: break
            }
        }
        value["canStart"] = value["ready"] as? Bool == true && state["canStart"] as? Bool == true
        if pending { value["phase"] = "preparing" }
        value["revision"] = revision
        value["sent"] = Date().timeIntervalSince1970
        value["observed"] = observed
        return value
    }
    private func publish(forceUnavailable: Bool = false) {
        revision += 1
        let session = WCSession.default
        let ready = !forceUnavailable && foreground && session.isReachable && !pending &&
            state["ready"] as? Bool == true && ["idle", "finished"].contains(state["phase"] as? String ?? "")
        if let disabled = idleLease.update(ready: ready,
            current: UIApplication.shared.isIdleTimerDisabled,
            runAwake: state["runKeepAwake"] as? Bool == true) {
            UIApplication.shared.isIdleTimerDisabled = disabled
        }
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessage(snapshot(forceUnavailable: forceUnavailable), replyHandler: nil, errorHandler: { _ in })
    }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async {
            if let error = self.gate.reject(message, now: Date().timeIntervalSince1970, foreground: self.foreground) {
                replyHandler(["accepted": false, "error": error, "state": self.snapshot()]); return
            }
            let action = message["action"] as! String
            if action == "sync" {
                replyHandler(["accepted": true, "state": self.snapshot()]); return
            }
            guard !self.pending, self.state["ready"] as? Bool == true else {
                replyHandler(["accepted": false, "error": "watch.open", "state": self.snapshot()]); return
            }
            if action == "start" && self.state["canStart"] as? Bool != true {
                replyHandler(["accepted": false, "error": "watch.busy", "state": self.snapshot()]); return
            }
            // Use the original command's five-second budget, not a new one per hop.
            let id = message["id"] as! String
            let now = Date().timeIntervalSince1970
            let deadline = min(message["sent"] as! Double, now) + 5
            self.pendingID = id
            self.publish() // release the idle lease before the timer takes ownership

            func finish(_ response: Any?, timedOut: Bool) {
                guard self.pendingID == id else { return }
                self.pendingID = nil
                self.revision += 1
                var reply: [String: Any]
                if timedOut {
                    // An unanswered command may have taken effect. Wait for the
                    // next Flutter snapshot rather than replaying it or stopping a run.
                    self.state["ready"] = false
                    reply = ["accepted": false, "error": "watch.noReply"]
                } else {
                    reply = response as? [String: Any] ?? ["accepted": false, "error": "watch.unavailable"]
                }
                reply["state"] = self.snapshot()
                replyHandler(reply)
                self.publish()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, deadline - now)) {
                finish(nil, timedOut: true)
            }
            self.channel.invokeMethod("command", arguments: [
                "id": id, "action": action, "expires": Int(deadline * 1000)
            ]) { response in
                finish(response, timedOut: Date().timeIntervalSince1970 >= deadline)
            }
        }
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.publish() }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {
        DispatchQueue.main.async { self.publish(forceUnavailable: true) }
    }
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
