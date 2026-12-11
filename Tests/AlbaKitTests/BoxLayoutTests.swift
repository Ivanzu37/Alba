import CoreGraphics
import Testing
@testable import AlbaKit

private let box = CGRect(x: 100, y: 200, width: 400, height: 300)

@Test func iconsStayInsideTheBox() {
    let points = BoxLayout.positions(count: 6, in: box, iconSize: 44)
    #expect(points.count == 6)
    for point in points {
        #expect(box.insetBy(dx: 8, dy: 0).contains(point))
        #expect(point.y > box.minY + BoxLayout.titleHeight)
    }
}

@Test func rowsFillLeftToRight() {
    let points = BoxLayout.positions(count: 5, in: box, iconSize: 44)
    #expect(points[0].y == points[1].y)
    #expect(points[0].x < points[1].x)
    #expect(points[4].y > points[0].y)
}

@Test func aSingleIconIsCentred() {
    let point = BoxLayout.positions(count: 1, in: box, iconSize: 44)[0]
    #expect(abs(point.x - box.midX) < 1)
}

@Test func capacityCountsWholeCells() {
    #expect(BoxLayout.capacity(of: box, iconSize: 44) == 8)
    #expect(BoxLayout.positions(count: 0, in: box, iconSize: 44).isEmpty)
}
