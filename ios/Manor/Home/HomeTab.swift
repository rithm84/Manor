import ManorKit
import SwiftUI

/// Home: the task board as one vertical list of sections, and the day's schedule one tap away.
struct HomeTab: View {
  @Environment(AppContext.self) private var context
  @State private var model: HomePhoneModel?

  var body: some View {
    NavigationStack {
      Group {
        if let model { HomeScreen(model: model) } else { ProgressView() }
      }
      .accountToolbar()
    }
    .task {
      if model == nil { model = HomePhoneModel(context: context) }
      await model?.run()
    }
  }
}

enum HomeMode: String, CaseIterable, Identifiable {
  case tasks = "Tasks", schedule = "Schedule"
  var id: String { rawValue }
}

/// What a task sheet is open for: a task to edit or a new task for a bucket.
enum TaskSheet: Identifiable {
  case edit(TaskItem)
  case create(TaskBucket)
  var id: String {
    switch self {
    case .edit(let task): return "edit-\(task.id)"
    case .create(let bucket): return "create-\(bucket.rawValue)"
    }
  }
}

private struct HomeScreen: View {
  let model: HomePhoneModel
  @AppStorage("phone.home.mode") private var mode = HomeMode.tasks
  @State private var sheet: TaskSheet?
  /// The schedule is built the first time it's shown, then kept.
  @State private var scheduleBuilt = false

  var body: some View {
    // Both views stay alive and only the shown one is visible: rebuilding the task list on every switch stalled the
    // main thread long enough to freeze the switch's glass mid-animation.
    ZStack {
      TaskBoardList(model: model, sheet: $sheet)
        .shown(mode == .tasks)
      if scheduleBuilt || mode == .schedule {
        ScheduleView(model: model, sheet: $sheet)
          .shown(mode == .schedule)
          .onAppear { scheduleBuilt = true }
      }
    }
    .navigationTitle(mode == .tasks ? "Tasks" : "Schedule")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker("View", selection: $mode) {
          ForEach(HomeMode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        // Sized to its labels, so the glass groups beside it keep their gap on every iPhone width.
        .fixedSize()
      }
      ToolbarItemGroup(placement: .topBarTrailing) {
        NavigationLink { AllTasksView(model: model, sheet: $sheet) } label: { Image(systemName: "list.bullet") }
          .accessibilityLabel("All tasks")
        Button { sheet = .create(.today) } label: { Image(systemName: "plus") }
          .accessibilityLabel("New task")
      }
    }
    .sheet(item: $sheet) { item in
      TaskEditorSheet(model: model, mode: item)
    }
    .sensoryFeedback(.selection, trigger: mode)
  }
}

/// The four buckets, top to bottom: Overdue, Today, Tomorrow, This Week.
private struct TaskBoardList: View {
  let model: HomePhoneModel
  @Binding var sheet: TaskSheet?
  @State private var collapsed: Set<TaskBucket> = []

