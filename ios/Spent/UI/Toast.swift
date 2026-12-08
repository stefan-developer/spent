import SwiftUI

/// A short confirmation ("Sačuvano", "Premešteno u novembar") floating above the tab bar.
struct Toast: Equatable, Identifiable {
    let id = UUID()
    let message: String
}

private struct ToastModifier: ViewModifier {
    @Binding var toast: Toast?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast {
                    Label {
                        Text(toast.message)
                    } icon: {
                        Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.brand)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .glassEffect()
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(2.4))
                        if self.toast?.id == toast.id { self.toast = nil }
                    }
                }
            }
            .animation(.spring(duration: 0.35), value: toast)
            .sensoryFeedback(.success, trigger: toast?.id) { _, new in new != nil }
    }
}

extension View {
    func toast(_ toast: Binding<Toast?>) -> some View { modifier(ToastModifier(toast: toast)) }
}
