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
    private var pending = false
    private var idleLease = WatchIdleLease()
    private var observers: [NSObjectProtocol] = []
    private var foreground: Bool {
        UIApplication.shared.applicationState == .active &&
        UIApplication.shared.isProtectedDataAvailable &&
        AVAudioSession.sharedInstance().recordPermission == .granted
    }
    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "cc.jami.simpleshottimer/watch", binaryMessenger: messenger)
        super.init()
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return result(nil) }
            switch call.method {
            case "ready": result(self.foreground)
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
        value["ready"] = !forceUnavailable && foreground && (state["ready"] as? Bool == true) && !pending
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
                replyHandler(["accepted": false, "error": "Open Shot Timer app on iPhone.", "state": self.snapshot()]); return
            }
            if action == "start" && self.state["canStart"] as? Bool != true {
                replyHandler(["accepted": false, "error": "Timer busy. Wait for readiness.", "state": self.snapshot()]); return
            }
            self.pending = true
            self.publish() // release the idle lease before the timer takes ownership
            self.channel.invokeMethod("command", arguments: [
                "action": action, "expires": Int((min(message["sent"] as! Double, Date().timeIntervalSince1970) + 5) * 1000)
            ]) { response in
                self.pending = false
                self.revision += 1
                var reply = response as? [String: Any] ?? ["accepted": false, "error": "Phone timer unavailable."]
                reply["state"] = self.snapshot()
                replyHandler(reply)
                self.publish()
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