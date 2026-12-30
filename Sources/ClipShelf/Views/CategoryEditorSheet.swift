import Foundation
import SwiftUI

@MainActor
final class CategoryEditorDraft: ObservableObject, Identifiable {
    nonisolated let id = UUID()
    let existingCategory: ClipCategory?
    @Published var name: String
    @Published var symbolName: String
    @Published var color: CategoryColor

    init(existingCategory: ClipCategory? = nil) {
        self.existingCategory = existingCategory
        self.name = existingCategory?.name ?? ""
        self.symbolName = existingCategory?.symbolName ?? "folder.fill"
        self.color = existingCategory?.color ?? .blue
    }
}

struct CategoryEditorSheet: View {
    @ObservedObject var draft: CategoryEditorDraft
    let onSave: (String, String, CategoryColor) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(draft.color.swiftUIColor.opacity(0.18))
                        Image(systemName: draft.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(draft.color.swiftUIColor)
                            .clipSymbolReplaceTransition()
                    }
                    .frame(width: 28, height: 28)

                    Text(draft.existingCategory == nil ? "New Category" : "Edit Category")
                        .font(.system(size: 15, weight: .semibold))
                }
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
                Text("Name")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                TextField("e.g., Recipes, Invoices, Design Tokens", text: $draft.name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Color")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                HStack(spacing: 9) {
                    ForEach(CategoryColor.allCases) { option in
                        Button {
                            draft.color = option
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(option.swiftUIColor)
                                    .frame(width: 24, height: 24)
                                if draft.color == option {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                            .overlay(
                                Circle()
                                    .stroke(draft.color == option ? Color.primary.opacity(0.35) : Color.clear, lineWidth: 2)
                                    .padding(-2.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(option.displayName)
                    }
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Icon")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 10), spacing: 6) {
                    ForEach(ClipCategory.availableSymbols, id: \.self) { symbol in
                        let selected = draft.symbolName == symbol
                        Button {
                            draft.symbolName = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(selected ? .white : .primary.opacity(0.82))
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? draft.color.swiftUIColor : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ClipGlassContainer(spacing: 8) {
                HStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .clipGlassButton()
                        .keyboardShortcut(.cancelAction)
                    Button(draft.existingCategory == nil ? "Create Category" : "Save") {
                        onSave(draft.name, draft.symbolName, draft.color)
                    }
                    .clipGlassButton(prominent: true, tint: draft.color.swiftUIColor)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}
