@preconcurrency import AVFoundation
import PrompterCore

/// Writes a 1080x1920 centre-cropped copy of a landscape take.
enum VerticalExporter {
    enum ExportError: Error { case noVideoTrack, cannotCreateSession, failed(String) }

    static func export(source: URL, to destination: URL, offset: Double) async throws {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideoTrack }
        let (natural, transform, duration) = try await track.load(.naturalSize, .preferredTransform, .timeRange)
        let size = natural.applying(transform)
        let srcW = abs(size.width), srcH = abs(size.height)
        let crop = CropMath.verticalCrop(width: Double(srcW), height: Double(srcH), offset: offset)
        let renderSize = CGSize(width: 1080, height: 1920)
        // Aspect-fill: the crop is a pixel or two off 9:16, so scaling by height alone leaves a black column.
        let place = CropMath.placement(of: crop, renderWidth: 1080, renderHeight: 1920)

        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        let t = transform
            .concatenating(CGAffineTransform(translationX: -CGFloat(crop.x), y: -CGFloat(crop.y)))
            .concatenating(CGAffineTransform(scaleX: CGFloat(place.scale), y: CGFloat(place.scale)))
            .concatenating(CGAffineTransform(translationX: CGFloat(place.dx), y: CGFloat(place.dy)))
        layer.setTransform(t, at: .zero)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = duration
        instruction.layerInstructions = [layer]
        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize
        composition.frameDuration = CMTime(value: 1, timescale: 30)
        composition.instructions = [instruction]

        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHEVCHighestQuality)
        else { throw ExportError.cannotCreateSession }
        session.videoComposition = composition
        try? FileManager.default.removeItem(at: destination)
        try await session.export(to: destination, as: .mov)
    }
}