  var body: some View {
    let board = model.board
    List {
      if let error = model.store.loadError {
        Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.error) }
      }
      ForEach(TaskBucket.allCases) { bucket in
        let tasks = board[bucket] ?? []
        Section {
          if !collapsed.contains(bucket) {
            if tasks.isEmpty {
              Text(emptyText(bucket)).font(.subheadline).foregroundStyle(Palette.inkMuted)
            }
            ForEach(tasks) { task in
              TaskRow(task: task, model: model, bucket: bucket)
                .contentShape(Rectangle())
                .onTapGesture { sheet = .edit(task) }
            }
          }
        } header: {
          HStack {
            Button {
              withAnimation(Motion.base) {
                if collapsed.contains(bucket) { collapsed.remove(bucket) } else { collapsed.insert(bucket) }
              }
            } label: {
              HStack(spacing: Space.s2) {
                GroupLabel(text: bucket.label, tone: HomeTone(bucket), count: tasks.count)
                Image(systemName: "chevron.down")
                  .font(.caption.weight(.semibold))
                  .foregroundStyle(Palette.inkMuted)
                  .rotationEffect(.degrees(collapsed.contains(bucket) ? -90 : 0))
              }
            }
            .buttonStyle(.plain)
            Spacer()
            if bucket != .overdue {
              Button { sheet = .create(bucket) } label: { Image(systemName: "plus").font(.subheadline.weight(.semibold)) }
                .accessibilityLabel("New task in \(bucket.label)")
            }
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .refreshable { await model.store.load() }
    .overlay {
      if model.store.loaded, model.store.tasks.isEmpty {
        ContentUnavailableView {
          Label("No tasks yet", systemImage: "checklist")
        } description: {
          Text("Add what's on your plate for today, tomorrow, or this week.")
        } actions: {
          Button("New task") { sheet = .create(.today) }.buttonStyle(.borderedProminent)
        }
      }
    }
  }

  private func emptyText(_ bucket: TaskBucket) -> String {
    switch bucket {
    case .overdue: return "Nothing overdue"
    case .today: return "Nothing due today"
    case .tomorrow: return "Nothing due tomorrow"
    case .week: return "Nothing else this week"
    }
  }
}

/// A task: the checkbox, its title, and the chips the Mac card shows.
struct TaskRow: View {
  let task: TaskItem
  let model: HomePhoneModel
  var bucket: TaskBucket?

  private var done: Bool { task.status == .done }

  var body: some View {
    HStack(alignment: .top, spacing: Space.s3) {
      Button { model.toggleDone(task) } label: {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(done ? Palette.success : Palette.inkMuted)
          .contentTransition(.symbolEffect(.replace))
      }
      .buttonStyle(.plain)
      .accessibilityLabel(done ? "Mark not done" : "Complete")
      .sensoryFeedback(.success, trigger: done) { _, now in now }
      VStack(alignment: .leading, spacing: 6) {
        Text(task.title)
          .font(.body)
          .foregroundStyle(done ? Palette.inkMuted : Palette.ink)
          .strikethrough(done, color: Palette.inkMuted)
        FlowLayout {
          if bucket == .overdue || bucket == .week || bucket == nil {
            Pill(text: TaskDates.dayLabel(task.due), tone: bucket == .overdue ? .overdue : .neutral)
          }
          if let time = task.dueTime { Pill(text: TaskDates.clock(time), systemImage: "clock", tone: .neutral) }
          ContextPill(name: task.context, contexts: model.store.contexts)
          if let estimate = task.estimate { Pill(text: estimate.label, tone: HomeTone(estimate)) }
          if let priority = task.priority { Pill(text: priority.label, tone: HomeTone(priority)) }
          if task.isRecurring { Pill(text: "Repeats", systemImage: "repeat", tone: .neutral) }
        }
        if bucket == .overdue {
          let late = TaskRules.daysLate(task, today: model.today)
          if late > 0 {
            Text(late == 1 ? "1 day late" : "\(late) days late").font(.footnote).foregroundStyle(Palette.pillOverdue)
          }
        }
      }
    }
    .padding(.vertical, 2)
    .swipeActions(edge: .leading, allowsFullSwipe: true) {
      Button { model.toggleDone(task) } label: { Label(done ? "Not done" : "Complete", systemImage: done ? "arrow.uturn.backward" : "checkmark") }
        .tint(Palette.success)
    }
    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
      Button(role: .destructive) { model.trash(task) } label: { Label("Delete", systemImage: "trash") }
      if bucket != .tomorrow {
        Button { model.move(task, to: .tomorrow) } label: { Label("Tomorrow", systemImage: "arrow.right") }
          .tint(Palette.pillTomorrow)
      }
      if bucket != .today {
        Button { model.move(task, to: .today) } label: { Label("Today", systemImage: "sun.max") }
          .tint(Palette.pillToday)
      }
    }
    .contextMenu {
      Button { model.toggleDone(task) } label: { Label(done ? "Mark not done" : "Complete", systemImage: "checkmark.circle") }
      Menu {
        if bucket != .today { Button("Today") { model.move(task, to: .today) } }
        if bucket != .tomorrow { Button("Tomorrow") { model.move(task, to: .tomorrow) } }
      } label: { Label("Move to", systemImage: "calendar") }
      Button { model.duplicate(task) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
      if task.isRecurring { Button { model.skip(task) } label: { Label("Skip this occurrence", systemImage: "forward") } }
      Divider()
      Button(role: .destructive) { model.trash(task) } label: { Label("Delete", systemImage: "trash") }
    }
  }
}
