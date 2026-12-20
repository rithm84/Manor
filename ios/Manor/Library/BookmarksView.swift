import ManorKit
import SwiftUI

/// Saved X bookmarks and captures as compact rows; tap to read, open the original from there.
struct BookmarksView: View {
  @Bindable var store: BookmarksStore

  var body: some View {
    List {
      if let notice = store.notice { Section { Text(notice).foregroundStyle(Palette.inkMuted) } }
      if !store.xEntries.isEmpty {
        Section("X bookmarks") { ForEach(store.xEntries) { row($0) } }
      }
      if !store.captures.isEmpty {
        Section("Captures") { ForEach(store.captures) { row($0) } }
      }
    }
    .listStyle(.insetGrouped)
    .overlay {
      switch store.load {
      case .loading: ProgressView()
      case .failed(let message): ContentUnavailableView("Couldn't load bookmarks", systemImage: "exclamationmark.triangle", description: Text(message))
      case .ready:
        if store.xEntries.isEmpty && store.captures.isEmpty {
          if store.searching { ContentUnavailableView.search(text: store.query) }
          else { ContentUnavailableView("No bookmarks yet", systemImage: "bookmark", description: Text("Connect X in Settings on your Mac to bring your bookmarks here.")) }
        }
      }
    }
    .searchable(text: $store.query, prompt: "Search bookmarks")
    .refreshable { await store.reload() }
  }

  private func row(_ entry: KnowledgeBase.Entry) -> some View {
    NavigationLink {
      BookmarkReader(entry: entry)
    } label: {
      VStack(alignment: .leading, spacing: 3) {
        if let author = entry.author, !author.isEmpty {
          Text(author).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
        }
        Text(entry.title ?? entry.summary ?? entry.url ?? "Untitled")
          .font(.subheadline)
          .foregroundStyle(entry.status == .failed ? Palette.inkMuted : Palette.inkBody)
          .lineLimit(3)
        HStack(spacing: Space.s2) {
          Text(entry.capturedAt.formatted(date: .abbreviated, time: .omitted))
          if entry.status == .pending { Text("Processing") }
          if entry.status == .failed { Text("Couldn't read") }
        }
        .font(.footnote).foregroundStyle(Palette.inkMuted)
      }
      .padding(.vertical, 2)
    }
  }
}

/// A bookmark's saved text, with a link out to the original.
private struct BookmarkReader: View {
  let entry: KnowledgeBase.Entry
  @Environment(AppContext.self) private var context

  /// A post's title is often just its opening words cut short; showing both would say the same thing twice.
  static func titleRepeatsBody(_ title: String, _ body: String?) -> Bool {
    guard let body else { return false }
    let stem = title.trimmingCharacters(in: CharacterSet(charactersIn: "…. ").union(.whitespacesAndNewlines))
    return !stem.isEmpty && body.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(stem)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s3) {
        if let author = entry.author { Text(author).font(.headline).foregroundStyle(Palette.ink) }
        if let title = entry.title, !Self.titleRepeatsBody(title, entry.contentMd ?? entry.summary) {
          Text(title).font(.display(.title3)).foregroundStyle(Palette.ink)
        }
        if let content = entry.contentMd ?? entry.summary {
          Text(LocalizedStringKey(content)).font(.body).foregroundStyle(Palette.inkBody).textSelection(.enabled)
        }
        if let error = entry.error { Text(error).font(.footnote).foregroundStyle(Palette.error) }
      }
      .padding(Space.s5)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if let link = entry.postUrl ?? entry.url, let url = URL(string: link) {
        ToolbarItem(placement: .topBarTrailing) {
          Button { context.openExternal(url) } label: { Image(systemName: "arrow.up.right.square") }
            .accessibilityLabel(entry.source == .xBookmark ? "Open in X" : "Open original")
        }
        ToolbarItem(placement: .topBarTrailing) {
          ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
        }
      }
    }
  }
}
