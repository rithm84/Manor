import ManorKit
import SwiftUI

/// A note on iPhone: its blocks drawn natively, with the title and plain text blocks editable in place. Blocks
/// with formatting, links, or structure the phone doesn't edit (tables, columns, embeds) show read-only and are
/// saved unchanged. Edits save a moment after typing stops, through the same protected drafts as the Mac.
struct NoteEditorView: View {
  let store: NotesPhoneStore
  let noteId: String
  @State private var title = ""
  @State private var blocks: [NoteBlock] = []
  @State private var loaded = false
  @State private var saveTask: Task<Void, Never>?
  @State private var saving = false
  @FocusState private var focused: String?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s2) {
        TextField("Untitled", text: $title, axis: .vertical)
          .font(.display(.title))
          .foregroundStyle(Palette.ink)
          .focused($focused, equals: "title")
          .onChange(of: title) { _, _ in scheduleSave() }
          .padding(.bottom, Space.s2)
        ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
          BlockView(block: binding(block.id), number: number(at: index), focused: $focused, onChange: scheduleSave)
            .contextMenu { blockMenu(block) }
        }
        Button {
          let paragraph = NoteSchema.paragraph()
          blocks.append(paragraph)
          focused = paragraph.id
          scheduleSave()
        } label: {
          Label("Add text", systemImage: "plus").font(.subheadline).foregroundStyle(Palette.inkMuted)
        }
        .padding(.top, Space.s2)
      }
      .padding(.horizontal, Space.s5)
      .padding(.vertical, Space.s4)
    }
    .scrollDismissesKeyboard(.interactively)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        if saving { ProgressView() }
      }
      ToolbarItemGroup(placement: .keyboard) {
        Menu {
          ForEach(Self.textKinds, id: \.label) { kind in
            Button(kind.label) { turn(focusedBlockId, into: kind.kind, props: kind.props) }
          }
        } label: { Label("Turn into", systemImage: "textformat") }
        .disabled(focusedBlockId == nil)
        Spacer()
        Button { focused = nil } label: { Image(systemName: "keyboard.chevron.compact.down") }
          .accessibilityLabel("Hide keyboard")
      }
    }
    .onAppear(perform: load)
    .onDisappear { saveNow() }
  }

  private var focusedBlockId: String? {
    guard let focused, focused != "title" else { return nil }
    return focused
  }

  private func load() {
    guard !loaded, let page = store.page(noteId) else { return }
    title = page.title
    blocks = NoteDocumentCoding.blocks(from: page.content)
    if blocks.isEmpty { blocks = [NoteSchema.paragraph()] }
    loaded = true
    if page.title.isEmpty { focused = "title" }
  }

  private func binding(_ id: String) -> Binding<NoteBlock> {
    Binding(
      get: { blocks.first { $0.id == id } ?? NoteSchema.paragraph() },
      set: { new in if let index = blocks.firstIndex(where: { $0.id == id }) { blocks[index] = new } }
    )
  }

  /// A numbered item's position in its run of numbered items.
  private func number(at index: Int) -> Int {
    var count = 1
    var cursor = index - 1
    while cursor >= 0, blocks[cursor].kind == .numberedListItem { count += 1; cursor -= 1 }
    return count
  }

  @ViewBuilder private func blockMenu(_ block: NoteBlock) -> some View {
    if BlockView.isEditable(block) {
      Menu {
        ForEach(Self.textKinds, id: \.label) { kind in
          Button(kind.label) { turn(block.id, into: kind.kind, props: kind.props) }
        }
      } label: { Label("Turn into", systemImage: "textformat") }
    }
    Button(role: .destructive) {
      blocks.removeAll { $0.id == block.id }
      if blocks.isEmpty { blocks = [NoteSchema.paragraph()] }
      scheduleSave()
    } label: { Label("Delete block", systemImage: "trash") }
  }

  static let textKinds: [(label: String, kind: NoteBlockKind, props: [String: JSONValue])] = [
    ("Text", .paragraph, [:]),
    ("Heading 1", .heading, ["level": 1]),
    ("Heading 2", .heading, ["level": 2]),
    ("Heading 3", .heading, ["level": 3]),
    ("Bulleted list", .bulletListItem, [:]),
    ("Numbered list", .numberedListItem, [:]),
    ("To-do", .checkListItem, ["checked": false]),
    ("Quote", .quote, [:]),
  ]

  private func turn(_ id: String?, into kind: NoteBlockKind, props: [String: JSONValue]) {
    guard let id, let index = blocks.firstIndex(where: { $0.id == id }) else { return }
    var block = blocks[index]
    let text = block.content.plainText
    var next = NoteSchema.block(kind, content: .inline(text.isEmpty ? [] : [.text(NoteTextRun(text))]))
    next.id = block.id
    for (key, value) in props { next.props[key] = value }
    block = next
    blocks[index] = block
    scheduleSave()
  }

  private func scheduleSave() {
    guard loaded else { return }
    saveTask?.cancel()
    saveTask = Task {
      try? await Task.sleep(for: .milliseconds(900))
      guard !Task.isCancelled else { return }
      await save()
    }
  }

  private func saveNow() {
    guard loaded else { return }
    saveTask?.cancel()
    Task { await save() }
  }

  private func save() async {
    guard let page = store.page(noteId) else { return }
    let current = NoteDocumentCoding.json(from: blocks)
    guard title != page.title || current != page.content else { return }
    saving = true
    await store.save(id: noteId, title: title, blocks: blocks)
    saving = false
  }
}

/// One block, drawn by its kind. Plain text blocks edit in place; the rest read only.
private struct BlockView: View {
  @Binding var block: NoteBlock
  let number: Int
  var focused: FocusState<String?>.Binding
  let onChange: () -> Void

