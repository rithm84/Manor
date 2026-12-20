import ManorKit
import SwiftUI

/// Every task in one compact list, the iPhone's take on the Mac's Master view: search, a status filter, and
/// grouping by context or due date.
struct AllTasksView: View {
  let model: HomePhoneModel
  @Binding var sheet: TaskSheet?
  @State private var query = ""
  @AppStorage("phone.all.filter") private var filter = Filter.open
  @AppStorage("phone.all.grouping") private var grouping = Grouping.context

  enum Filter: String, CaseIterable, Identifiable {
    case open = "Open", done = "Done", all = "All"
    var id: String { rawValue }
  }

  enum Grouping: String, CaseIterable, Identifiable {
    case context = "Context", due = "Due date"
    var id: String { rawValue }
  }

  private var tasks: [TaskItem] {
    model.store.tasks
      .filter { task in
        switch filter {
        case .open: return task.status != .done
        case .done: return task.status == .done
        case .all: return true
        }
      }
      .filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.context.localizedCaseInsensitiveContains(query) }
      .sorted { ($0.due, $0.dueTime ?? "99:99", $0.title) < ($1.due, $1.dueTime ?? "99:99", $1.title) }
  }

  private var groups: [(title: String, tasks: [TaskItem])] {
    switch grouping {
    case .context:
      let byContext = Dictionary(grouping: tasks, by: \.context)
      return byContext.keys.sorted { $0.localizedCompare($1) == .orderedAscending }.map { ($0, byContext[$0] ?? []) }
    case .due:
      let byDue = Dictionary(grouping: tasks, by: \.due)
      return byDue.keys.sorted().map { (TaskDates.longDayLabel($0), byDue[$0] ?? []) }
    }
  }

  var body: some View {
    List {
      ForEach(groups, id: \.title) { group in
        Section {
          ForEach(group.tasks) { task in
            TaskRow(task: task, model: model, bucket: nil)
              .contentShape(Rectangle())
              .onTapGesture { sheet = .edit(task) }
          }
        } header: {
          HStack {
            if grouping == .context { ContextPill(name: group.title, contexts: model.store.contexts) }
            else { Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).textCase(nil) }
            Text("\(group.tasks.count)").font(.subheadline).foregroundStyle(Palette.inkMuted).tabular()
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .overlay {
      if tasks.isEmpty {
        if query.isEmpty {
          ContentUnavailableView(filter == .done ? "Nothing completed" : "No tasks", systemImage: "checklist")
        } else {
          ContentUnavailableView.search(text: query)
        }
      }
    }
    .searchable(text: $query, prompt: "Search tasks")
    .navigationTitle("All tasks")
    .navigationBarTitleDisplayMode(.large)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Picker("Show", selection: $filter) { ForEach(Filter.allCases) { Text($0.rawValue).tag($0) } }
          Picker("Group by", selection: $grouping) { ForEach(Grouping.allCases) { Text($0.rawValue).tag($0) } }
        } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
          .accessibilityLabel("Filter and group")
      }
    }
  }
}
