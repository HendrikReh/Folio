import CoreGraphics

/// How an EXIF orientation (1 to 8) turns a picture as stored into the picture as shown.
/// Rectangles and points are in shares of the picture, 0 … 1 from its top left.
///
/// Folio keeps faces on the picture as shown. A face region in XMP (`mwg-rs:Regions`)
/// lies on the picture as stored, before the orientation is applied: the Metadata
/// Working Group's guidelines 2.0 (section 5.9) require it, so that a region stays
/// where it was when a program changes only the orientation.
public enum ExifOrientation {
    /// Where a point of the stored picture appears on the picture as shown.
    public static func shown(_ point: CGPoint, orientation: Int) -> CGPoint {
        let (u, v) = (point.x, point.y)
        switch orientation {
        case 2: return CGPoint(x: 1 - u, y: v)
        case 3: return CGPoint(x: 1 - u, y: 1 - v)
        case 4: return CGPoint(x: u, y: 1 - v)
        // The stored picture's first row becomes the shown picture's left column.
        case 5: return CGPoint(x: v, y: u)
        // Its first row becomes the right column: turned a quarter clockwise.
        case 6: return CGPoint(x: 1 - v, y: u)
        case 7: return CGPoint(x: 1 - v, y: 1 - u)
        // Its first row becomes the left column, read from the bottom: a quarter
        // counter-clockwise.
        case 8: return CGPoint(x: v, y: 1 - u)
        default: return point
        }
    }

    /// Where a point of the picture as shown lies on the stored picture.
    public static func stored(_ point: CGPoint, orientation: Int) -> CGPoint {
        let (x, y) = (point.x, point.y)
        switch orientation {
        case 2: return CGPoint(x: 1 - x, y: y)
        case 3: return CGPoint(x: 1 - x, y: 1 - y)
        case 4: return CGPoint(x: x, y: 1 - y)
        case 5: return CGPoint(x: y, y: x)
        case 6: return CGPoint(x: y, y: 1 - x)
        case 7: return CGPoint(x: 1 - y, y: 1 - x)
        case 8: return CGPoint(x: 1 - y, y: x)
        default: return point
        }
    }

    /// A rectangle of the stored picture on the picture as shown.
    public static func shown(_ rect: CGRect, orientation: Int) -> CGRect {
        guard (2...8).contains(orientation) else { return rect }
        return mapped(rect) { shown($0, orientation: orientation) }
    }

    /// A rectangle of the picture as shown on the stored picture.
    public static func stored(_ rect: CGRect, orientation: Int) -> CGRect {
        guard (2...8).contains(orientation) else { return rect }
        return mapped(rect) { stored($0, orientation: orientation) }
    }

    /// Every orientation maps a rectangle onto a rectangle, so two opposite corners say
    /// where it goes.
    private static func mapped(_ rect: CGRect, _ map: (CGPoint) -> CGPoint) -> CGRect {
        let a = map(CGPoint(x: rect.minX, y: rect.minY))
        let b = map(CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
