import ManorKit
import Observation
import SwiftUI

/// Notes on iPhone: the account's folders and pages through the shared `NotesService`, which protects every draft on
/// the phone before it syncs and merges edits made elsewhere, exactly as on the Mac.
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

  /// A new, empty note at the top of the list; returns its id.
  func create(in folderId: String?) async -> String? {
    guard let service else { return nil }
    do {
      let created = try await service.createPage(title: "", folderId: folderId, parentPageId: nil,
                                                 blocks: NoteDocumentCoding.json(from: [NoteSchema.paragraph()]))
      state = created.state
      return created.id
    } catch {
      self.error = error.localizedDescription
      return nil
    }
  }

  func setFavorite(_ page: NotePage, _ favorite: Bool) async {
    guard let service else { return }
    do { state = try await service.setFavorite(id: page.id, favorite: favorite) } catch { self.error = error.localizedDescription }
  }

  func trash(_ page: NotePage, toasts: ToastCenter) async {
    guard let service else { return }
    do {
      state = try await service.trashPages([page.id])
      toasts.showUndoable("Note moved to Trash", undoName: "Move to Trash") { [weak self] in
        Task {
          guard let self, let service = self.service else { return }
          if let restored = try? await service.restorePages([page.id]) { self.state = restored }
        }
      }
    } catch {
      self.error = error.localizedDescription
    }
  }

  /// Protects the draft on the phone, then sends it. A failed send keeps the draft protected for the next try.
  func save(id: String, title: String, blocks: [NoteBlock]) async {
    guard let service else { return }
    let content = NoteContent(id: id, title: title, blocks: NoteDocumentCoding.json(from: blocks))
    do {
      try await service.protectDraft(content)
      let page = try await service.updatePage(content)
      if let index = state.pages.firstIndex(where: { $0.id == page.id }) { state.pages[index] = page }
      error = nil
    } catch {
      self.error = error.localizedDescription
    }
  }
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
