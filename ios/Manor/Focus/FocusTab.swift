import ManorKit
import SwiftUI

/// Focus: the Pomodoro timer. The shared store holds the clock (the server keeps the session's start and pauses),
/// so the countdown survives the app being closed and matches the Mac.
struct FocusTab: View {
  @Environment(AppContext.self) private var context
  @State private var showingSettings = false

  var body: some View {
    NavigationStack {
      FocusScreen(store: context.pomodoro)
        .navigationTitle("Focus")
        .accountToolbar()
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button { showingSettings = true } label: { Image(systemName: "slider.horizontal.3") }
              .accessibilityLabel("Timer preferences")
          }
        }
        .sheet(isPresented: $showingSettings) { FocusSettingsSheet(store: context.pomodoro) }
    }
  }
}

private struct FocusScreen: View {
  @Bindable var store: PomodoroStore

  private var kind: PomodoroKind { store.active?.kind ?? store.ended?.kind ?? store.next }
  private var tone: Color { kind == .focus ? Palette.primary : Palette.teal }

  var body: some View {
    ScrollView {
      VStack(spacing: Space.s8) {
        Text(statusText)
          .font(.headline)
          .foregroundStyle(tone)
          .contentTransition(.opacity)
        ring
        controls
        cycle
        if let error = store.error {
          Text(error).font(.footnote).foregroundStyle(Palette.error).multilineTextAlignment(.center)
        }
      }
      .padding(.horizontal, Space.s6)
      .padding(.vertical, Space.s6)
      .frame(maxWidth: .infinity)
    }
    .animation(Motion.base, value: store.phase)
    .sensoryFeedback(.success, trigger: store.ended?.id) { _, id in id != nil }
  }

  private var statusText: String {
    switch store.phase {
    case .idle: return "Ready to focus"
    case .running: return store.active?.kind.label ?? ""
    case .paused: return "Paused"
    case .ended: return store.ended?.kind == .focus ? "Focus complete" : "Break's over"
    }
  }

  private var remaining: Int {
    if let clock = store.clock { return clock.remainingSeconds }
    return store.settings.plannedSeconds(kind)
  }

  private var ring: some View {
    let progress = store.clock?.progress ?? (store.phase == .ended ? 1 : 0)
    return ZStack {
      Circle().stroke(Palette.surfaceSoft, lineWidth: 14)
      Circle()
        .trim(from: 0, to: progress)
        .stroke(tone, style: StrokeStyle(lineWidth: 14, lineCap: .round))
        .rotationEffect(.degrees(-90))
      VStack(spacing: Space.s1) {
        Text(Pomodoro.formatClock(remaining))
          .font(.custom("Outfit", size: 64, relativeTo: .largeTitle).weight(.semibold))
          .tabular()
          .foregroundStyle(Palette.ink)
          .contentTransition(.numericText(countsDown: true))
        if let label = store.active?.label {
          Text(label).font(.subheadline).foregroundStyle(Palette.inkMuted).lineLimit(1)
        }
      }
    }
    .frame(width: 260, height: 260)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(statusText), \(Pomodoro.formatClock(remaining)) left")
  }

  @ViewBuilder private var controls: some View {
    switch store.phase {
    case .idle:
      VStack(spacing: Space.s4) {
        TextField("What are you working on?", text: $store.draftLabel)
          .multilineTextAlignment(.center)
          .padding(Space.s3)
          .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
        Button { store.startFocusFromDraft() } label: {
          Label("Start focus", systemImage: "play.fill").frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glassProminent)
        .disabled(store.busy)
      }
    case .running, .paused:
      HStack(spacing: Space.s4) {
        Button { store.stopEarly() } label: { Label("Stop", systemImage: "stop.fill").frame(minWidth: 90, minHeight: 34) }
          .buttonStyle(.glass)
        if store.phase == .running {
          Button { store.pause() } label: { Label("Pause", systemImage: "pause.fill").frame(minWidth: 110, minHeight: 34) }
            .buttonStyle(.glassProminent)
        } else {
          Button { store.resume() } label: { Label("Resume", systemImage: "play.fill").frame(minWidth: 110, minHeight: 34) }
            .buttonStyle(.glassProminent)
        }
      }
      .disabled(store.busy)
    case .ended:
      HStack(spacing: Space.s4) {
        Button { store.acknowledge() } label: { Text("Done").frame(minWidth: 90, minHeight: 34) }
          .buttonStyle(.glass)
        Button { store.startNext() } label: {
          Label(store.next == .focus ? "Start focus" : "Start \(store.next.label.lowercased())", systemImage: "play.fill")
            .frame(minHeight: 34)
        }
        .buttonStyle(.glassProminent)
      }
      .disabled(store.busy)
    }
  }

