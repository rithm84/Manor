import AppKit
import ManorKit

/// Keyboard handling when whole blocks are selected.
extension NoteEditorController {
  func handleBlockSelectionKey(_ event: NSEvent) -> Bool {
    if handlePreviewKey(event) { return true }
    let ids = selectedBlockIDs
    guard !ids.isEmpty else { return false }
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    let items = navigableItems
    switch event.keyCode {
    case 53:
      if stopAllAlfred() { return true }
      clearBlockSelection()
      return true
    case 51, 117:
      if isEditable { deleteBlocks(ids) }
      return true
    case 36, 76:
      if let first = ids.first, let block = blocks.block(id: first) {
        if block.kind == .mathBlock { setMathEditing(first, true) } else { focus(first, at: .end) }
      }
      return true
    case 48:
      guard isEditable else { return true }
      if flags.contains(.shift) { outdent(ids) } else { indent(ids) }
      return true
    case 126, 125:
      let up = event.keyCode == 126
      if flags.contains(.command) && flags.contains(.shift) { if isEditable { moveVertically(ids, up: up) }; return true }
      let anchor = up ? ids.first : ids.last
      guard let anchor, let index = items.firstIndex(where: { $0.id == anchor }) else { return true }
      let nextIndex = index + (up ? -1 : 1)
      guard items.indices.contains(nextIndex) else { return true }
      let next = items[nextIndex].id
      if flags.contains(.shift) {
        let all = up ? [next] + ids : ids + [next]
        setBlockSelection(blocks.outermost(Set(all)).map(\.id))
      } else {
        setBlockSelection([next])
      }
      if let item = canvas?.item(next) { canvas?.scrollToVisible(item.frame.insetBy(dx: 0, dy: -40)) }
      return true
    default:
      return false
    }
  }

  func handleBlockSelectionKeyEquivalent(_ event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard flags.contains(.command) else { return false }
    let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
    let ids = selectedBlockIDs
    switch (key, flags.subtracting(.command)) {
    case ("z", []): undo(); return true
    case ("z", .shift): redo(); return true
    case ("a", []): selectAllBlocks(from: nil); return true
    case ("c", []): copySelectedBlocks(cut: false); return true
    case ("x", []) where isEditable: copySelectedBlocks(cut: true); return true
    case ("v", []) where isEditable: pasteAfterSelectedBlocks(); return true
    case ("d", []) where isEditable && !ids.isEmpty: duplicate(ids); return true
    case ("j", []) where AlfredBridge.shared.isEnabled && isEditable && !ids.isEmpty: askAlfredAboutBlocks(ids); return true
    case ("f", []): openFind(); return true
    default: break
    }
    if isEditable, !ids.isEmpty, flags == [.command, .option], let digit = Int(key) {
      let kinds: [Int: NoteBlockKind] = [0: .paragraph, 1: .heading, 2: .heading, 3: .heading, 4: .checkListItem, 5: .bulletListItem, 6: .numberedListItem, 7: .toggleListItem, 8: .codeBlock]
      guard let kind = kinds[digit] else { return false }
      turnInto(ids, kind, props: kind == .heading ? ["level": .number(Double(digit))] : [:])
      return true
    }
    return false
  }
}
