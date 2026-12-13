import SwiftUI

struct NummusMark: View {
    var body: some View {
        NummusMonogram()
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.96, green: 0.97, blue: 1),
                        NummusTheme(colorScheme: .dark).accent,
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .frame(width: 84, height: 84)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.14, green: 0.15, blue: 0.24), .black],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 20)
            )
            .accessibilityHidden(true)
    }
}

private struct NummusMonogram: Shape {
    func path(in rect: CGRect) -> Path {
        let vertices: [CGPoint] = [
            .init(x: 0.25, y: 0.75), .init(x: 0.25, y: 0.25), .init(x: 0.35, y: 0.25),
            .init(x: 0.645, y: 0.585), .init(x: 0.645, y: 0.275), .init(x: 0.75, y: 0.215),
            .init(x: 0.75, y: 0.75), .init(x: 0.65, y: 0.75), .init(x: 0.355, y: 0.415),
            .init(x: 0.355, y: 0.69),
        ]
        return Path { path in
            path.addLines(
                vertices.map {
                    CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height)
                })
            path.closeSubpath()
        }
    }
}
