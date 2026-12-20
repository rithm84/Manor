import ManorKit
import SwiftUI

/// Tracking: today's (or yesterday's) mood and focus check-in and habits, on one page. History stays on the Mac;
/// it reads the same data.
struct TrackingTab: View {
  @Environment(AppContext.self) private var context
  @State private var habits: HabitsStore?
  @State private var moodFocus = MoodFocusStore()

  var body: some View {
    NavigationStack {
      Group {
        if let habits { TrackingScreen(habits: habits, moodFocus: moodFocus) } else { ProgressView() }
      }
      .navigationTitle("Tracking")
      .accountToolbar()
    }
    .task {
      if habits == nil { habits = HabitsStore(gateway: context.gateway, today: { [context] in context.today }) }
      await habits?.load()
      await habits?.listen()
    }
    .task { await moodFocus.run(context: context) }
  }
}

private struct TrackingScreen: View {
  let habits: HabitsStore
  let moodFocus: MoodFocusStore
  @State private var editing: HabitSheetMode?

  var body: some View {
    let daily = habits.daily
    let date = habits.selectedDate
    List {
      Section {
        Picker("Day", selection: Binding(get: { daily?.isToday ?? true }, set: { today in
          if let daily { habits.selectedDate = today ? daily.today : daily.yesterday }
        })) {
          Text("Today").tag(true)
          Text("Yesterday").tag(false)
        }
        .pickerStyle(.segmented)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
      }
      Section("Check-in") {
        CheckInRow(title: "Mood", levels: Mood.allCases, selected: moodFocus.entry(on: date)?.mood) { moodFocus.setMood($0, on: date) }
        CheckInRow(title: "Focus", levels: Focus.allCases, selected: moodFocus.entry(on: date)?.focus) { moodFocus.setFocus($0, on: date) }
        if let error = moodFocus.saveError { Text(error).font(.footnote).foregroundStyle(Palette.error) }
      }
      if let daily {
        Section {
          if daily.active.isEmpty {
            Text(daily.isToday ? "No habits yet. Add one to start a streak." : "No habits on this day.").foregroundStyle(Palette.inkMuted)
          }
          ForEach(daily.active) { habit in
            HabitRow(habit: habit, habits: habits)
              .contentShape(Rectangle())
              .contextMenu { habitMenu(habit) }
              .swipeActions(edge: .trailing) {
                if habit.frozen {
                  Button { Task { await habits.unfreeze(habitId: habit.id) } } label: { Label("Unfreeze", systemImage: "snowflake.slash") }
                } else if habit.canFreeze {
                  Button { Task { _ = await habits.freeze(habitId: habit.id) } } label: { Label("Freeze", systemImage: "snowflake") }
                    .tint(Palette.frozenInfo)
                }
                if daily.isToday {
                  Button { Task { _ = await habits.setStatus(habitId: habit.id, .paused) } } label: { Label("Pause", systemImage: "pause") }
                    .tint(Palette.inkMuted)
                }
              }
          }
        } header: {
          HStack {
            Text("Habits")
            Spacer()
            if !daily.active.isEmpty {
              Text(daily.perfect ? "Perfect day" : "\(daily.completed) of \(daily.active.count) done")
                .foregroundStyle(daily.perfect ? Palette.gold : Palette.inkMuted).tabular()
            }
          }
        } footer: {
          if let pool = daily.pool {
            Label("\(pool.balance) \(pool.balance == 1 ? "freeze" : "freezes") left this month", systemImage: "snowflake")
              .foregroundStyle(Palette.inkMuted)
          }
        }
        if !daily.paused.isEmpty {
          Section("Paused") {
            ForEach(daily.paused) { habit in
              HStack {
                Text(habit.definition.name).foregroundStyle(Palette.inkMuted)
                Spacer()
                Button("Resume") { Task { _ = await habits.setStatus(habitId: habit.id, .active) } }
                  .font(.subheadline.weight(.semibold))
              }
            }
          }
        }
      }
      if let error = habits.errorMessage {
        Section { Text(error).foregroundStyle(Palette.error) }
      }
    }
    .listStyle(.insetGrouped)
    .refreshable { await habits.load() }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button { editing = .create } label: { Image(systemName: "plus") }.accessibilityLabel("New habit")
      }
    }
    .sheet(item: $editing) { mode in HabitSheet(habits: habits, mode: mode) }
  }

  @ViewBuilder private func habitMenu(_ habit: HabitViewModel) -> some View {
    // Tapping the ring steps forward; this sets any amount directly, including back down.
    if habit.definition.kind == .quantized, !habit.frozen, let target = habit.definition.targetLabel {
      let current = HabitRules.nearestStep(HabitRules.ladder(target), habit.value)
      Menu {
        ForEach(HabitRules.ladder(target), id: \.self) { step in
          Button {
            Task { await habits.log(habitId: habit.id, value: step) }
          } label: {
            if step == current { Label(amountLabel(target, step), systemImage: "checkmark") } else { Text(amountLabel(target, step)) }
          }
        }
      } label: { Label("Log amount", systemImage: "chart.bar.fill") }
    }
    Button { editing = .edit(habit.definition) } label: { Label("Edit", systemImage: "pencil") }
    Button { Task { _ = await habits.setStatus(habitId: habit.id, .paused) } } label: { Label("Pause", systemImage: "pause") }
    Button(role: .destructive) { Task { _ = await habits.setStatus(habitId: habit.id, .retired) } } label: { Label("Archive", systemImage: "archivebox") }
  }

  private func amountLabel(_ target: String, _ step: Int) -> String {
    step == 0 ? "None" : HabitRules.stepAmountLabel(target, step)
  }
}

