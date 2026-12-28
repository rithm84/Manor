import AppKit

/// Owns Alfred's runtime while enabled and the menu bar countdown for the lifetime of Manor.
@MainActor
public final class AlfredHost {
    public static let shared = AlfredHost()

    /// What the menu bar item and the overlay ask Manor to do.
    public struct Actions {
        /// "Manor" or "Manor Staging": the name the menu uses.
        public var appName: String
        /// Bring Manor's window back (and its Dock icon, if Manor was hidden by a Dock quit).
        public var openManor: () -> Void
        /// Show Settings ▸ Alfred in Manor's window.
        public var openSettings: () -> Void
        /// Quit Manor for real, Alfred included.
        public var quitManor: () -> Void
        /// Offered each hotkey first; returns true when Manor handled it in its own window (in-app Alfred), so the
        /// overlay stays put.
        public var handleInApp: (HotkeyAction) -> Bool

        public init(appName: String, openManor: @escaping () -> Void, openSettings: @escaping () -> Void, quitManor: @escaping () -> Void,
                    handleInApp: @escaping (HotkeyAction) -> Bool = { _ in false }) {
            self.appName = appName
            self.openManor = openManor
            self.openSettings = openSettings
            self.quitManor = quitManor
            self.handleInApp = handleInApp
        }
    }

    /// Non-secret preferences (mode, screenshots, microphone, interview context). Available before `start`.
    public let preferences = Preferences()
    /// Personal context documents used by every answer.
    public let knowledge = KnowledgeStore()

    private var state: AlfredState?
    private var overlay: OverlayController?
    private var hotkeys: HotkeyCenter?
    private var statusMenu: StatusMenu?

    /// The app supplies the same formatted countdown that it shows in the sidebar.
    public var pomodoroCountdown: String? {
        didSet {
            if pomodoroCountdown != oldValue { statusMenu?.refresh() }
        }
    }
    private var settingsModel: AlfredSettingsModel?
    private var actions: Actions?

    private init() {}

    public var isStarted: Bool { state != nil }

    /// The host app's signed-in account: a way to read its current access token (refreshed as needed), or nil when
    /// signed out. Alfred reaches its models through Manor's proxy with it, so there are no provider keys in the app.
    public func setAccount(token: (@Sendable () async throws -> String)?) {
        let changed = (HostedEndpoint.token == nil) != (token == nil)
        HostedEndpoint.token = token
        guard changed else { return }
        state?.reloadConfig()
        settingsModel?.refreshConfig()
    }

    /// General or Prep. Setting it takes effect at once: Prep starts listening, General stops it.
    public var mode: AlfredMode {
        get { preferences.alfredMode }
        set { preferences.alfredMode = newValue }
    }

    /// Prep mode keeps Alfred (and its menu bar item) running when Manor is quit from the Dock or with ⌘Q.
    public var keepsRunningWhenManorQuits: Bool { isStarted && mode == .interview }

    /// Model for Settings ▸ Alfred. Usable before `start` (keys, permissions, and preferences don't need the overlay).
    public var settings: AlfredSettingsModel {
        if let settingsModel { return settingsModel }
        let model = AlfredSettingsModel(host: self)
        settingsModel = model
        return model
    }

    /// The timer can use the menu bar even when the assistant is off.
    public func configure(_ actions: Actions) {
        self.actions = actions
        statusMenu = StatusMenu(actions: { [weak self] in self?.actions },
                                countdown: { [weak self] in self?.pomodoroCountdown })
    }

    public func start() {
        guard state == nil else { return }
        let state = AlfredState(prefs: preferences, knowledge: knowledge)
        self.state = state
        state.openSettings = { [weak self] in self?.actions?.openSettings() }
        state.openManor = { [weak self] in self?.actions?.openManor() }
        overlay = OverlayController(state: state)
        let hotkeys = HotkeyCenter { [weak self, weak state] action in
            if self?.actions?.handleInApp(action) == true { return }
            state?.handle(action)
        }
        hotkeys.register(HotkeyAction.actions(for: mode))
        self.hotkeys = hotkeys
        statusMenu?.attach(state)
        state.onModeChange = { [weak self] mode in
            self?.hotkeys?.register(HotkeyAction.actions(for: mode))
            self?.statusMenu?.refresh()
        }
        settingsModel?.attach(state)
        state.bootstrap()
        Log.app.info("Alfred started in \(self.mode.rawValue, privacy: .public) mode")

        let env = ProcessInfo.processInfo.environment
        if let path = env["ALFRED_SNAPSHOT"] {
            // Debug: render the overlay to a PNG for UI review without Screen Recording permission.
            if env["ALFRED_SNAPSHOT_STATE"] == "flush" { state.collapseCard() }
            let delay = env["ALFRED_SNAPSHOT_DELAY"].flatMap(Double.init) ?? 1.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.overlay?.snapshot(to: URL(fileURLWithPath: path))
            }
        }
    }

    /// Stop on disable or termination. A later start creates a fresh session.
    public func stop() {
        guard let state else { return }
        hotkeys?.unregisterAll()
        hotkeys = nil
        overlay?.stop()
        overlay = nil
        statusMenu?.attach(nil)
        settingsModel?.attach(nil)
        state.shutdown()
        self.state = nil
    }

    /// Hotkeys that failed to register (another app owns them), for Settings.
    public var unavailableShortcuts: [HotkeyAction] { hotkeys?.failed ?? [] }

    var currentState: AlfredState? { state }
}