  /// Text blocks whose content is plain runs only: editing them as plain text loses nothing.
  static func isEditable(_ block: NoteBlock) -> Bool {
    switch block.kind {
    case .paragraph, .heading, .bulletListItem, .numberedListItem, .checkListItem, .quote, .callout:
      guard let inlines = block.content.inlines ?? (block.content == .absent ? [] : nil) else { return false }
      return inlines.allSatisfy { if case .text(let run) = $0 { return run.styles.isPlain } else { return false } }
    case .codeBlock:
      return true
    default:
      return false
    }
  }

  var body: some View {
    switch block.kind {
    case .paragraph:
      textBlock(font: .body, prompt: "Write something")
    case .divider:
      Divider().padding(.vertical, Space.s2)
    case .heading:
      textBlock(font: headingFont)
        .padding(.top, Space.s2)
    case .bulletListItem:
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Text("•").foregroundStyle(Palette.inkMuted)
        textBlock(font: .body)
      }
      .padding(.leading, indent)
    case .numberedListItem:
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Text("\(number).").foregroundStyle(Palette.inkMuted).tabular()
        textBlock(font: .body)
      }
      .padding(.leading, indent)
    case .checkListItem:
      let checked = block.bool("checked") ?? false
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Button {
          block.props["checked"] = .bool(!checked)
          onChange()
        } label: {
          Image(systemName: checked ? "checkmark.square.fill" : "square")
            .foregroundStyle(checked ? Palette.primary : Palette.inkMuted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(checked ? "Mark not done" : "Mark done")
        textBlock(font: .body)
          .foregroundStyle(checked ? Palette.inkMuted : Palette.ink)
          .strikethrough(checked)
      }
      .padding(.leading, indent)
    case .quote:
      HStack(spacing: Space.s3) {
        RoundedRectangle(cornerRadius: 1).fill(Palette.hairlineStrong).frame(width: 3)
        textBlock(font: .body)
      }
    case .callout:
      textBlock(font: .body)
        .padding(Space.s3)
        .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
    case .codeBlock:
      codeBlock
    default:
      readOnly
    }
  }

  private var indent: CGFloat { 0 }

  private var headingFont: Font {
    switch Int(block.number("level") ?? 1) {
    case 1: return .display(.title2)
    case 2: return .display(.title3)
    default: return .display(.headline)
    }
  }

  @ViewBuilder private func textBlock(font: Font, prompt: String = "") -> some View {
    if Self.isEditable(block) {
      TextField(prompt, text: plainText, axis: .vertical)
        .font(font)
        .foregroundStyle(Palette.ink)
        .focused(focused, equals: block.id)
    } else {
      Text(attributed(block.content.inlines ?? [])).font(font).foregroundStyle(Palette.ink)
        .textSelection(.enabled)
    }
  }

  private var plainText: Binding<String> {
    Binding(
      get: { block.content.plainText },
      set: { text in
        block.content = .inline(text.isEmpty ? [] : [.text(NoteTextRun(text))])
        onChange()
      }
    )
  }

  private var codeBlock: some View {
    TextField("", text: Binding(
      get: { block.content.plainText },
      set: { text in
        // Code keeps unstyled text, as the Mac editor stores it.
        block.content = .plain(text)
        onChange()
      }), axis: .vertical)
      .font(.code(.callout))
      .padding(Space.s3)
      .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
      .focused(focused, equals: block.id)
  }

  /// Blocks the phone shows but doesn't edit: their text, if any, under a quiet label.
  private var readOnly: some View {
    VStack(alignment: .leading, spacing: Space.s1) {
      Label(label, systemImage: "rectangle.dashed").font(.footnote.weight(.medium)).foregroundStyle(Palette.inkMuted)
      let text = block.content.plainText
      if !text.isEmpty { Text(text).font(.callout).foregroundStyle(Palette.inkBody).lineLimit(8) }
    }
    .padding(Space.s3)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Palette.hairline))
  }

  private var label: String {
    switch block.kind {
    case .table: return "Table"
    case .image: return "Image"
    case .video: return "Video"
    case .audio: return "Audio"
    case .file: return "File"
    case .mathBlock: return "Equation"
    case .alfred: return "Alfred"
    case .diagram: return "Diagram"
    case .twoColumns, .columnList, .column, .noteColumn: return "Columns"
    case .documentTabs, .documentTab: return "Tabs"
    case .toggleListItem: return "Toggle"
    case .webBookmark, .webEmbed: return "Web link"
    case .tableOfContents: return "Table of contents"
    default: return "Block"
    }
  }

  /// Inline runs as styled text: bold, italic, underline, strikethrough, code, and links.
  private func attributed(_ inlines: [NoteInline]) -> AttributedString {
    var result = AttributedString()
    for inline in inlines {
      switch inline {
      case .text(let run):
        result += styled(run)
      case .link(let href, let runs, _):
        var part = AttributedString()
        for run in runs { part += styled(run) }
        part.link = URL(string: href)
        part.foregroundColor = Palette.link
        result += part
      default:
        result += AttributedString(inline.plainText)
      }
    }
    return result
  }

  private func styled(_ run: NoteTextRun) -> AttributedString {
    var part = AttributedString(run.text)
    var intent: InlinePresentationIntent = []
    if run.styles.bold { intent.insert(.stronglyEmphasized) }
    if run.styles.italic { intent.insert(.emphasized) }
    if run.styles.code { intent.insert(.code) }
    if run.styles.strike { intent.insert(.strikethrough) }
    if !intent.isEmpty { part.inlinePresentationIntent = intent }
    if run.styles.underline { part.underlineStyle = .single }
    return part
  }
}
