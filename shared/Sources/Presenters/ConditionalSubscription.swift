import Foundation

/// Owns a source registration independently of the lifetime of any view. It follows the source's switch and its refresh interval: a
/// changed interval registers the source again at once, which also refreshes it, instead of waiting for the next launch.
@MainActor
final class ConditionalSubscription {
    private let defaultEnabled: Bool
    private let defaults: UserDefaults
    /// The source's switch, or nil for a source that always updates, such as weather.
    private let enableKey: String?
    private let intervalKey: String
    private let fallback: TimeInterval
    private let register: @MainActor (TimeInterval) -> Void
    private let remove: @MainActor () -> Void
    private let notifications: NotificationCenter
    private var observer: NSObjectProtocol?
    private var isRegistered = false
    private var registeredInterval: TimeInterval?

    var isEnabled: Bool {
        guard let enableKey = self.enableKey else {
            return true
        }
        return SourcePreferences.enabled(key: enableKey, default: self.defaultEnabled, defaults: self.defaults)
    }

    /// The stored interval in minutes, or the source's fallback while none is stored.
    private var interval: TimeInterval {
        let interval = self.defaults.integer(forKey: self.intervalKey)
        return (interval > 0) ? TimeInterval(interval) : self.fallback
    }

    init(
        defaults: UserDefaults, enableKey: String?, intervalKey: String, fallback: TimeInterval,
        notifications: NotificationCenter = .default, defaultEnabled: Bool = true,
        register: @escaping @MainActor (TimeInterval) -> Void, remove: @escaping @MainActor () -> Void
    ) {
        self.defaultEnabled = defaultEnabled
        self.defaults = defaults
        self.enableKey = enableKey
        self.intervalKey = intervalKey
        self.fallback = fallback
        self.notifications = notifications
        self.register = register
        self.remove = remove
        self.observer = notifications.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reconcile()
            }
        }
        self.reconcile()
    }

    private func reconcile() -> Void {
        if self.isEnabled == true {
            let interval = self.interval
            // Unrelated settings change on every refresh, so only a new switch state or a new interval registers.
            guard self.isRegistered == false || interval != self.registeredInterval else { return }
            self.isRegistered = true
            self.registeredInterval = interval
            self.register(interval)
        }
        else {
            guard self.isRegistered == true else { return }
            self.isRegistered = false
            self.registeredInterval = nil
            self.remove()
        }
    }

    isolated deinit {
        if let observer = self.observer {
            self.notifications.removeObserver(observer)
        }
        if self.isRegistered == true {
            self.remove()
        }
    }
}
