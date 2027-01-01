// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import SwiftUI
import WatchConnectivity
import WatchKit

// Use the watch's language even before the phone is reachable. Cache once per launch.
private enum WatchStrings {
    static let english = load("en") ?? [:]
    static let localized: [String: String] = {
        for tag in Locale.preferredLanguages {
            guard let code = Locale(identifier: tag).language.languageCode?.identifier else { continue }
            if code == "en" { return english }
            if let strings = load(code) { return strings }
        }
        return english
    }()

    private static func load(_ language: String) -> [String: String]? {
        guard let url = Bundle.main.url(forResource: language, withExtension: "json", subdirectory: "i18n"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }
}

private func tr(_ key: String, _ value: String? = nil) -> String {
    let text = WatchStrings.localized[key] ?? WatchStrings.english[key]
        ?? WatchStrings.localized["watch.rejected"] ?? WatchStrings.english["watch.rejected"] ?? "—"
    guard let value else { return text }
    return text.replacingOccurrences(of: "{value}", with: value)
}

@main
struct ShotTimerWatchApp: App {
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            WatchTimerView(model: model)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    model.active = phase == .active
                    if phase == .active { model.send("sync") }
                }
        }
    }
}

final class WatchModel: NSObject, ObservableObject, WCSessionDelegate {
    @Published var state: [String: Any] = [:]
    @Published var error = ""
    private var transportError = true
    @Published var pending: String?
    @Published private(set) var pendingAction: String?
    @Published var showRetry = false
    @Published var helpPresented = false
    private var connectingSince = Date()
    var connecting: Bool { active && !fresh && !showRetry }
    func updateConnection(now: Date = Date()) {
        guard active else { showRetry = false; return }
        if fresh && now.timeIntervalSince(received) >= 3 {
            fresh = false
            connectingSince = received
        }
        showRetry = !fresh && now.timeIntervalSince(connectingSince) >= 3
    }
    @Published var fresh = false
    var active = false { didSet {
        if active != oldValue { invalidateFreshness() }
    } }
    private var validAfter = 0.0
    private func invalidateFreshness() {
        fresh = false
        connectingSince = Date()
        showRetry = false
        validAfter = connectingSince.timeIntervalSince1970
    }
    private var received = Date.distantPast
    private var latestSent = 0.0
    private var ticker: Timer?
    var phase: String { state["phase"] as? String ?? "idle" }
    var primaryAction: String { ["countdown", "running"].contains(phase) ? "stop" : "start" }
    var canPerformPrimaryAction: Bool { primaryAction == "stop" ? canStop : canStart }
    func performPrimaryAction() {
        guard canPerformPrimaryAction else { return }
        send(primaryAction)
    }
    var status: String {
        switch pendingAction {
        case "start": return "watch.starting"
        case "stop": return "watch.stopping"
        case "sync": return connecting ? "watch.connecting" : (showRetry ? "watch.connection" : "watch.refreshing")
        default: break
        }
        if connecting { return "watch.connecting" }
        guard fresh && WCSession.default.isReachable else { return "watch.connection" }
        guard state["ready"] as? Bool == true else {
            return state["micHint"] as? String ?? "watch.open"
        }
        switch phase {
        case "countdown": return "watch.standby"
        case "running": return "watch.listening"
        case "finished": return "watch.finished"
        default: return "watch.ready"
        }
    }
    var canStop: Bool {
        !helpPresented && active && fresh && WCSession.default.isReachable && pending == nil
            && state["ready"] as? Bool == true && ["countdown", "running"].contains(phase)
    }
    var canStart: Bool {
        WatchDisplay.canStart(phase: phase,
                              ready: state["ready"] as? Bool == true && state["canStart"] as? Bool == true,
                              fresh: !helpPresented && active && fresh && WCSession.default.isReachable, pending: pending != nil)
    }
    // Onboarding lasts for the app data lifetime, across launches and upgrades.
    private let defaults: UserDefaults
    private static let tipOfferedKey = "doubleTapTipOffered"
    private static let tipDismissedKey = "doubleTapTipDismissed"
    @Published private(set) var tipOffered = false
    @Published private(set) var tipDismissed = false
    private var observedRunning = false
    private var completedObservedRun = false
    var showDoubleTapTip: Bool {
        tipOffered && !tipDismissed && phase == "finished" && canStart
    }
    func dismissDoubleTapTip() {
        tipDismissed = true
        defaults.set(true, forKey: Self.tipDismissedKey)
    }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
        tipOffered = defaults.bool(forKey: Self.tipOfferedKey)
        tipDismissed = defaults.bool(forKey: Self.tipDismissedKey)
        WCSession.default.delegate = self
        WCSession.default.activate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.updateConnection()
        }
    }
    // Older phone builds may still reply with the previous readiness wording.
    // These are contextual instructions, unlike a failed start/save operation.
    private func reconcileReadinessError() {
        guard error == "watch.open" else { return }
        // The current status already explains whether to open the phone or allow the mic.
        if fresh && WCSession.default.isReachable { error = "" }
    }
    private func apply(_ value: [String: Any]) {
        guard active, WCSession.default.isReachable,
              let sent = value["sent"] as? Double, sent > latestSent, sent >= validAfter,
              let observed = value["observed"] as? Double, observed >= validAfter,
              abs(Date().timeIntervalSince1970 - observed) < 3,
              abs(Date().timeIntervalSince1970 - sent) < 3 else { return }
        latestSent = sent
        state = value
        received = Date(timeIntervalSince1970: observed)
        fresh = true
        showRetry = false
        if transportError { error = ""; transportError = false }
        reconcileReadinessError()
        // Informational run history survives wrist sleep and transport gaps.
        // Both observations must still pass the freshness guards above; this
        // never enables commands or infers a run from an initial finished cache.
        if phase == "preparing" && pendingAction == "stop" {
            // WatchBridge masks the running/finished phase during STOP teardown.
            // Preserve tip history only; readiness still blocks every command.
        } else if state["ready"] as? Bool != true {
            observedRunning = false
            completedObservedRun = false
        } else if phase == "running" {
            observedRunning = true
        } else if phase == "finished" {
            completedObservedRun = completedObservedRun || observedRunning
            observedRunning = false
        } else {
            observedRunning = false
            completedObservedRun = false
        }
        if completedObservedRun && phase == "finished" && canStart && !tipDismissed && !tipOffered {
            tipOffered = true
            defaults.set(true, forKey: Self.tipOfferedKey)
        }
    }
    func send(_ action: String) {
        guard active, pending == nil else { return }
        if action == "start" && !canStart { return }
        if action == "stop" && !canStop { return }
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else {
            transportError = true
            fresh = false; error = ""; return
        }
        let id = UUID().uuidString
        pending = id
        pendingAction = action
        error = ""
        transportError = false
        let message: [String: Any] = ["id": id, "action": action, "sent": Date().timeIntervalSince1970]
        WCSession.default.sendMessage(message, replyHandler: { reply in
            DispatchQueue.main.async {
                guard self.pending == id else { return }
                self.pending = nil; self.pendingAction = nil
                if let state = reply["state"] as? [String: Any] { self.apply(state) }
                if reply["accepted"] as? Bool == true {
                    if action == "start" { WKInterfaceDevice.current().play(.click) }
                } else {
                    self.error = reply["error"] as? String ?? "watch.rejected"
                    self.transportError = self.error == "watch.noReply"
                    self.reconcileReadinessError()
                }
            }
        }, errorHandler: { _ in
            DispatchQueue.main.async {
                guard self.pending == id else { return }
                self.pending = nil; self.pendingAction = nil
                if self.fresh { self.invalidateFreshness() }
                self.transportError = true
                self.error = "watch.noReply"
            }
        })
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            guard self.pending == id else { return }
            self.pending = nil; self.pendingAction = nil
            if self.fresh { self.invalidateFreshness() }
            self.transportError = true
            self.error = "watch.noReply"
        }
    }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { self.apply(message) }
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.send("sync") }
    }
    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.invalidateFreshness()
            if session.isReachable && self.active { self.send("sync") }
        }
    }
    var resultsAreStale: Bool {
        (state["count"] as? Int ?? 0) > 0 && !fresh
    }
    var resultLines: [String] {
        let count = max(0, state["count"] as? Int ?? 0)
        var lines = [tr("watch.shots", String(count))]
        for (key, label) in [("first", "watch.first"), ("total", "watch.total")] {
            let value = count > 0 ? metric(key) : nil
            lines.append(tr(label, value ?? "—"))
        }
        if count > 1, let split = metric("split") { lines.append(tr("watch.split", split)) }
        return lines
    }
    private func metric(_ key: String) -> String? {
        guard let ms = state[key] as? Int, ms >= 0 else { return nil }
        return String(format: "%.2f", Double(ms) / 1000)
    }
}

