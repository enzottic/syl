import SwiftUI

/// A chart bar with rounded top corners, striped while its period is in progress.
struct TrendBar: Shape {
    let striped: Bool

    func path(in rect: CGRect) -> Path {
        let bar = UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 3,
                                         bottomTrailingRadius: 3, topTrailingRadius: 8).path(in: rect)
        guard striped, !rect.isEmpty else { return bar }
        var stripes = Path()
        for x in stride(from: rect.minX - rect.height, through: rect.maxX, by: 7) {
            stripes.move(to: CGPoint(x: x, y: rect.maxY))
            stripes.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return bar.subtracting(stripes.strokedPath(StrokeStyle(lineWidth: 1.5)))
    }
}
