import Foundation

/// Everything a remote can tell the app. Sources always deliver these on
/// the main thread.
enum RemoteInputEvent {
    /// The button interface showed up. `exclusive` is true when the app owns
    /// the buttons and macOS no longer reacts to them on its own.
    case connected(exclusive: Bool)
    case disconnected
    case button(RemoteButton, pressed: Bool)
    case touchAvailable(Bool)
    case touch(TouchFrame)
    case touchEnded
}

/// One way of reading the remote. The app talks to this protocol only, so a
/// source can be swapped without touching gesture or event code.
protocol RemoteInputSource: AnyObject {
    var onEvent: ((RemoteInputEvent) -> Void)? { get set }
    func start()
    func stop()
}