  /// Focus sessions done today, and where the next long break falls.
  private var cycle: some View {
    let every = max(1, store.settings.longBreakEvery)
    let done = store.completedToday
    return VStack(spacing: Space.s2) {
      HStack(spacing: Space.s2) {
        ForEach(0..<every, id: \.self) { index in
          Circle().fill(index < done % every || (done > 0 && done % every == 0) ? Palette.primary : Palette.surfaceStrong)
            .frame(width: 9, height: 9)
        }
      }
      Text(done == 1 ? "1 focus session today" : "\(done) focus sessions today")
        .font(.footnote).foregroundStyle(Palette.inkMuted).tabular()
    }
    .accessibilityElement(children: .combine)
  }
}

/// The running timer above the tab bar on every tab: tap to open Focus, pause or resume in place.
struct FocusAccessory: View {
  @Environment(AppContext.self) private var context
  let open: () -> Void

  var body: some View {
    let store = context.pomodoro
    HStack(spacing: Space.s3) {
      Image(systemName: store.active?.kind == .focus ? "timer" : "cup.and.saucer")
        .foregroundStyle(store.active?.kind == .focus ? Palette.primary : Palette.teal)
      Text(context.pomodoroBadge?.text ?? "").font(.headline).tabular()
      Text(store.active?.label ?? store.active?.kind.label ?? "").font(.subheadline).foregroundStyle(Palette.inkMuted).lineLimit(1)
      Spacer(minLength: 0)
      if store.phase == .running {
        Button { store.pause() } label: { Image(systemName: "pause.fill") }.accessibilityLabel("Pause")
      } else if store.phase == .paused {
        Button { store.resume() } label: { Image(systemName: "play.fill") }.accessibilityLabel("Resume")
      }
    }
    .padding(.horizontal, Space.s4)
    .contentShape(Rectangle())
    .onTapGesture(perform: open)
  }
}

/// Session lengths and auto-start, saved to the account like the Mac's Pomodoro preferences.
private struct FocusSettingsSheet: View {
  let store: PomodoroStore
  @Environment(\.dismiss) private var dismiss
  @State private var draft = PomodoroSettings.defaults
  @State private var saving = false

  var body: some View {
    NavigationStack {
      Form {
        Section("Lengths") {
          Stepper("Focus: \(draft.focusMinutes) min", value: $draft.focusMinutes, in: 5...120, step: 5)
          Stepper("Short break: \(draft.shortBreakMinutes) min", value: $draft.shortBreakMinutes, in: 1...30)
          Stepper("Long break: \(draft.longBreakMinutes) min", value: $draft.longBreakMinutes, in: 5...60, step: 5)
          Stepper("Long break every \(draft.longBreakEvery) sessions", value: $draft.longBreakEvery, in: 2...8)
        }
        Section("Start automatically") {
          Toggle("Breaks", isOn: $draft.autoStartBreaks)
          Toggle("Focus sessions", isOn: $draft.autoStartFocus)
        }
      }
      .navigationTitle("Timer")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") {
            saving = true
            Task {
              if await store.saveSettings(draft) { dismiss() }
              saving = false
            }
          }
          .disabled(saving || draft == store.settings)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .onAppear { draft = store.settings }
  }
}
