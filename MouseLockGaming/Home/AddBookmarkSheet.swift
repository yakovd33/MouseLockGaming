import SwiftUI

struct AddBookmarkSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var urlText: String
    @State private var subtitle: String

    let isEditing: Bool
    let onSave: (String, String, String) -> Void
    var onDelete: (() -> Void)? = nil

    init(
        initialTitle: String = "",
        initialURL: String = "",
        initialSubtitle: String = "",
        isEditing: Bool = false,
        onSave: @escaping (String, String, String) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        _title = State(initialValue: initialTitle)
        _urlText = State(initialValue: initialURL)
        _subtitle = State(initialValue: initialSubtitle)
        self.isEditing = isEditing
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var canSave: Bool {
        !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title (e.g. GTA: Vice City)", text: $title)
                        .textInputAutocapitalization(.words)

                    TextField("URL (e.g. https://example.com)", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Tag / Genre (e.g. FPS • WebGL)", text: $subtitle)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Bookmark Details")
                } footer: {
                    Text("Saved locally and shown in your top Custom URLs slider on the homepage.")
                }

                if let onDelete {
                    Section {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Remove Bookmark", systemImage: "trash")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Bookmark" : "Add to Bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Add") {
                        onSave(title, urlText, subtitle)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
