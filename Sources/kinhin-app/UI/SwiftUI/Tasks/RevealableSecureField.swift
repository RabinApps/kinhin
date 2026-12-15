import SwiftUI

/// A value field that is masked until the eye button is pressed, then masked again when editing ends. It is only used
/// while entering a task in the New Task sheet; saved secret values are never shown again.
struct RevealableSecureField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String

    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Spacing.xs) {
            input
                .focused($isFocused)
            Button {
                isRevealed.toggle()
                // The field swaps between SecureField and TextField, so focus it after the swap.
                Task { @MainActor in
                    await Task.yield()
                    isFocused = true
                }
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .help(isRevealed ? "Hide value" : "Show value")
            .accessibilityLabel(isRevealed ? Text("Hide value") : Text("Show value"))
        }
        .onChange(of: isFocused) { _, focused in
            guard !focused else { return }
            // Clicking the eye drops focus before its action runs. Give the action time to focus the field again
            // before hiding the value.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))  // Cancellation only skips the hide check.
                if !isFocused { isRevealed = false }
            }
        }
        .onDisappear { isRevealed = false }
    }

    @ViewBuilder
    private var input: some View {
        if isRevealed {
            TextField(placeholder, text: $text)
        } else {
            SecureField(placeholder, text: $text)
        }
    }
}
