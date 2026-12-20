import ManorKit
import SwiftUI

/// A task's details as a sheet: a local draft with Cancel and Save. Creating needs a title, a context, and a due
/// date (This Week needs an exact one); editing a repeating task asks whether the change applies to this occurrence
/// or this and future ones. Swiping the sheet down with unsaved changes asks first.
struct TaskEditorSheet: View {
  let model: HomePhoneModel
  let mode: TaskSheet
  @Environment(\.dismiss) private var dismiss

  @State private var draft = TaskItem(id: UUID().uuidString.lowercased(), title: "", context: "", due: "")
  @State private var baseline: TaskItem?
  @State private var hasTime = false
  @State private var saving = false
  @State private var error: String?
  @State private var confirmDiscard = false
  @FocusState private var titleFocused: Bool

  private var creating: Bool { if case .create = mode { return true } else { return false } }
  private var dirty: Bool { baseline.map { !draft.sameContent(as: $0) } ?? false }
  private var canSave: Bool {
    !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !draft.context.isEmpty
      && TaskDates.isDate(draft.due) && !saving && (creating || dirty)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("What needs doing?", text: $draft.title, axis: .vertical)
            .font(.title3.weight(.semibold))
            .focused($titleFocused)
            .submitLabel(.done)
        }
        Section {
          Picker(selection: $draft.context) {
            if draft.context.isEmpty { Text("Choose").tag("") }
            ForEach(model.store.contexts) { context in
              Label(context.name, systemImage: context.icon.systemImage).tag(context.name)
            }
          } label: { Label("Context", systemImage: "square.stack.3d.up") }
          DatePicker(selection: dueDate, in: creating ? today... : .distantPast..., displayedComponents: .date) {
            Label("Due", systemImage: "calendar")
          }
          Toggle(isOn: $hasTime) { Label("Time", systemImage: "clock") }
          if hasTime {
            DatePicker("Due time", selection: dueTime, displayedComponents: .hourAndMinute)
          }
        } footer: {
          if case .create(.week) = mode { Text("Choose an exact date in the next seven days.") }
        }
        Section {
          Picker(selection: $draft.estimate) {
            Text("None").tag(TaskEstimate?.none)
            ForEach(TaskEstimate.allCases, id: \.self) { Text($0.label).tag(TaskEstimate?.some($0)) }
          } label: { Label("Estimate", systemImage: "hourglass") }
          Picker(selection: $draft.priority) {
            Text("None").tag(TaskPriority?.none)
            ForEach(TaskPriority.allCases, id: \.self) { Text($0.label).tag(TaskPriority?.some($0)) }
          } label: { Label("Priority", systemImage: "flag") }
          if !creating {
            Picker(selection: $draft.status) {
              ForEach(TaskStatus.allCases, id: \.self) { Text($0.label).tag($0) }
            } label: { Label("Status", systemImage: "circle.dashed") }
          }
          Picker(selection: $draft.recurrence) {
            ForEach(Recurrence.presets(on: Recurrence.weekday(of: TaskDates.isDate(draft.due) ? draft.due : model.today)), id: \.label) { preset in
              Text(preset.label).tag(preset.value)
            }
            if let current = draft.recurrence, !presetValues.contains(current) {
              Text(Recurrence.label(current)).tag(Optional(current))
            }
          } label: { Label("Repeats", systemImage: "repeat") }
        }
        if !creating, baseline?.isRecurring == true {
          Section {
            Picker("Apply changes to", selection: scope) {
              Text("This occurrence").tag(RecurrenceScope.this)
              Text("This and future").tag(RecurrenceScope.future)
            }
          }
        }
        if let error {
          Section { Text(error).foregroundStyle(Palette.error) }
        }
        if !creating, let baseline {
          Section {
            Button { model.duplicate(baseline); dismiss() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button(role: .destructive) { model.trash(baseline); dismiss() } label: { Label("Delete", systemImage: "trash") }
          }
        }
      }
      .navigationTitle(creating ? "New task" : "Task")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { if dirty { confirmDiscard = true } else { dismiss() } }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(creating ? "Add" : "Save") { save() }.disabled(!canSave)
        }
      }
      .interactiveDismissDisabled(dirty)
      .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
        Button("Discard changes", role: .destructive) { dismiss() }
        Button("Keep editing", role: .cancel) {}
      }
    }
    .presentationDetents(creating ? [.medium, .large] : [.large])
    .onAppear(perform: seed)
  }

  private var today: Date { LocalDate.date(from: model.today, in: .current) ?? Date() }
  private var presetValues: [String] { Recurrence.presets.compactMap(\.value) + Recurrence.presets(on: Recurrence.weekday(of: draft.due)).compactMap(\.value) }

  private var scope: Binding<RecurrenceScope> {
    Binding(get: { draft.recurrenceScope ?? .this }, set: { draft.recurrenceScope = $0 })
  }

  /// The due date as a date picker reads it (midnight, device time zone), stored as `YYYY-MM-DD`.
  private var dueDate: Binding<Date> {
    Binding(
      get: { LocalDate.date(from: draft.due, in: .current) ?? today },
      set: { draft.due = LocalDate.string(from: $0, in: .current) }
    )
  }

  private var dueTime: Binding<Date> {
    Binding(
      get: {
        let minutes = draft.dueTime.flatMap(TaskDates.minutes) ?? 17 * 60
        return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
      },
      set: {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
        draft.dueTime = TaskDates.time(fromMinutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
      }
    )
  }

  private func seed() {
    guard baseline == nil else { return }
    switch mode {
    case .edit(let task):
      draft = model.store.task(task.id) ?? task
      hasTime = draft.dueTime != nil
    case .create(let bucket):
      draft.due = TaskRules.creationDefaultDue(for: bucket, today: model.today) ?? ""
      if case .week = bucket { draft.due = TaskDates.adding(2, to: model.today) }
      titleFocused = true
    }
    baseline = draft
  }

  private func save() {
    var task = draft
    task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !hasTime { task.dueTime = nil }
    if case .create(let bucket) = mode {
      do {
        task.due = try TaskRules.dueForCreation(bucket: bucket, today: model.today, selected: task.due)
      } catch {
        self.error = error.localizedDescription
        return
      }
    }
    saving = true
    error = nil
    Task {
      defer { saving = false }
      do {
        try await model.save(task)
        dismiss()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}
