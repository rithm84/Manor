import ManorKit
import SwiftUI

/// A note on iPhone, read-only: its blocks drawn natively with their formatting and links, nested items indented,
/// and text selectable for copying. Writing happens on the Mac; the page updates here as it syncs.
struct NoteReaderView: View {
  let store: NotesPhoneStore
  let noteId: String

  var body: some View {
    let page = store.page(noteId)
    let rows = page.map { Self.rows(NoteDocumentCoding.blocks(from: $0.content)) } ?? []
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s2) {
        Text(page.map { $0.title.isEmpty ? "Untitled" : $0.title } ?? "Untitled")
          .font(.display(.title))
          .foregroundStyle(page?.title.isEmpty == false ? Palette.ink : Palette.inkMuted)
          .textSelection(.enabled)
          .padding(.bottom, Space.s2)
        if page == nil {
          Text("This note isn't available.").foregroundStyle(Palette.inkMuted)
        } else if rows.allSatisfy({ $0.block.isBlank }) {
          Text("This note is empty.").foregroundStyle(Palette.inkMuted)
        } else {
          ForEach(rows) { row in
            NoteBlockView(block: row.block, number: row.number)
              .padding(.leading, CGFloat(row.depth) * Space.s5)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Space.s5)
      .padding(.vertical, Space.s4)
    }
    .navigationBarTitleDisplayMode(.inline)
  }

  /// One block to draw, flattened from the tree with its nesting depth and, for numbered items, its position.
  struct Row: Identifiable {
    let block: NoteBlock
    let depth: Int
    let number: Int
    var id: String { block.id }
  }

  static func rows(_ blocks: [NoteBlock], depth: Int = 0) -> [Row] {
    var rows: [Row] = []
    var run = 0
    for block in blocks {
      run = block.kind == .numberedListItem ? run + 1 : 0
      rows.append(Row(block: block, depth: depth, number: run))
      // Columns and tabs draw their own contents as a summary; everything else shows its children nested.
      if !NoteBlockView.isSummary(block.kind) { rows += Self.rows(block.children, depth: depth + 1) }
    }
    return rows
  }
}

private extension NoteBlock {
  var isBlank: Bool { kind == .paragraph && content.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && children.isEmpty }
}

/// One block, drawn by its kind.
private struct NoteBlockView: View {
  let block: NoteBlock
  let number: Int

  /// Blocks the phone summarizes under a label instead of drawing in full.
  static func isSummary(_ kind: NoteBlockKind) -> Bool {
    switch kind {
    case .paragraph, .heading, .bulletListItem, .numberedListItem, .checkListItem, .quote, .callout, .codeBlock, .divider:
      return false
    default:
      return true
    }
  }

  var body: some View {
    switch block.kind {
    case .paragraph:
      text(.body)
    case .divider:
      Divider().padding(.vertical, Space.s2)
    case .heading:
      text(headingFont).padding(.top, Space.s2)
    case .bulletListItem:
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Text("•").foregroundStyle(Palette.inkMuted)
        text(.body)
      }
    case .numberedListItem:
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Text("\(max(number, 1)).").foregroundStyle(Palette.inkMuted).tabular()
        text(.body)
      }
    case .checkListItem:
      let checked = block.bool("checked") ?? false
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Image(systemName: checked ? "checkmark.square.fill" : "square")
          .foregroundStyle(checked ? Palette.primary : Palette.inkMuted)
          .accessibilityLabel(checked ? "Done" : "Not done")
        text(.body)
          .foregroundStyle(checked ? Palette.inkMuted : Palette.ink)
          .strikethrough(checked, color: Palette.inkMuted)
      }
    case .quote:
      HStack(spacing: Space.s3) {
        RoundedRectangle(cornerRadius: 1).fill(Palette.hairlineStrong).frame(width: 3)
        text(.body)
      }
    case .callout:
      text(.body)
        .padding(Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
    case .codeBlock:
      ScrollView(.horizontal, showsIndicators: false) {
        Text(block.content.plainText).font(.code(.callout)).foregroundStyle(Palette.ink).textSelection(.enabled)
          .padding(Space.s3)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
    default:
      summary
    }
  }

  private var headingFont: Font {
    switch Int(block.number("level") ?? 1) {
    case 1: return .display(.title2)
    case 2: return .display(.title3)
    default: return .display(.headline)
    }
  }

  private func text(_ font: Font) -> some View {
    Text(attributed(block.content.inlines ?? []))
      .font(font)
      .foregroundStyle(Palette.ink)
      .textSelection(.enabled)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Blocks the phone doesn't draw in full: their kind, and their text if they have any.
  private var summary: some View {
    VStack(alignment: .leading, spacing: Space.s1) {
      Label(label, systemImage: symbol).font(.footnote.weight(.medium)).foregroundStyle(Palette.inkMuted)
      let text = block.content.plainText
      if !text.isEmpty { Text(text).font(.callout).foregroundStyle(Palette.inkBody).lineLimit(8).textSelection(.enabled) }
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

  private var symbol: String {
    switch block.kind {
    case .table: return "tablecells"
    case .image: return "photo"
    case .video: return "play.rectangle"
    case .audio: return "waveform"
    case .file: return "doc"
    case .mathBlock: return "function"
    case .webBookmark, .webEmbed: return "link"
    default: return "rectangle.dashed"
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
