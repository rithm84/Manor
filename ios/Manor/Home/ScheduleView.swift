import ManorKit
import SwiftUI

/// The day's schedule: calendar events and Manor time blocks on one timeline from 6 AM to midnight, with a line at
/// the current time. Today or Tomorrow, one tap apart.
struct ScheduleView: View {
  let model: HomePhoneModel
  @Binding var sheet: TaskSheet?
  @State private var showTomorrow = false
  @State private var scheduling: TaskItem?

  private static let startHour = 6
  private static let hourHeight: CGFloat = 64

  private var date: String { showTomorrow ? model.tomorrow : model.today }

  var body: some View {
    let events = model.calendar.events.filter { $0.date == date }
    let timed = events.filter { !$0.allDay }
    let allDay = events.filter(\.allDay)
    let blocks = model.store.blocks.filter { $0.date == date }
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: Space.s3) {
          if !allDay.isEmpty {
            VStack(alignment: .leading, spacing: Space.s1) {
              ForEach(allDay) { event in
                Text(event.title).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                  .padding(.horizontal, Space.s3).padding(.vertical, 6)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(eventColor(event).opacity(0.18)))
              }
            }
            .padding(.horizontal, Space.s4)
          }
          if let error = model.calendar.error {
            Text(error).font(.footnote).foregroundStyle(Palette.error).padding(.horizontal, Space.s4)
          }
          timeline(timed: timed, blocks: blocks)
            .padding(.horizontal, Space.s4)
            .padding(.top, Space.s3)
        }
        .padding(.bottom, Space.s3)
      }
      // The day switch and the tasks still to place stay in reach however far the timeline scrolls.
      .safeAreaBar(edge: .top) {
        VStack(alignment: .leading, spacing: Space.s2) {
          Picker("Day", selection: $showTomorrow) {
            Text("Today").tag(false)
            Text("Tomorrow").tag(true)
          }
          .pickerStyle(.segmented)
          .padding(.horizontal, Space.s4)
          unscheduled
        }
        .padding(.vertical, Space.s2)
      }
      .onAppear { proxy.scrollTo(currentHour, anchor: .top) }
      .onChange(of: showTomorrow) { _, _ in withAnimation { proxy.scrollTo(showTomorrow ? 9 : currentHour, anchor: .top) } }
    }
    .task(id: model.today) { await model.loadCalendar() }
    .refreshable { await model.loadCalendar() }
    .sheet(item: $scheduling) { task in
      ScheduleBlockSheet(model: model, task: task, date: date)
    }
  }

  private var currentHour: Int {
    max(Self.startHour, ((TaskDates.minutes(model.nowTime) ?? 0) / 60) - 1)
  }

  private func y(_ minutes: Int) -> CGFloat {
    CGFloat(minutes - Self.startHour * 60) / 60 * Self.hourHeight
  }

  private func timeline(timed: [CalendarDayEvent], blocks: [ScratchBlock]) -> some View {
    let hours = Array(Self.startHour...24)
    return ZStack(alignment: .topLeading) {
      VStack(spacing: 0) {
        ForEach(hours, id: \.self) { hour in
          HStack(alignment: .top, spacing: Space.s2) {
            Text(TaskDates.hourLabel(hour % 24))
              .font(.footnote).foregroundStyle(Palette.inkMuted).tabular()
              .frame(width: 48, alignment: .trailing)
              .offset(y: -8)
            Rectangle().fill(Palette.hairline).frame(height: 0.5)
          }
          .frame(height: hour == 24 ? 1 : Self.hourHeight, alignment: .top)
          .id(hour)
        }
      }
      ForEach(timed) { event in
        item(title: event.title, subtitle: "\(TaskDates.clock(event.start)) to \(TaskDates.clock(event.end))",
             start: event.start, end: event.end, color: eventColor(event), fill: eventColor(event).opacity(0.16))
          .offset(y: itemTop(event.start))
      }
      ForEach(blocks) { block in
        let task = block.taskId.flatMap(model.store.task)
        item(title: task?.title ?? "Time block", subtitle: "\(TaskDates.clock(block.start)) to \(TaskDates.clock(block.end))",
             start: block.start, end: block.end, color: Palette.scratch, fill: Palette.scratchTint)
          .contentShape(Rectangle())
          .onTapGesture { if let task { sheet = .edit(task) } }
          .contextMenu {
            if let task { Button { sheet = .edit(task) } label: { Label("Open task", systemImage: "checklist") } }
            Button(role: .destructive) { model.deleteBlock(block) } label: { Label("Remove block", systemImage: "trash") }
          }
          .accessibilityAddTraits(task == nil ? [] : .isButton)
          .accessibilityAction(named: "Remove block") { model.deleteBlock(block) }
          // Last, so the tap target and menu move with the block instead of staying at the timeline's top.
          .offset(y: itemTop(block.start))
      }
      if !showTomorrow, let now = TaskDates.minutes(model.nowTime), now >= Self.startHour * 60 {
        HStack(spacing: 0) {
          Circle().fill(Palette.timelineNow).frame(width: 8, height: 8)
          Rectangle().fill(Palette.timelineNow).frame(height: 1.5)
        }
        .padding(.leading, 52)
        .offset(y: y(now) - 4)
        .accessibilityHidden(true)
      }
    }
  }

  private func item(title: String, subtitle: String, start: String, end: String, color: Color, fill: Color) -> some View {
    let top = y(TaskDates.minutes(start) ?? 0)
    let height = max(28, y(TaskDates.minutes(end) ?? 0) - top - 2)
    return HStack(spacing: 0) {
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3)
      VStack(alignment: .leading, spacing: 1) {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(height > 44 ? 2 : 1)
        if height > 44 { Text(subtitle).font(.footnote).foregroundStyle(Palette.inkMuted).tabular() }
      }
      .padding(.horizontal, Space.s2)
      .padding(.vertical, 4)
      Spacer(minLength: 0)
    }
    .frame(height: height, alignment: .top)
    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill))
    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    .padding(.leading, 56)
    .accessibilityElement(children: .combine)
  }

  private func itemTop(_ start: String) -> CGFloat { y(TaskDates.minutes(start) ?? 0) + 1 }

  /// Tasks due this day with no block yet, as a row of chips: tap one to give it a time.
  @ViewBuilder private var unscheduled: some View {
    let scheduledIds = Set(model.store.blocks.compactMap(\.taskId))
    let tasks = model.store.tasks.filter { $0.due == date && $0.status != .done && !scheduledIds.contains($0.id) }
    if !tasks.isEmpty {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: Space.s2) {
          ForEach(tasks) { task in
            Button { scheduling = task } label: {
              Label(task.title, systemImage: "calendar.badge.plus")
                .font(.subheadline)
                .lineLimit(1)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Space.s3).padding(.vertical, 8)
                .background(Capsule().fill(Palette.surfaceSoft))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Adds it to the schedule")
          }
        }
        .padding(.horizontal, Space.s4)
      }
    }
  }

  private func eventColor(_ event: CalendarDayEvent) -> Color {
    guard let hex = event.color, let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
      return Palette.primary
    }
    return Color(red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255)
  }
}