/// One tap sets the day's level; the selected word fills with its scale color.
private struct CheckInRow<Level: CheckInLevel>: View {
  let title: String
  let levels: [Level]
  let selected: Level?
  let onSelect: (Level) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.inkMuted)
      // Wrapped rather than scrolled sideways, so every level is visible at once.
      FlowLayout(spacing: Space.s2) {
          ForEach(levels) { level in
            let on = level == selected
            Button { onSelect(level) } label: {
              Text(level.rawValue)
                .font(.subheadline.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? level.tone.strong : Palette.inkBody)
                .padding(.horizontal, Space.s3)
                .padding(.vertical, 7)
                .background(Capsule().fill(on ? level.tone.tint : Palette.surfaceSoft))
                .overlay(Capsule().strokeBorder(on ? level.tone.strong.opacity(0.5) : .clear, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
          }
      }
      .sensoryFeedback(.selection, trigger: selected)
    }
    .padding(.vertical, 2)
  }
}

/// A habit: the check (or the amount ring), its name and week, and the current streak.
private struct HabitRow: View {
  let habit: HabitViewModel
  let habits: HabitsStore

  private var ladder: [Int] { HabitRules.ladder(habit.definition.targetLabel) }

  var body: some View {
    HStack(spacing: Space.s3) {
      control
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: Space.s1) {
          Text(habit.definition.name).foregroundStyle(Palette.ink)
          if let target = habit.definition.targetLabel, habit.definition.kind == .quantized {
            Text(target).font(.footnote).foregroundStyle(Palette.inkMuted)
          }
        }
        HStack(spacing: 4) {
          ForEach(habit.week) { day in
            Circle()
              .fill(markColor(day.mark))
              .frame(width: 7, height: 7)
              .overlay(Circle().strokeBorder(day.selected ? Palette.ink.opacity(0.6) : .clear, lineWidth: 1).padding(-2))
          }
        }
        .accessibilityHidden(true)
      }
      Spacer(minLength: 0)
      if habit.metrics.currentStreak > 0 {
        HStack(spacing: 3) {
          Image(systemName: "flame.fill")
          Text("\(habit.metrics.currentStreak)").tabular()
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(habit.metrics.gold ? Palette.gold : Palette.streak)
        .accessibilityLabel("\(habit.metrics.currentStreak) day streak")
      }
    }
    .padding(.vertical, 3)
  }

  @ViewBuilder private var control: some View {
    if habit.frozen {
      Image(systemName: "snowflake").font(.title3).foregroundStyle(Palette.frozenInfo).frame(width: 30, height: 30)
    } else if habit.definition.kind == .quantized {
      let shown = HabitRules.nearestStep(ladder, habit.value)
      Button {
        Task { await habits.log(habitId: habit.id, value: HabitRules.shifted(ladder, from: shown, by: 1)) }
      } label: {
        ZStack {
          Circle().stroke(Palette.surfaceStrong, lineWidth: 3)
          Circle().trim(from: 0, to: CGFloat(shown) / 100)
            .stroke(Palette.completion, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(-90))
          if shown == 100 { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
          else { Text("\(shown)").font(.caption.weight(.semibold)).tabular() }
        }
        .foregroundStyle(shown == 0 ? Palette.inkMuted : Palette.completion)
        .frame(width: 30, height: 30)
      }
      .buttonStyle(.plain)
      .sensoryFeedback(.success, trigger: shown == 100) { _, now in now }
      .accessibilityLabel(habit.definition.name)
      .accessibilityValue("\(shown) percent")
      .accessibilityAdjustableAction { direction in
        let offset = direction == .increment ? 1 : -1
        Task { await habits.log(habitId: habit.id, value: HabitRules.shifted(ladder, from: shown, by: offset)) }
      }
    } else {
      Button {
        Task { await habits.log(habitId: habit.id, value: habit.isComplete ? 0 : 100) }
      } label: {
        Image(systemName: habit.isComplete ? "checkmark.circle.fill" : "circle")
          .font(.title2)
          .foregroundStyle(habit.isComplete ? Palette.completion : Palette.inkMuted)
          .contentTransition(.symbolEffect(.replace))
          .frame(width: 30, height: 30)
      }
      .buttonStyle(.plain)
      .sensoryFeedback(.success, trigger: habit.isComplete) { _, now in now }
      .accessibilityLabel(habit.isComplete ? "Mark \(habit.definition.name) not done" : "Complete \(habit.definition.name)")
    }
  }

  private func markColor(_ mark: HabitDayMark) -> Color {
    switch mark {
    case .complete: return Palette.completion
    case .partial: return Palette.completionSoft
    case .frozen: return Palette.frozenInfo
    case .missed: return Palette.pillOverdue.opacity(0.55)
    case .pending, .future, .paused, .inactive: return Palette.surfaceStrong
    }
  }
}

