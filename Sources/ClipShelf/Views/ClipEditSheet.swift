import Foundation
import SwiftUI

@MainActor
final class ClipEditDraft: ObservableObject, Identifiable {
    nonisolated let id: UUID
    let item: ClipItem
    @Published var label: String
    @Published var text: String
    @Published var categoryID: String?

    init(item: ClipItem) {
        self.id = item.id
        self.item = item
        self.label = item.customLabel ?? ""
        self.text = item.text
        self.categoryID = item.categoryID
    }
}

struct ClipEditSheet: View {
    @ObservedObject var draft: ClipEditDraft
    let categories: [ClipCategory]
    let onSave: (String, String?, String?) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: draft.item.isImage ? "photo.badge.plus" : "square.and.pencil")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 16, weight: .semibold))
                Text(draft.item.isImage ? "Edit Image Details" : "Edit Clip")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .clipGlassButton()
                .clipCircleButtonShape()
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Label (optional)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                TextField(
                    draft.item.isImage ? "e.g., Architecture Diagram, Receipt Scan" : "e.g., API Endpoint, Office Address, Email Sign-off",
                    text: $draft.label
                )
                .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Category")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)

                Picker("Category", selection: $draft.categoryID) {
                    Text("None").tag(String?.none)
                    Divider()
                    ForEach(categories) { category in
                        Label(category.name, systemImage: category.symbolName)
                            .tag(Optional(category.id))
                    }
                }
                .labelsHidden()
            }

            if !draft.item.isImage {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Saved Text")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(draft.text.count) chars")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .clipNumericTransition()
                    }

                    if draft.item.isRichText && draft.text != draft.item.text {
                        Text("Editing text directly converts this clip to plain text.")
                            .font(.caption)
                            .foregroundColor(.orange)
                    } else if draft.item.isRichText {
                        Text("Leave text unchanged to keep original font & color formatting.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    TextEditor(text: $draft.text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .frame(minHeight: 165)
                        .padding(6)
                        .background(Color(NSColor.textBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignMetrics.cardCornerRadius, style: .continuous)
                                .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                        )
                }
            }

            ClipGlassContainer(spacing: 8) {
                HStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .clipGlassButton()
                        .keyboardShortcut(.cancelAction)
                    Button("Save Changes") {
                        onSave(draft.text, draft.label, draft.categoryID)
                    }
                    .clipGlassButton(prominent: true, tint: .accentColor)
                    .disabled(!draft.item.isImage && draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 470)
    }
}
