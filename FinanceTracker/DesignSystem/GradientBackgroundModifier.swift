import SwiftUI

struct GradientBackgroundModifier: ViewModifier {
    var color: Color

    func body(content: Content) -> some View {
        content.background {
            Color.sageBackground
                .overlay(alignment: .top) {
                    LinearGradient(colors: [color.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 200)
                }
                .ignoresSafeArea()
        }
    }
}

extension View {
    func gradientBackground(color: Color = .sage) -> some View {
        modifier(GradientBackgroundModifier(color: color))
    }
}
