// Host-only transport stubs. Tests compile the actual WatchModel source.
import Foundation
protocol ObservableObject {}
@propertyWrapper struct Published<Value> {
    var wrappedValue: Value
}
enum WCSessionActivationState { case activated }
protocol WCSessionDelegate {}
final class WCSession {
    static let `default` = WCSession()
    var delegate: WCSessionDelegate?
    var activationState = WCSessionActivationState.activated
    var isReachable = true
    var reply: (([String: Any]) -> Void)?
    var failure: ((Error) -> Void)?
    var messages: [[String: Any]] = []
    func activate() {}
    func sendMessage(_ message: [String: Any], replyHandler: (([String: Any]) -> Void)?, errorHandler: ((Error) -> Void)?) {
        messages.append(message)
        reply = replyHandler
        failure = errorHandler
    }
}
final class WKInterfaceDevice {
    enum Haptic { case click }
    static func current() -> WKInterfaceDevice { WKInterfaceDevice() }
    func play(_ haptic: Haptic) {}
}