enum HabitSheetMode: Identifiable {
  case create
  case edit(HabitDefinition)
  var id: String {
    switch self {
    case .create: return "create"
    case .edit(let habit): return habit.id
    }
  }
}

/// Adds or edits a habit: its name, and whether it's done or not or tracked by amount.
private struct HabitSheet: View {
  let habits: HabitsStore
  let mode: HabitSheetMode
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var kind = HabitKind.binary
  @State private var target = ""
  @State private var error: String?
  @State private var saving = false

  var body: some View {
    NavigationStack {
      Form {
        Section { TextField("Habit name", text: $name) }
        Section {
          Picker("Track", selection: $kind) {
            Text("Done or not").tag(HabitKind.binary)
            Text("By amount").tag(HabitKind.quantized)
          }
          if kind == .quantized { TextField("Daily target, like 3 glasses", text: $target) }
        }
        if let error { Section { Text(error).foregroundStyle(Palette.error) } }
      }
      .navigationTitle(isEditing ? "Edit habit" : "New habit")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(isEditing ? "Save" : "Add") { save() }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || saving || (kind == .quantized && target.isEmpty))
        }
      }
    }
    .presentationDetents([.medium])
    .onAppear {
      if case .edit(let habit) = mode {
        name = habit.name
        kind = habit.kind
        target = habit.targetLabel ?? ""
      }
    }
  }

  private var isEditing: Bool { if case .edit = mode { return true } else { return false } }

  private func save() {
    var draft = HabitDraft(name: name.trimmingCharacters(in: .whitespaces), kind: kind, targetLabel: kind == .quantized ? target : nil)
    var editingId: String?
    if case .edit(let habit) = mode {
      draft.expectedRevision = habit.revision
      editingId = habit.id
    }
    saving = true
    Task {
      defer { saving = false }
      do {
        try await habits.save(draft, editing: editingId)
        dismiss()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}

/// A level on mood's or focus's scale, as the check-in reads it.
protocol CheckInLevel: Hashable, Identifiable, RawRepresentable where RawValue == String {
  var tone: (strong: Color, tint: Color) { get }
}

extension Mood: CheckInLevel {
  var tone: (strong: Color, tint: Color) {
    switch self {
    case .awful: return (Palette.scaleAwful, Palette.scaleAwfulTint)
    case .bad: return (Palette.scaleBad, Palette.scaleBadTint)
    case .neutral: return (Palette.scaleNeutral, Palette.scaleNeutralTint)
    case .good: return (Palette.scaleGood, Palette.scaleGoodTint)
    case .great: return (Palette.scaleGreat, Palette.scaleGreatTint)
    }
  }
}

extension Focus: CheckInLevel {
  var tone: (strong: Color, tint: Color) {
    switch self {
    case .lockedOut: return (Palette.scaleLockedout, Palette.scaleLockedoutTint)
    case .low: return (Palette.scaleLow, Palette.scaleLowTint)
    case .medium: return (Palette.scaleMedium, Palette.scaleMediumTint)
    case .high: return (Palette.scaleHigh, Palette.scaleHighTint)
    case .lockedIn: return (Palette.scaleLockedin, Palette.scaleLockedinTint)
    case .resting: return (Palette.scaleResting, Palette.scaleRestingTint)
    }
  }
}