struct WatchTimerView: View {
    @ObservedObject var model: WatchModel
    @State private var helpAtDoubleTap = false
    @ScaledMetric(relativeTo: .title2) private var statusHeight: CGFloat = 36
    private var isContextualStatus: Bool {
        ["watch.connection", "watch.open", "watch.micFirst", "watch.micDenied"].contains(model.status)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    if model.pending != nil || model.connecting {
                        ProgressView().controlSize(.small)
                            .frame(width: 16, height: 16)
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                    Group {
                        if model.status == "watch.standby" {
                            Text(tr(model.status))
                                .font(.title2.weight(.bold))
                                .foregroundStyle(Color(red: 1, green: 0.75, blue: 0))
                        } else {
                            Text(tr(model.status))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(["watch.ready", "watch.finished"].contains(model.status)
                                                 ? Color.white.opacity(0.7) : Color.white)
                        }
                    }
                    .lineLimit(isContextualStatus ? nil : 1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(minHeight: statusHeight, alignment: .top)
                .accessibilityAddTraits(.isHeader)
                Button { model.performPrimaryAction() } label: {
                    Label(tr(model.primaryAction == "stop" ? "watch.stop" : "watch.start"),
                          systemImage: model.primaryAction == "stop" ? "stop.fill" : "play.fill")
                        .font(.system(size: 28, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 70)
                        .foregroundStyle(model.primaryAction == "stop" ? Color.white : Color.black)
                        .background(model.primaryAction == "stop" ? Color.red : Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!model.canPerformPrimaryAction)
                .handGestureShortcut(.primaryAction)
                if model.resultsAreStale {
                    Text(tr("watch.stale")).foregroundStyle(.orange).font(.caption)
                }
                ForEach(model.resultLines, id: \.self) { Text($0) }
                if model.showDoubleTapTip {
                    VStack(alignment: .center, spacing: 6) {
                        Text(tr("watch.tip")).font(.headline)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .multilineTextAlignment(.center)
                        Text(tr("watch.tipBody"))
                            .font(.caption)
                        Button(tr("watch.gotIt")) { model.dismissDoubleTapTip() }
                        Button(tr("watch.learn")) {
                            helpAtDoubleTap = true
                            model.helpPresented = true
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                }
                Button {
                    helpAtDoubleTap = false
                    model.helpPresented = true
                } label: {
                    Label(tr("watch.help"), systemImage: "info.circle").font(.caption)
                }.buttonStyle(.plain).padding(.top, 16).padding(.bottom, 8)
                if !model.error.isEmpty { Text(tr(model.error)).font(.caption).foregroundStyle(.orange) }
                if let error = model.state["error"] as? String, !error.isEmpty,
                   !(error == "mic.refused" && model.status == "watch.micDenied") {
                    Text(tr("watch.phone", tr(error))).font(.caption).foregroundStyle(.orange)
                }
                if model.showRetry {
                    Button(tr("watch.retry")) { model.send("sync") }.disabled(model.pending != nil)
                }
            }.monospacedDigit()
        }
        .sheet(isPresented: $model.helpPresented) {
            WatchHelpView(atDoubleTap: helpAtDoubleTap)
        }
    }
}

struct WatchHelpView: View {
    let atDoubleTap: Bool
    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("watch.using")).font(.headline)
                    Text(tr("watch.controls"))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("watch.gesture")).font(.headline)
                        Text(tr("watch.gestureBody"))
                        Text(tr("watch.settings"))
                    }.id("doubleTap")
                    Text(tr("watch.keep")).font(.headline)
                    Text(tr("watch.keepBody"))
                    Text(tr("watch.listen")).font(.headline)
                    Text(tr("watch.listenBody"))
                }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            }
            .onAppear {
                if atDoubleTap { reader.scrollTo("doubleTap", anchor: .top) }
            }
        }
    }
}
