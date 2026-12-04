//
//  AudioVideoEditor.swift
//  AudioVideo
//
//  Created by user on 2026/12/03.

import AVFoundation
import Photos
import UIKit

struct AudioVideoContent {
    let asset: AVAsset
    let videoComposition: AVVideoComposition
    let duration: Double
}

@MainActor
protocol AudioVideoEditorDelegate: AnyObject {
    func audioVideoEditorDidChangeState(_ editor: AudioVideoEditor)
    func audioVideoEditor(_ editor: AudioVideoEditor, didAppend asset: AVAsset, duration: Double, content: AudioVideoContent)
    func audioVideoEditor(_ editor: AudioVideoEditor, didFailImport error: Error)
}

@MainActor
final class AudioVideoEditor {

    // MARK: - Properties

    internal weak var delegate: AudioVideoEditorDelegate?

    internal private(set) var content: AudioVideoContent?

    /// nil 表示空闲，导入和保存共用同一份进度。
    internal private(set) var progress: Double? {
        didSet {
            delegate?.audioVideoEditorDidChangeState(self)
        }
    }

    private let imageManager = PHImageManager()

    private var assetRequestID: PHImageRequestID = PHInvalidImageRequestID

    private var videoLoadTask: Task<Void, Never>?

    private var assetImportTask: Task<Void, Never>?

    private var temporaryVideoURLs: [URL] = []

    private var videoClips: [AVAsset] = []

    // MARK: - Life Cycle

    deinit {
        videoLoadTask?.cancel()
        assetImportTask?.cancel()
        if assetRequestID != PHInvalidImageRequestID {
            imageManager.cancelImageRequest(assetRequestID)
        }
        temporaryVideoURLs.forEach {
            try? FileManager.default.removeItem(at: $0)
        }
    }

    // MARK: - Public

    internal func append(asset: PHAsset) {
        guard progress == nil else {
            return
        }
        progress = 0
        if asset.mediaType == .video {
            loadVideo(from: asset)
        } else if asset.mediaSubtypes.contains(.photoLive) {
            loadLivePhotoVideo(from: asset)
        } else if asset.mediaType == .image {
            loadPhotoVideo(from: asset)
        } else {
            finishAssetImport(with: VideoImportError.invalidVideo)
        }
    }

    internal func append(asset: AVAsset) {
        guard progress == nil else {
            return
        }
        progress = 0
        prepareVideo(from: asset)
    }

