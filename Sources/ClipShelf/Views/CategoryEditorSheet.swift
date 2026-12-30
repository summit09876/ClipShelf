import SwiftUI

struct CategoryEditorSheet: View {
    let existingCategory: ClipCategory?
    let onSave: (String, String, CategoryColor) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var symbolName: String
    @State private var color: CategoryColor

    init(
        existingCategory: ClipCategory? = nil,
        onSave: @escaping (String, String, CategoryColor) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.existingCategory = existingCategory
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: existingCategory?.name ?? "")
        _symbolName = State(initialValue: existingCategory?.symbolName ?? "folder.fill")
        _color = State(initialValue: existingCategory?.color ?? .blue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(color.swiftUIColor.opacity(0.18))
                        Image(systemName: symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(color.swiftUIColor)
                            .clipSymbolReplaceTransition()
                    }
                    .frame(width: 28, height: 28)

                    Text(existingCategory == nil ? "New Category" : "Edit Category")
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
                TextField("e.g., Recipes, Invoices, Design Tokens", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Color")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                HStack(spacing: 9) {
                    ForEach(CategoryColor.allCases) { option in
                        Button {
                            color = option
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(option.swiftUIColor)
                                    .frame(width: 24, height: 24)
                                if color == option {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                            .overlay(
                                Circle()
                                    .stroke(color == option ? Color.primary.opacity(0.35) : Color.clear, lineWidth: 2)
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
                        let selected = symbolName == symbol
                        Button {
                            symbolName = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(selected ? .white : .primary.opacity(0.82))
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? color.swiftUIColor : Color.primary.opacity(0.06))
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
                    Button(existingCategory == nil ? "Create Category" : "Save") {
                        onSave(name, symbolName, color)
                    }
                    .clipGlassButton(prominent: true, tint: color.swiftUIColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}
