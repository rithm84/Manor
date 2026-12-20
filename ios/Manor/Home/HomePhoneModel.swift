import ManorKit
import Observation
import SwiftUI

/// Home on iPhone: the shared `HomeStore` (tasks, contexts, time blocks) and the day's calendar, plus the actions
/// rows and sheets take. Completing, moving, and deleting act at once and offer Undo in a toast.
@MainActor
@Observable
final class HomePhoneModel {
  let store: HomeStore
  let calendar = CalendarDayStore()
  private let context: AppContext
  /// Tasks just checked off stay in place briefly, so the row's check reads before it leaves.
  private(set) var completing: Set<String> = []

  init(context: AppContext) {
    self.context = context
    store = HomeStore(gateway: context.gateway)
  }

  var today: String { context.today }
  var tomorrow: String { TaskDates.adding(1, to: context.today) }
  var nowTime: String { context.nowTime }

  /// The board's buckets, with tasks being completed kept in place.
  var board: [TaskBucket: [TaskItem]] {
    TaskRules.board(store.tasks, today: today, now: nowTime, keeping: completing)
  }

  func run() async { await store.run() }

  func loadCalendar() async {
    await calendar.load(dates: [today, tomorrow], gateway: context.gateway, timeZone: context.timeZone)
  }

  // MARK: Actions

  func toggleDone(_ task: TaskItem) {
    let previous = task.status
    let next: TaskStatus = task.status == .done ? .notStarted : .done
    if next == .done {
      withAnimation(Motion.fast) { _ = completing.insert(task.id) }
      Task {
        try? await Task.sleep(for: .milliseconds(700))
        withAnimation(Motion.settle) { _ = completing.remove(task.id) }
      }
    }
    Task {
      do {
        try await store.setStatus(next, of: task.id)
        if next == .done {
          context.toasts.showUndoable("Task completed", undoName: "Complete Task") { [weak self] in
            Task { try? await self?.store.setStatus(previous, of: task.id) }
          }
        }
      } catch {
        completing.remove(task.id)
        context.toasts.show("Could not save task. \(error.localizedDescription)")
      }
    }
  }

  /// Moves a task to Today or Tomorrow. This Week needs an exact date, so the sheet asks for it instead.
  func move(_ task: TaskItem, to bucket: TaskBucket) {
    let previousDue = task.due
    Task {
      do {
        try await store.moveTask(task.id, toDue: TaskRules.due(for: bucket, today: today))
        context.toasts.showUndoable("Moved to \(bucket.label)", undoName: "Move Task") { [weak self] in
          Task { try? await self?.store.moveTask(task.id, toDue: previousDue) }
        }
      } catch {
        context.toasts.show("Could not move task. \(error.localizedDescription)")
      }
    }
  }

  func trash(_ task: TaskItem) {
    Task {
      do {
        guard let snapshot = try await store.trashTask(task.id) else { return }
        context.toasts.showUndoable("Task moved to Trash", undoName: "Delete Task") { [weak self] in
          Task { try? await self?.store.restoreTask(snapshot.id) }
        }
      } catch {
        context.toasts.show("Could not delete task. \(error.localizedDescription)")
      }
    }
  }

  func duplicate(_ task: TaskItem) {
    Task {
      do {
        let copy = try await store.saveTask(TaskRules.duplicate(task))
        context.toasts.showUndoable("Task duplicated", undoName: "Duplicate Task") { [weak self] in
          Task { _ = try? await self?.store.trashTask(copy.id) }
        }
      } catch {
        context.toasts.show("Could not duplicate task. \(error.localizedDescription)")
      }
    }
  }

  func save(_ task: TaskItem) async throws {
    _ = try await store.saveTask(task)
  }

  func skip(_ task: TaskItem) {
    Task {
      do { try await store.skipOccurrence(task.id) } catch { context.toasts.show("Could not skip. \(error.localizedDescription)") }
    }
  }

  func deleteBlock(_ block: ScratchBlock) {
    Task {
      do {
        try await store.deleteBlock(block.id)
        context.toasts.show("Time block removed")
      } catch {
        context.toasts.show("Could not remove the block. \(error.localizedDescription)")
      }
    }
  }

  /// Schedules a block for a task at `start` on `date`, sized from its estimate, like dropping it on the Mac's timeline.
  func schedule(_ task: TaskItem, on date: String, at start: Int) async throws {
    let minutes = ScratchTimeline.blockMinutes(for: task.estimate)
    let end = min(24 * 60, start + minutes)
    let now = Date()
    let endTime = TaskDates.time(fromMinutes: end)
    let block = ScratchBlock(
      id: UUID().uuidString.lowercased(), taskId: task.id, date: date,
      start: TaskDates.time(fromMinutes: start), end: endTime,
      portion: ScratchTimeline.defaultPortion(blockMinutes: end - start, estimateMinutes: task.estimate?.rawValue),
      createdAt: TaskDates.isoString(now), expiresAt: ScratchTimeline.expiry(date: date, end: endTime, timeZone: context.timeZone)
    )
    try await store.saveBlock(block)
  }
}
