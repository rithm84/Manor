import ManorKit
import SwiftUI

/// A role's details as a sheet: who, what, where, its stage, and the dates the stage tracks.
struct RoleEditorSheet: View {
  let store: JobsStore
  let mode: RoleSheet
  @Environment(\.dismiss) private var dismiss
  @State private var fields = JobRoleFields.empty()
  @State private var baseline = JobRoleFields.empty()
  @State private var saving = false
  @State private var error: String?

  private var editing: JobRole? { if case .edit(let role) = mode { return role } else { return nil } }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          labeled("Company", $fields.company, prompt: "Required")
          labeled("Role", $fields.role, prompt: "Required")
          labeled("Location", $fields.location, prompt: "Optional")
          labeled("Link", $fields.postingLink, prompt: "Posting URL")
            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        Section {
          Picker("Stage", selection: $fields.stage) {
            ForEach(JobStage.allCases) { Text($0.label).tag($0) }
          }
          dateRow("Applied", \.appliedDate)
          if [.oa, .interview1, .interview2, .interview3, .offer, .rejected].contains(fields.stage) {
            dateRow("OA due", \.oaDueDate)
            dateRow("OA done", \.oaCompletedDate)
          }
          if [.interview1, .interview2, .interview3, .offer, .rejected].contains(fields.stage) {
            dateRow("Interview 1", \.interview1Date)
          }
          if [.interview2, .interview3, .offer, .rejected].contains(fields.stage) { dateRow("Interview 2", \.interview2Date) }
          if [.interview3, .offer, .rejected].contains(fields.stage) { dateRow("Interview 3", \.interview3Date) }
          if [.offer, .rejected].contains(fields.stage) { dateRow("Decision", \.decisionDate) }
        }
        if let error { Section { Text(error).foregroundStyle(Palette.error) } }
      }
      .navigationTitle(editing == nil ? "New role" : fields.company.isEmpty ? "Role" : fields.company)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(editing == nil ? "Add" : "Save") { save() }
            .disabled(saving || fields.company.trimmingCharacters(in: .whitespaces).isEmpty || (editing != nil && fields == baseline && editing?.fields == fields))
        }
      }
      .interactiveDismissDisabled(fields != baseline)
    }
    .onAppear {
      if let editing {
        fields = editing.fields
        baseline = store.role(editing.id)?.fields ?? editing.fields
      }
    }
  }

  /// A date the stage tracks: off until set, then a date picker.
  /// A text field with its name beside it, so filled-in fields still say what they hold.
  private func labeled(_ title: String, _ text: Binding<String>, prompt: String) -> some View {
    LabeledContent(title) {
      TextField(title, text: text, prompt: Text(prompt)).multilineTextAlignment(.trailing)
    }
  }

  private func dateRow(_ title: String, _ key: WritableKeyPath<JobRoleFields, String?>) -> some View {
    let isSet = Binding(get: { fields[keyPath: key] != nil }, set: { on in
      fields[keyPath: key] = on ? LocalDate.string(from: Date(), in: .current) : nil
    })
    let date = Binding(get: { fields[keyPath: key].flatMap { LocalDate.date(from: $0, in: .current) } ?? Date() },
                       set: { fields[keyPath: key] = LocalDate.string(from: $0, in: .current) })
    return VStack(alignment: .leading) {
      Toggle(title, isOn: isSet)
      if isSet.wrappedValue { DatePicker(title, selection: date, displayedComponents: .date).labelsHidden() }
    }
  }

  private func save() {
    saving = true
    error = nil
    Task {
      defer { saving = false }
      do {
        if let editing {
          try await store.save(roleId: editing.id, fields: fields, expectedRevision: store.role(editing.id)?.revision ?? editing.revision)
        } else {
          try await store.create(fields)
        }
        dismiss()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}