    internal func saveToPhotoLibrary(speed: Double, isMuted: Bool) async throws {
        guard progress == nil,
              let content else {
            throw VideoImportError.invalidVideo
        }
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("AudioVideo-Edited-\(UUID().uuidString).mp4")
        progress = 0
        defer {
            try? FileManager.default.removeItem(at: outputURL)
            progress = nil
        }
        let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard authorization == .authorized else {
            throw VideoSaveError.photoLibraryPermissionDenied
        }
        try await exportEditedVideo(asset: content.asset, speed: speed, isMuted: isMuted, to: outputURL)
        updateProgress(0.95)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
        }
        updateProgress(1)
    }

    // MARK: - Private

    private func updateProgress(_ value: Double) {
        guard let progress, value.isFinite else { return }
        let nextProgress = max(progress, min(max(value, 0), 1))
        guard nextProgress != progress else { return }
        self.progress = nextProgress
    }

    private func finishAssetImport(with error: Error) {
        progress = nil
        delegate?.audioVideoEditor(self, didFailImport: error)
    }

    private func loadPhotoVideo(from asset: PHAsset) {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.progressHandler = { [weak self] progress, _, _, _ in
            Task { @MainActor [weak self] in
                self?.updateProgress(progress * 0.4)
            }
        }
        // 导出最长边限制为 1920，避免为静态片段解码完整的超大照片。
        let scale = min(1, 1920 / Double(max(1, max(asset.pixelWidth, asset.pixelHeight))))
        let targetSize = CGSize(width: Double(asset.pixelWidth) * scale, height: Double(asset.pixelHeight) * scale)
        assetRequestID = imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { [weak self] image, info in
            guard (info?[PHImageResultIsDegradedKey] as? Bool) != true else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.assetRequestID = PHInvalidImageRequestID
                guard let image else {
                    self.finishAssetImport(with: (info?[PHImageErrorKey] as? Error) ?? PhotoVideoError.invalidImage)
                    return
                }
                self.updateProgress(0.4)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("AudioVideo-Photo-\(UUID().uuidString).mp4")
                self.assetImportTask = Task { @MainActor [weak self] in
                    do {
                        try await PhotoVideoRenderer().writeVideo(from: image, to: url) { [weak self] progress in
                            self?.updateProgress(0.4 + progress * 0.4)
                        }
                        try Task.checkCancellation()
                        guard let self else {
                            try? FileManager.default.removeItem(at: url)
                            return
                        }
                        self.prepareVideo(from: AVURLAsset(url: url), temporaryURL: url)
                    } catch {
                        try? FileManager.default.removeItem(at: url)
                        if !Task.isCancelled {
                            self?.finishAssetImport(with: error)
                        }
                    }
                }
            }
        }
    }

    private func loadLivePhotoVideo(from asset: PHAsset) {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: {
            $0.type == .fullSizePairedVideo
        }) ?? resources.first(where: {
            $0.type == .pairedVideo
        }) else {
            finishAssetImport(with: PhotoVideoError.missingLivePhotoVideo)
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AudioVideo-LivePhoto-\(UUID().uuidString).mov")
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        options.progressHandler = { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.updateProgress(progress * 0.8)
            }
        }
        PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else {
                    try? FileManager.default.removeItem(at: url)
                    return
                }
                if let error {
                    try? FileManager.default.removeItem(at: url)
                    self.finishAssetImport(with: error)
                } else {
                    self.prepareVideo(from: AVURLAsset(url: url), temporaryURL: url)
                }
            }
        }
    }

    private func loadVideo(from asset: PHAsset) {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.progressHandler = { [weak self] progress, _, _, _ in
            Task { @MainActor [weak self] in
                self?.updateProgress(progress * 0.8)
            }
        }
        assetRequestID = imageManager.requestAVAsset(forVideo: asset, options: options) { [weak self] video, _, info in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.assetRequestID = PHInvalidImageRequestID
                guard let video else {
                    self.finishAssetImport(with: (info?[PHImageErrorKey] as? Error) ?? VideoImportError.invalidVideo)
                    return
                }
                self.prepareVideo(from: video)
            }
        }
    }

    private func prepareVideo(from asset: AVAsset, temporaryURL: URL? = nil) {
        updateProgress(0.8)
        videoLoadTask = Task { @MainActor [weak self] in
            guard let self else {
                if let temporaryURL {
                    try? FileManager.default.removeItem(at: temporaryURL)
                }
                return
            }
            do {
                let clipDuration = try await asset.load(.duration)
                guard clipDuration.seconds.isFinite,
                      clipDuration.seconds > 0 else {
                    throw VideoImportError.invalidVideo
                }
                let composition = try await self.makeVideoCompositionAsset(from: self.videoClips + [asset])
                let videoComposition = try await self.makeVideoComposition(for: composition)
                try Task.checkCancellation()
                let content = AudioVideoContent(asset: composition, videoComposition: videoComposition, duration: composition.duration.seconds)
                self.videoClips.append(asset)
                if let temporaryURL {
                    self.temporaryVideoURLs.append(temporaryURL)
                }
                self.content = content
                self.updateProgress(1)
                self.progress = nil
                self.delegate?.audioVideoEditor(self, didAppend: asset, duration: clipDuration.seconds, content: content)
            } catch {
                if let temporaryURL {
                    try? FileManager.default.removeItem(at: temporaryURL)
                }
                self.progress = nil
                if !(error is CancellationError) {
                    self.delegate?.audioVideoEditor(self, didFailImport: error)
                }
            }
        }
    }

    private func makeVideoCompositionAsset(from assets: [AVAsset]) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        var insertionTime = CMTime.zero
        for (index, asset) in assets.enumerated() {
            try Task.checkCancellation()
            let clipDuration = try await asset.load(.duration)
            let timeRange = CMTimeRange(start: .zero, duration: clipDuration)
            guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first,
                  let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw VideoImportError.invalidVideo
            }
            // 每段使用独立轨道，保留各自的方向。
            try videoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: insertionTime)
            videoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
            if let sourceAudioTrack = try await asset.loadTracks(withMediaType: .audio).first,
               let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let audioRange = try await sourceAudioTrack.load(.timeRange)
                let availableRange = CMTimeRangeGetIntersection(timeRange, otherRange: audioRange)
                if availableRange.duration.seconds > 0 {
                    try audioTrack.insertTimeRange(availableRange, of: sourceAudioTrack, at: CMTimeAdd(insertionTime, availableRange.start))
                }
            }
            insertionTime = CMTimeAdd(insertionTime, clipDuration)
            updateProgress(0.8 + Double(index + 1) / Double(assets.count) * 0.15)
        }
        return composition
    }

    private func makeVideoComposition(for composition: AVComposition) async throws -> AVVideoComposition {
        var configuration = try await AVVideoComposition.Configuration(for: composition)
        let tracks = try await composition.loadTracks(withMediaType: .video)
        var renderSize = CGSize.zero
        var transforms: [CMPersistentTrackID: CGAffineTransform] = [:]
        for track in tracks {
            let naturalSize = try await track.load(.naturalSize)
            let preferredTransform = try await track.load(.preferredTransform)
            let rect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
            guard rect.width.isFinite, rect.height.isFinite,
                  rect.width > 0, rect.height > 0 else {
                throw VideoImportError.invalidVideo
            }
            if renderSize == .zero {
                // 画布跟随首段素材旋转后的方向，偶数像素兼容视频编码。
                renderSize = CGSize(width: ceil(rect.width / 2) * 2, height: ceil(rect.height / 2) * 2)
            }
            let scale = min(renderSize.width / rect.width, renderSize.height / rect.height)
            let offsetX = (renderSize.width - rect.width * scale) / 2
            let offsetY = (renderSize.height - rect.height * scale) / 2
            transforms[track.trackID] = preferredTransform
                .concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
        }
        guard renderSize != .zero else { throw VideoImportError.invalidVideo }
        configuration.renderSize = renderSize
        configuration.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
        configuration.frameDuration = CMTime(value: 1, timescale: 30)
        configuration.instructions = try configuration.instructions.map { item in
            guard let instruction = item as? AVVideoCompositionInstruction else {
                throw VideoImportError.invalidVideo
            }
            let layers = try instruction.layerInstructions.map { layer in
                guard let transform = transforms[layer.trackID] else {
                    throw VideoImportError.invalidVideo
                }
                var layerConfiguration = AVVideoCompositionLayerInstruction.Configuration(trackID: layer.trackID)
                layerConfiguration.setTransform(transform, at: instruction.timeRange.start)
                return AVVideoCompositionLayerInstruction(configuration: layerConfiguration)
            }
            return AVVideoCompositionInstruction(configuration: .init(backgroundColor: CGColor(gray: 0, alpha: 1), layerInstructions: layers, timeRange: instruction.timeRange))
        }
        return AVVideoComposition(configuration: configuration)
    }

    private func exportEditedVideo(asset: AVAsset, speed: Double, isMuted: Bool, to outputURL: URL) async throws {
        let sourceDuration = try await asset.load(.duration)
        let sourceTimeRange = CMTimeRange(start: .zero, duration: sourceDuration)

        guard let composition = asset.mutableCopy() as? AVMutableComposition else {
            throw VideoImportError.invalidVideo
        }
        if isMuted {
            for audioTrack in composition.tracks(withMediaType: .audio) {
                composition.removeTrack(audioTrack)
            }
        }

        let outputDuration = CMTimeMultiplyByFloat64(sourceDuration, multiplier: 1.0 / speed)
        composition.scaleTimeRange(sourceTimeRange, toDuration: outputDuration)

        let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
        exporter.videoComposition = try await makeVideoComposition(for: composition)
        let progressTask = Task { @MainActor [weak self] in
            for await state in exporter.states(updateInterval: 0.1) {
                guard !Task.isCancelled else { return }
                if case let .exporting(progress) = state {
                    let fraction = progress.fractionCompleted
                    guard fraction.isFinite, let self else { continue }
                    // 相册写入不提供连续进度，预留最后 5%，写入成功后再显示 100%。
                    self.updateProgress(min(max(fraction, 0), 1) * 0.95)
                }
            }
        }
        defer { progressTask.cancel() }
        try await exporter.export(to: outputURL, as: .mp4)
    }
}

private enum VideoSaveError: LocalizedError {
    case photoLibraryPermissionDenied

    var errorDescription: String? {
        switch self {
        case .photoLibraryPermissionDenied:
            return "请在系统设置中允许此 App 向相册添加照片和视频。"
        }
    }
}

private enum VideoImportError: LocalizedError {
    case invalidVideo

    var errorDescription: String? {
        "无法读取有效的视频内容，请选择其他视频。"
    }
}
