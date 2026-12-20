import ManorKit
import Observation
import SwiftUI

/// Notes on iPhone, read-only: the account's folders and pages through the shared `NotesService`. Drafts left by an
/// earlier version that could edit are still synced on launch and guarded at sign-out.
@MainActor
@Observable
final class NotesPhoneStore {
  let service: NotesService?
  private(set) var state = NotesState()
  private(set) var loaded = false
  var error: String?
  @ObservationIgnored private let gateway: Gateway

  init(gateway: Gateway) {
    self.gateway = gateway
    service = NotesPhoneRuntime.service(for: gateway)
    if service == nil { error = "Manor could not open Notes storage on this iPhone." }
  }

  func run() async {
    guard let service else { return }
    do {
      state = try await service.load()
      loaded = true
    } catch {
      self.error = error.localizedDescription
      loaded = true
    }
    _ = try? await service.syncDrafts()
    for await _ in gateway.changes(of: ["note_pages", "note_folders"]) {
      if let next = try? await service.loadIfChanged() { state = next }
    }
  }

  func reload() async {
    guard let service else { return }
    do { state = try await service.load(); error = nil } catch { self.error = error.localizedDescription }
  }

  func pages(scope: NotesScope, query: String) -> [NotePage] {
    NotesModel.pages(state.pages, scope: scope, query: query)
  }

  func page(_ id: String) -> NotePage? { state.pages.first { $0.id == id } }
}

/// One Notes service per account, shared by the store and the sign-out guard.
@MainActor
enum NotesPhoneRuntime {
  private static var store: NoteDraftStore?
  private static var services: [String: NotesService] = [:]

  static func service(for gateway: Gateway) -> NotesService? {
    if let existing = services[gateway.accountId], existing.transport === gateway { return existing }
    if store == nil, let url = try? NoteDraftStore.defaultLocation(environment: gateway.config.environment) {
      store = try? NoteDraftStore(path: url.path)
    }
    guard let store else { return nil }
    let service = NotesService(transport: gateway, store: store)
    services[gateway.accountId] = service
    return service
  }

  /// Sign-out waits for unsynced note drafts, and clears this phone's drafts afterwards.
  static func install(on session: ManorSession) {
    session.signOutGuards.append { [weak session] in
      guard let gateway = session?.gateway, let service = service(for: gateway) else { return nil }
      return await service.prepareSignOut()
    }
    session.signOutCleanups.append { accountId in
      try? await store?.clear(accountId: accountId)
      services[accountId] = nil
    }
  }
}
