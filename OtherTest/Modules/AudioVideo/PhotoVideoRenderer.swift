//
//  PhotoVideoRenderer.swift
//  OtherTest
//
//  Created by user on 2026/12/01.

import AVFoundation
import CoreVideo
import UIKit

/// 在独立 actor 上编码，避免照片解码和视频写入阻塞编辑页。
actor PhotoVideoRenderer {

    // MARK: - Properties

    internal static let defaultDuration: Double = 3

    // MARK: - Public

    internal func writeVideo(from image: UIImage, to outputURL: URL, progress: @MainActor @Sendable (Double) -> Void) async throws {
        guard image.size.width > 0, image.size.height > 0 else {
            throw PhotoVideoError.invalidImage
        }
        let scale = min(1, 1920 / max(image.size.width, image.size.height))
        let width = max(2, Int((image.size.width * scale / 2).rounded()) * 2)
        let height = max(2, Int((image.size.height * scale / 2).rounded()) * 2)
        let frame = try makeFrame(image: image, width: width, height: height)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        defer {
            if writer.status != .completed {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: outputURL)
            }
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else {
            throw PhotoVideoError.encodingFailed
        }
        // receiver 会把 input 加入 writer，异步 append 自动等待编码器可写。
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        let frameRate: Int32 = 30
        let frameCount = Int(Self.defaultDuration * Double(frameRate))
        for index in 0..<frameCount {
            try Task.checkCancellation()
            try await receiver.append(frame, with: CMTime(value: Int64(index), timescale: frameRate))
            await progress(Double(index + 1) / Double(frameCount))
        }
        writer.endSession(atSourceTime: CMTime(seconds: Self.defaultDuration, preferredTimescale: frameRate))
        receiver.finish()
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else {
            throw writer.error ?? PhotoVideoError.encodingFailed
        }
    }

    // MARK: - Private

    private func makeFrame(image: UIImage, width: Int, height: Int) throws -> CVReadOnlyPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        guard status == kCVReturnSuccess, let buffer else {
            throw PhotoVideoError.encodingFailed
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        do {
            defer {
                CVPixelBufferUnlockBaseAddress(buffer, [])
            }
            guard let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            ) else {
                throw PhotoVideoError.encodingFailed
            }
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            context.setFillColor(UIColor.black.cgColor)
            context.fill(rect)
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            // UIImage.draw 会应用照片的 EXIF 方向。
            image.draw(in: rect)
            UIGraphicsPopContext()
        }
        // 后续只读并重复编码这一帧，不在写入过程中修改像素。
        return CVReadOnlyPixelBuffer(unsafeBuffer: buffer)
    }
}

enum PhotoVideoError: LocalizedError {
    case invalidImage
    case encodingFailed
    case missingLivePhotoVideo

    // MARK: - Properties

    internal var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "无法读取照片，请重新选择。"
        case .encodingFailed:
            return "照片转换为视频失败，请重试。"
        case .missingLivePhotoVideo:
            return "无法读取 Live Photo 的视频片段。"
        }
    }
}
