/// Geometry for the 9:16 vertical copy (pure, platform independent).
public struct CropRect: Equatable, Sendable {
    public var x: Double, y: Double, width: Double, height: Double
}

/// How a crop rect is drawn into the render frame: scale it, then shift it by (dx, dy).
public struct CropPlacement: Equatable, Sendable {
    public var scale: Double, dx: Double, dy: Double
}

public enum CropMath {
    /// Largest 9:16 rect inside a `width`x`height` frame, horizontally offset by `offset` in -1...1 (0 = centred).
    /// Width is rounded down to an even number of pixels.
    public static func verticalCrop(width: Double, height: Double, offset: Double = 0) -> CropRect {
        var w = (height * 9 / 16).rounded(.down)
        var h = height
        if w > width { w = width; h = (width * 16 / 9).rounded(.down) }
        w -= w.truncatingRemainder(dividingBy: 2)
        let free = width - w
        let clamped = min(max(offset, -1), 1)
        let x = (free / 2 * (1 + clamped)).rounded(.down)
        return CropRect(x: x, y: ((height - h) / 2).rounded(.down), width: w, height: h)
    }

    /// Where the 9:16 copy's crop falls on the live preview, as fractions of the preview width (x of the left edge,
    /// width). The preview is selfie-mirrored while the recording is not, so a mirrored preview shows it flipped.
    public static func previewGuide(sourceWidth: Double, sourceHeight: Double, offset: Double,
                                    mirrored: Bool) -> (x: Double, width: Double) {
        let crop = verticalCrop(width: sourceWidth, height: sourceHeight, offset: offset)
        let x = crop.x / sourceWidth, w = crop.width / sourceWidth
        return (mirrored ? 1 - x - w : x, w)
    }

    /// Aspect-fill placement of `crop` in a `renderWidth`x`renderHeight` frame. Because the crop's width is
    /// rounded to whole pixels it is rarely exactly 9:16; filling (and trimming the overflow evenly) means the
    /// render frame is always covered, with no black line at an edge.
    public static func placement(of crop: CropRect, renderWidth: Double = 1080, renderHeight: Double = 1920) -> CropPlacement {
        let scale = max(renderWidth / crop.width, renderHeight / crop.height)
        return CropPlacement(scale: scale, dx: (renderWidth - crop.width * scale) / 2,
                             dy: (renderHeight - crop.height * scale) / 2)
    }
}
