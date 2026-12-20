import ManorKit
import SwiftUI

/// Jobs: the pipeline as stage sections or as the application flow, with listings one tap away.
struct JobsTab: View {
  @Environment(AppContext.self) private var context
  @State private var store: JobsStore?

  var body: some View {
    NavigationStack {
      Group {
        if let store { JobsScreen(store: store) } else { ProgressView() }
      }
      .accountToolbar()
    }
    .task {
      if store == nil { store = JobsStore(gateway: context.gateway, today: { [context] in context.today }) }
      store?.start()
    }
  }
}

enum JobsMode: String, CaseIterable, Identifiable {
  case board = "Board", flow = "Flow"
  var id: String { rawValue }
}

enum RoleSheet: Identifiable {
  case create
  case edit(JobRole)
  var id: String {
    switch self {
    case .create: return "create"
    case .edit(let role): return role.id
    }
  }
}

private struct JobsScreen: View {
  let store: JobsStore
  @Environment(AppContext.self) private var context
  @AppStorage("phone.jobs.mode") private var mode = JobsMode.board
  @State private var sheet: RoleSheet?
  @State private var collapsed: Set<JobColumn> = []

  var body: some View {
    Group {
      switch mode {
      case .board: board
      case .flow: JobFlowView(data: store.flowData)
      }
    }
    .navigationTitle(mode.rawValue)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker("View", selection: $mode) { ForEach(JobsMode.allCases) { Text($0.rawValue).tag($0) } }
          .pickerStyle(.segmented)
          // Sized to its labels, so the glass groups beside it keep their gap on every iPhone width.
          .fixedSize()
      }
      ToolbarItemGroup(placement: .topBarTrailing) {
        NavigationLink { ListingsView(store: store) } label: { Image(systemName: "list.bullet.rectangle") }
          .accessibilityLabel("Listings")
        Button { sheet = .create } label: { Image(systemName: "plus") }.accessibilityLabel("New role")
      }
    }
    .sheet(item: $sheet) { RoleEditorSheet(store: store, mode: $0) }
  }

  private var board: some View {
    List {
      if let error = store.loadError ?? store.persistError {
        Section { Text(error).foregroundStyle(Palette.error) }
      }
      ForEach(JobColumn.allCases) { column in
        let cards = store.columns[column] ?? []
        Section {
          if !collapsed.contains(column) {
            if cards.isEmpty { Text(column.emptyLine).font(.subheadline).foregroundStyle(Palette.inkMuted) }
            ForEach(cards) { card in
              JobRow(card: card)
                .contentShape(Rectangle())
                .onTapGesture { sheet = .edit(card.role) }
                .contextMenu { menu(card.role) }
                .swipeActions(edge: .trailing) {
                  Button(role: .destructive) { Task { await store.trash(card.role.id, toasts: context.toasts) } } label: {
                    Label("Delete", systemImage: "trash")
                  }
                }
            }
          }
        } header: {
          Button {
            withAnimation(Motion.base) {
              if collapsed.contains(column) { collapsed.remove(column) } else { collapsed.insert(column) }
            }
          } label: {
            HStack(spacing: Space.s2) {
              JobGroupLabel(text: column.label, tone: column.tone, count: cards.count)
              Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Palette.inkMuted)
                .rotationEffect(.degrees(collapsed.contains(column) ? -90 : 0))
              Spacer()
            }
          }
          .buttonStyle(.plain)
        }
      }
    }
    .listStyle(.insetGrouped)
    .refreshable { await store.reload() }
  }

  @ViewBuilder private func menu(_ role: JobRole) -> some View {
    Menu {
      ForEach(JobStage.allCases) { stage in
        if stage != role.fields.stage {
          Button(stage.label) {
            var fields = role.fields
            fields.stage = stage
            sheet = .edit(JobRole(id: role.id, fields: fields, createdAt: role.createdAt, updatedAt: role.updatedAt, revision: role.revision))
          }
        }
      }
    } label: { Label("Move to", systemImage: "arrow.right.circle") }
    if role.fields.stage == .oa && role.fields.oaCompletedDate == nil {
      Button { Task { await store.markOaDone(role.id) } } label: { Label("Mark OA done", systemImage: "checkmark.circle") }
    }
    if let url = URL(string: role.fields.postingLink), !role.fields.postingLink.isEmpty {
      Button { context.openExternal(url) } label: { Label("Open posting", systemImage: "safari") }
    }
    Divider()
    Button(role: .destructive) { Task { await store.trash(role.id, toasts: context.toasts) } } label: { Label("Delete", systemImage: "trash") }
  }
}

/// A role: company and title, and the date that matters next.
private struct JobRow: View {
  let card: JobBoardCard

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(card.role.fields.company).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
      Text(card.role.fields.role).font(.subheadline).foregroundStyle(Palette.inkBody).lineLimit(2)
      if !card.detail.isEmpty {
        Text(card.detail)
          .font(.footnote.weight(.medium))
          .foregroundStyle((card.detailTone ?? .neutral).foreground)
          .padding(.horizontal, 7).padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill((card.detailTone ?? .neutral).fill))
      }
    }
    .padding(.vertical, 2)
  }
}

private struct JobGroupLabel: View {
  let text: String
  let tone: JobTone
  let count: Int

  var body: some View {
    HStack(spacing: Space.s2) {
      Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.pillText)
        .padding(.horizontal, Space.s2).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(tone.foreground))
      Text("\(count)").font(.subheadline.weight(.medium)).foregroundStyle(Palette.inkMuted).tabular()
    }
    .textCase(nil)
  }
}

extension JobTone {
  var foreground: Color {
    switch self {
    case .today: return Palette.pillToday
    case .tomorrow: return Palette.pillTomorrow
    case .week: return Palette.pillWeek
    case .neutral: return Palette.inkBody
    case .gold: return Palette.gold
    case .plum: return Palette.thisWeekPlum
    case .success: return Palette.success
    case .info: return Palette.frozenInfo
    case .forest: return Palette.forest
    case .overdue: return Palette.pillOverdue
    }
  }

  var fill: Color {
    switch self {
    case .today: return Palette.pillTodayTint
    case .tomorrow: return Palette.pillTomorrowTint
    case .week: return Palette.pillWeekTint
    case .neutral: return Palette.surfaceSoft
    case .gold: return Palette.goldSoft
    case .plum: return Palette.thisWeekPlumTint
    case .success: return Palette.successSoft
    case .info: return Palette.frozenInfoTint
    case .forest: return Palette.forestSoft
    case .overdue: return Palette.pillOverdueTint
    }
  }
}

extension JobColumn {
  var emptyLine: String {
    switch self {
    case .toApply: return "Nothing saved"
    case .applied: return "No applications"
    case .oa: return "No assessments"
    case .interview: return "No interviews"
    case .decided: return "No decisions yet"
    }
  }
}
