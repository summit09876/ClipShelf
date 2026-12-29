import SwiftUI

struct ClipEditSheet: View {
    let item: ClipItem
    let onSave: (String, String?) -> Void
    let onCancel: () -> Void

    @State private var label: String
    @State private var text: String

    init(item: ClipItem, onSave: @escaping (String, String?) -> Void, onCancel: @escaping () -> Void) {
        self.item = item
        self.onSave = onSave
        self.onCancel = onCancel
        _label = State(initialValue: item.customLabel ?? "")
        _text = State(initialValue: item.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "square.and.pencil")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 16, weight: .semibold))
                Text("Edit Clip")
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
                TextField("e.g., API Endpoint, Office Address, Email Sign-off", text: $label)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Saved Text")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(text.count) chars")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .clipNumericTransition()
                }

                TextEditor(text: $text)
                    .font(.system(size: 12.5, design: .monospaced))
                    .frame(minHeight: 175)
                    .padding(6)
                    .background(Color(NSColor.textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.cardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignMetrics.cardCornerRadius, style: .continuous)
                            .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                    )
            }

            ClipGlassContainer(spacing: 8) {
                HStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .clipGlassButton()
                        .keyboardShortcut(.cancelAction)
                    Button("Save Changes") {
                        onSave(text, label)
                    }
                    .clipGlassButton(prominent: true, tint: .accentColor)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 470)
    }
}