/// Picks a start time for a task's block on the day; the block's length comes from the task's estimate.
private struct ScheduleBlockSheet: View {
  let model: HomePhoneModel
  let task: TaskItem
  let date: String
  @Environment(\.dismiss) private var dismiss
  @State private var start = Date()
  @State private var error: String?
  @State private var saving = false

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(task.title).font(.headline)
          DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
          Text("\(ScratchTimeline.durationLabel(ScratchTimeline.blockMinutes(for: task.estimate))) on \(TaskDates.dayLabel(date))")
            .foregroundStyle(Palette.inkMuted)
        }
        if let error { Section { Text(error).foregroundStyle(Palette.error) } }
      }
      .navigationTitle("Schedule")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Add") { add() }.disabled(saving) }
      }
    }
    .presentationDetents([.medium])
    .onAppear {
      // The next quarter hour.
      let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
      let minutes = ScratchTimeline.snapped(Double((parts.hour ?? 9) * 60 + (parts.minute ?? 0) + 14))
      start = Calendar.current.date(bySettingHour: min(23, minutes / 60), minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }
  }

  private func add() {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: start)
    let minutes = ScratchTimeline.snapped(Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)))
    saving = true
    Task {
      defer { saving = false }
      do {
        try await model.schedule(task, on: date, at: minutes)
        dismiss()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}
