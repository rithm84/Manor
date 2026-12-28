import AppKit
import Combine

/// One menu bar item switches between the Manor mark and a running Pomodoro countdown.
/// The listening indicator and the menu remain available in either state.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private var state: AlfredState?
    private let actions: () -> AlfredHost.Actions?
    private let countdown: () -> String?
    private let item: NSStatusItem
    private var listeningChanges: AnyCancellable?

    init(actions: @escaping () -> AlfredHost.Actions?, countdown: @escaping () -> String?) {
        self.countdown = countdown
        self.actions = actions
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.behavior = []
        item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .medium)
        refresh()
    }

    func attach(_ state: AlfredState?) {
        item.menu?.removeAllItems()
        self.state = state
        refresh()
        // Only the listening flag changes the glyph; the 20 Hz meters never touch the menu bar.
        listeningChanges = state?.listener.$status
            .map { status -> Bool in status == .live || status == .starting || { if case .degraded = status { return true } else { return false } }() }
            .removeDuplicates()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
    }

    func refresh() {
        item.isVisible = state != nil || countdown() != nil
        let listening = state?.listener.isActive == true
        guard let button = item.button else { return }
        let name = actions()?.appName ?? "Manor"
        let label = state == nil ? name : listening ? "Alfred is listening" : "Alfred, part of \(name)"
        if let time = countdown() {
            button.image = nil
            button.imagePosition = .noImage
            button.title = listening ? "\(time) •" : time
            button.toolTip = "Pomodoro, \(time) remaining. \(label)"
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
            button.image = MenuBarIcon.make(listening: listening)
            button.toolTip = label
        }
        button.setAccessibilityLabel(button.toolTip)
    }

    nonisolated func menuNeedsUpdate(_ menu: NSMenu) {
        MainActor.assumeIsolated { rebuild(menu) }
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let name = actions()?.appName ?? "Manor"
        if let state {
            addAssistantItems(menu, state: state)
            menu.addItem(.separator())
        }
        add(menu, "Open \(name)", nil) { [actions] in actions()?.openManor() }
        add(menu, "Quit \(name)", nil) { [actions] in actions()?.quitManor() }
    }

    private func addAssistantItems(_ menu: NSMenu, state: AlfredState) {
        let interview = state.mode == .interview

        let header = NSMenuItem(title: "Alfred: \(state.mode.title)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        add(menu, state.isCardOpen ? "Hide Alfred" : "Ask Alfred", .toggleOverlay) { [state] in state.toggleOverlay() }
        add(menu, "Answer Now", .assist) { [state] in state.assist(forceScreen: state.mode == .general) }
        if interview {
            let listening = state.listener.isActive || state.listener.status == .starting
            add(menu, listening ? "Stop Listening" : "Start Listening", .toggleListening) { [state] in state.toggleListening() }
            add(menu, state.prefs.captureMic ? "Mute Microphone" : "Unmute Microphone", .toggleMic) { [state] in state.toggleMic() }
        }
        add(menu, "New Session", .newSession) { [state] in state.newSession() }
        menu.addItem(.separator())

        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        let modes = NSMenu()
        for mode in AlfredMode.allCases {
            let entry = ClosureMenuItem(title: mode.title) { [state] in state.prefs.alfredMode = mode }
            entry.state = mode == state.mode ? .on : .off
            modes.addItem(entry)
        }
        modeItem.submenu = modes
        menu.addItem(modeItem)
        add(menu, "Alfred Settings…", .settings) { [actions] in actions()?.openSettings() }
    }

    /// A menu row; ⌃⌥ shortcuts show as native key equivalents on the right.
    private func add(_ menu: NSMenu, _ title: String, _ action: HotkeyAction?, _ handler: @escaping () -> Void) {
        let entry = ClosureMenuItem(title: title, handler: handler)
        if let action, let key = action.menuKeyEquivalent {
            entry.keyEquivalent = key
            entry.keyEquivalentModifierMask = [.control, .option]
        }
        menu.addItem(entry)
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) {
        handler = {}
        super.init(coder: coder)
    }
    @objc private func fire() { handler() }
}

extension HotkeyAction {
    /// The character AppKit draws for this shortcut in a menu.
    var menuKeyEquivalent: String? {
        switch self {
        case .assist: " "
        case .scrollUp, .scrollDown, .previousChat, .nextChat: nil
        default: keyGlyph.lowercased()
        }
    }
}
