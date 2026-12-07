import AVFoundation
import SwiftUI
import UIKit

/// Records a round as a short video for sharing: the stage only, no sound, at most the first minute.
/// Frames are drawn by the same painter as the screen, into a small off-screen picture.
@MainActor
final class ClipRecorder {
    static let limit = 60.0
    /// How long to keep filming after the round ends, so the last pops land.
    static let tail = 0.7
    private static let step = 1.0 / 30

    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var url: URL?
    private var size = CGSize.zero
    private var pixels = (w: 0, h: 0)
    private var clock = 0.0, due = 0.0, last = -1.0
    private var stopAt: Double?
    private var rest = false
    private var onDone: ((URL?) -> Void)?

    var recording: Bool { writer != nil }

    private static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("poppie-clips", isDirectory: true) }

    /// Clears out clips from earlier rounds and launches.
    static func sweep() { try? FileManager.default.removeItem(at: folder) }

    /// Starts a new clip of a stage this big (in points). Any clip still being filmed is dropped.
    func start(stage: CGSize) {
        cancel()
        guard stage.width > 50, stage.height > 50 else { return }
        let scale = min(2, 960 / max(stage.width, stage.height))
        let w = Int(stage.width * scale) / 2 * 2, h = Int(stage.height * scale) / 2 * 2 // the encoder wants even sizes
        let dir = ClipRecorder.folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = dir.appendingPathComponent("poppie-clip.mp4")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let wr = try AVAssetWriter(outputURL: file, fileType: .mp4)
            let inp = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: w,
                AVVideoHeightKey: h,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_500_000]
            ])
            inp.expectsMediaDataInRealTime = true
            let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: inp, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: w,
                kCVPixelBufferHeightKey as String: h
            ])
            guard wr.canAdd(inp) else { return }
            wr.add(inp)
            guard wr.startWriting() else { return }
            wr.startSession(atSourceTime: .zero)
            writer = wr; input = inp; adaptor = ad; url = file
            size = stage; pixels = (w, h)
            clock = 0; due = 0; last = -1; stopAt = nil; rest = false; onDone = nil
        } catch {
            cancel()
        }
    }

    /// Moves the clip's clock on and, when a frame is due, films one. `draw` paints the stage at its size in points.
    func tick(_ dt: Double, draw: @escaping (GraphicsContext, CGSize) -> Void) {
        guard writer != nil else { return }
        clock += dt
        if let stop = stopAt, clock >= stop { finish(); return }
        guard clock < ClipRecorder.limit, clock >= due else { return }
        due = max(due + ClipRecorder.step, clock)
        if rest { rest = false; return } // the last frame took too long: give the game this one back
        let began = CACurrentMediaTime()
        film(draw)
        if CACurrentMediaTime() - began > 0.012 { rest = true }
    }

    private func film(_ draw: @escaping (GraphicsContext, CGSize) -> Void) {
        guard let input, let adaptor, input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool, clock > last else { return }
        let stage = size
        let renderer = ImageRenderer(content: Canvas { ctx, _ in draw(ctx, stage) }.frame(width: stage.width, height: stage.height))
        renderer.scale = CGFloat(pixels.w) / stage.width
        renderer.isOpaque = true
        guard let image = renderer.cgImage else { return }
        var made: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        let bitmap = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        if let cg = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: pixels.w, height: pixels.h, bitsPerComponent: 8,
                              bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap) {
            cg.draw(image, in: CGRect(x: 0, y: 0, width: pixels.w, height: pixels.h))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        if adaptor.append(buffer, withPresentationTime: CMTime(seconds: clock, preferredTimescale: 600)) { last = clock }
    }

    /// The round is over and worth keeping: film the tail, then hand back the file (nil if nothing was filmed).
    func keep(_ done: @escaping (URL?) -> Void) {
        guard writer != nil else { done(nil); return }
        onDone = done
        stopAt = clock + (clock >= ClipRecorder.limit ? 0 : ClipRecorder.tail)
    }

    private func finish() {
        guard let wr = writer, let file = url else { return }
        let done = onDone, filmed = last >= 0
        writer = nil; onDone = nil; stopAt = nil
        input?.markAsFinished()
        input = nil; adaptor = nil; url = nil
        wr.finishWriting {
            let ok = filmed && wr.status == .completed
            DispatchQueue.main.async { done?(ok ? file : nil) }
        }
    }

    /// Drops the clip being filmed.
    func cancel() {
        guard let wr = writer else { return }
        let file = url
        writer = nil; input = nil; adaptor = nil; url = nil; onDone = nil; stopAt = nil
        wr.cancelWriting()
        if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    }
}
