import SwiftUI

struct ToastPill: View {
    let toast: SageToast

    var body: some View {
        HStack(spacing: 8) {
            toastIcon
            Text(toast.message)
                .font(.subheadline)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(toast.accessibilityPrefix): \(toast.message)")
    }

    @ViewBuilder
    private var toastIcon: some View {
        switch toast.kind {
        case .progress:
            ProgressView()
                .controlSize(.small)
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .error:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        }
    }
}

extension View {
    func toastOverlay() -> some View { modifier(ToastOverlay()) }
}

private struct ToastOverlay: ViewModifier {
    @Environment(AppRouter.self) private var appRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                ZStack {
                    if let toast = appRouter.toast {
                        ToastPill(toast: toast)
                            .padding(.top, 60)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                            .task(id: toast.id) {
                                guard (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
                                AccessibilityNotification.Announcement("\(toast.accessibilityPrefix): \(toast.message)").post()
                            }
                    }
                }
                .animation(
                    reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4),
                    value: appRouter.toast == nil
                )
            }
            .sensoryFeedback(.success, trigger: appRouter.toast?.kind == .success) { _, isSuccess in isSuccess }
    }
}
