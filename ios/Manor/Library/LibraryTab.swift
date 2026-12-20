import ManorKit
import SwiftUI

/// Library: Notes and Bookmarks, the account's knowledge, behind one tab.
struct LibraryTab: View {
  @Environment(AppContext.self) private var context
  @AppStorage("phone.library.section") private var section = LibrarySection.notes
  @State private var notes: NotesPhoneStore?
  @State private var bookmarks = BookmarksStore()
  @State private var notePath: [String] = []

  var body: some View {
    NavigationStack(path: $notePath) {
      Group {
        switch section {
        case .notes:
          if let notes { NotesListView(store: notes, path: $notePath) } else { ProgressView() }
        case .bookmarks:
          BookmarksView(store: bookmarks)
        }
      }
      .navigationTitle(section.rawValue)
      .navigationBarTitleDisplayMode(.inline)
      .accountToolbar()
      .toolbar {
        ToolbarItem(placement: .principal) {
          Picker("Library", selection: $section) { ForEach(LibrarySection.allCases) { Text($0.rawValue).tag($0) } }
            .pickerStyle(.segmented)
            // Sized to its labels, so the glass groups beside it keep their gap on every iPhone width.
            .fixedSize()
        }
      }
    }
    .task {
      if notes == nil { notes = NotesPhoneStore(gateway: context.gateway) }
      await notes?.run()
    }
    .task { bookmarks.attach(context) }
  }
}

enum LibrarySection: String, CaseIterable, Identifiable {
  case notes = "Notes", bookmarks = "Bookmarks"
  var id: String { rawValue }
}

/// The notes list, read-only: search and a scope menu (all, favorites, recent, folders, archived, trash). Writing
/// happens on the Mac.
struct NotesListView: View {
  let store: NotesPhoneStore
  @State private var query = ""
  @State private var scope = NotesScope.all
  @Binding var path: [String]

  var body: some View {
    let pages = store.pages(scope: scope, query: query)
    List {
      if let error = store.error { Section { Text(error).foregroundStyle(Palette.error) } }
      // Which notes show sits above the list rather than in the navigation bar, which has no room beside the
      // Notes and Bookmarks switch.
      scopeMenu.listRowSeparator(.hidden)
      // In the list, under the scope menu, so an empty scope never hides the way back to the others.
      if store.loaded, pages.isEmpty {
        Group {
          if query.isEmpty { ContentUnavailableView("No notes here", systemImage: "note.text", description: Text("Notes you write on your Mac show up here.")) }
          else { ContentUnavailableView.search(text: query) }
        }
        .listRowSeparator(.hidden)
      }
      ForEach(pages) { page in
        NavigationLink(value: page.id) {
          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: Space.s1) {
              if page.favorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Palette.gold) }
              Text(page.title.isEmpty ? "Untitled" : page.title)
                .font(.body.weight(.medium))
                .foregroundStyle(page.title.isEmpty ? Palette.inkMuted : Palette.ink)
                .lineLimit(1)
            }
            let preview = NotesModel.searchableText(page).replacingOccurrences(of: "\n", with: " ")
            if !preview.isEmpty {
              Text(preview).font(.subheadline).foregroundStyle(Palette.inkMuted).lineLimit(2)
            }
            Text(relativeDate(page.updatedAt)).font(.footnote).foregroundStyle(Palette.inkMuted)
          }
          .padding(.vertical, 2)
        }
      }
    }
    .listStyle(.plain)
    .searchable(text: $query, prompt: "Search notes")
    .refreshable { await store.reload() }
    .navigationDestination(for: String.self) { id in NoteReaderView(store: store, noteId: id) }
  }

  private var scopeLabel: String {
    if case .folder(let id) = scope { return store.state.folders.first { $0.id == id }?.name ?? scope.label }
    return scope.label
  }

  private var scopeMenu: some View {
    Menu {
      Picker("Show", selection: $scope) {
        ForEach(NotesScope.views, id: \.self) { Text($0.label).tag($0) }
      }
      if !store.state.folders.isEmpty {
        Section("Folders") {
          Picker("Folder", selection: $scope) {
            ForEach(store.state.folders) { Text($0.name).tag(NotesScope.folder($0.id)) }
          }
        }
      }
    } label: {
      HStack(spacing: 4) {
        Text(scopeLabel).font(.subheadline.weight(.semibold))
        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
      }
      .foregroundStyle(Palette.primary)
    }
    .accessibilityLabel("Show, \(scopeLabel)")
  }

  private func relativeDate(_ timestamp: String) -> String {
    guard let date = NotesModel.date(timestamp) else { return "" }
    return date.formatted(.relative(presentation: .named))
  }
}
