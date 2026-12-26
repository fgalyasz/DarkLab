import SwiftUI

public struct FloatingStatusToast: View {
    public let text: String?
    public let onDismiss: () -> Void

    public init(text: String?, onDismiss: @escaping () -> Void) {
        self.text = text
        self.onDismiss = onDismiss
    }

    public var body: some View {
        Group {
            if let text, !text.isEmpty {
                HStack(spacing: 8) {
                    Text(text)
                        .font(.caption)
                        .lineLimit(1)
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.caption2.bold())
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule().stroke(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.45), lineWidth: 1)
                )
                .padding(.top, 12)
                .transition(.opacity)
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(3.5))
                    if !Task.isCancelled {
                        onDismiss()
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: text)
    }
}
