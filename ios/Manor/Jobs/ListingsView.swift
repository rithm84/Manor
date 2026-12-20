import ManorKit
import SwiftUI

/// Job listings, searchable, with one tap to add a listing to the pipeline.
struct ListingsView: View {
  @Bindable var store: JobsStore
  @Environment(AppContext.self) private var context

  var body: some View {
    List {
      if let error = store.feedError ?? store.addError {
        Section { Text(error).foregroundStyle(Palette.error) }
      }
      ForEach(store.visibleListings, id: \.id) { listing in
        HStack(alignment: .top, spacing: Space.s3) {
          VStack(alignment: .leading, spacing: 3) {
            Text(listing.company).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
            Text(listing.role).font(.subheadline).foregroundStyle(Palette.inkBody).lineLimit(2)
            HStack(spacing: Space.s2) {
              if !listing.locations.isEmpty { Text(listing.locations).lineLimit(1) }
              if !listing.posted.isEmpty { Text(HabitDates.dayLabel(listing.posted, today: context.today)).tabular() }
            }
            .font(.footnote).foregroundStyle(Palette.inkMuted)
          }
          Spacer(minLength: 0)
          if store.isAdded(listing) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success).accessibilityLabel("In your pipeline")
          } else {
            Button { Task { await store.addListing(listing) } } label: {
              if store.addingListingId == listing.id { ProgressView() } else { Image(systemName: "plus.circle") }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add to pipeline")
          }
        }
        .contentShape(Rectangle())
        .onTapGesture { if let url = URL(string: listing.url) { context.openExternal(url) } }
      }
    }
    .listStyle(.plain)
    .overlay {
      if store.feedLoading && store.visibleListings.isEmpty { ProgressView() }
      else if !store.feedLoading && store.visibleListings.isEmpty {
        if store.browseQuery.isEmpty { ContentUnavailableView("No listings", systemImage: "briefcase") }
        else { ContentUnavailableView.search(text: store.browseQuery) }
      }
    }
    .searchable(text: $store.browseQuery, prompt: "Search companies and roles")
    .refreshable { await store.reloadFeed() }
    .navigationTitle("Listings")
    .navigationBarTitleDisplayMode(.large)
    .onAppear { store.loadFeedIfNeeded() }
  }
}
