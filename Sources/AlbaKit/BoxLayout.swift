import CoreGraphics

/// Where desktop icons go inside a box: a centred grid of cells, filled row by
/// row below the box title. Points are icon centres in screen points from the top left,
/// the way Finder's "desktop position" counts them.
public enum BoxLayout {
    public static let titleHeight: CGFloat = 36

    public static func positions(count: Int, in box: CGRect, iconSize: CGFloat) -> [CGPoint] {
        guard count > 0 else { return [] }
        let cell = CGSize(width: iconSize + 52, height: iconSize + 44)
        let content = CGRect(x: box.minX + 8, y: box.minY + titleHeight,
                             width: max(box.width - 16, cell.width), height: box.height - titleHeight - 8)
        let columns = max(1, Int(content.width / cell.width))
        let used = min(columns, count)
        let left = content.minX + (content.width - CGFloat(used) * cell.width) / 2
        return (0..<count).map { index in
            let column = index % columns
            let row = index / columns
            return CGPoint(x: left + cell.width * (CGFloat(column) + 0.5),
                           y: content.minY + cell.height * CGFloat(row) + iconSize / 2 + 6)
        }
    }

    /// How many icons fit without spilling below the box.
    public static func capacity(of box: CGRect, iconSize: CGFloat) -> Int {
        let cell = CGSize(width: iconSize + 52, height: iconSize + 44)
        let columns = max(1, Int((box.width - 16) / cell.width))
        let rows = max(0, Int((box.height - titleHeight - 8) / cell.height))
        return columns * rows
    }
}
