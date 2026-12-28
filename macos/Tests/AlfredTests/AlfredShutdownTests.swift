import XCTest
@testable import Alfred

final class AlfredShutdownTests: XCTestCase {
    @MainActor
    func testShutdownCancelsPendingListeningAndDetachesModeChanges() async throws {
        let suite = "alfred.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = Preferences(defaults: defaults)
        prefs.alfredMode = .interview
        prefs.saveSessions = false
        let state = AlfredState(prefs: prefs, knowledge: KnowledgeStore())
        state.onModeChange = { _ in XCTFail("A stopped session must not register shortcuts") }
        state.startListening()
        state.shutdown()
        prefs.alfredMode = .general
        await Task.yield()
        XCTAssertEqual(state.listener.status, .off)
        XCTAssertNil(state.listener.onTurnEvent)
        XCTAssertNil(state.transcript.onFinalized)
    }
}
