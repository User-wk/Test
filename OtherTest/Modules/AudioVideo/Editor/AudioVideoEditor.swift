//
//  AudioVideoEditor.swift
//  AudioVideo
//
//  Created by user on 2026/12/03.

import AVFoundation
import Photos
import UIKit

struct AudioVideoContent {
    let asset: AVAsset /* 当前编辑时间线的合成素材，实际为 AVComposition */
    let videoComposition: AVVideoComposition /* 合成预览使用的画面渲染规则 */
    let duration: Double /* 当前合成时间线的总时长，单位为秒 */
    
    static let empty = AudioVideoContent(asset: AVComposition(), videoComposition: AVVideoComposition(), duration: 0)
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

//MARK: -

@MainActor
protocol AudioVideoEditorDelegate: AnyObject {
    func audioVideoEditorDidChangeState(_ editor: AudioVideoEditor)
    func audioVideoEditor(_ editor: AudioVideoEditor, didAppend asset: AVAsset, duration: Double, content: AudioVideoContent)
    func audioVideoEditor(_ editor: AudioVideoEditor, didFailImport error: Error)
}

@MainActor
final class AudioVideoEditor {
    internal weak var delegate: AudioVideoEditorDelegate?

    /// 最近一次成功生成的预览内容；导出使用其中的时间线和最新编辑设置重建效果。
    internal private(set) var content: AudioVideoContent?

    internal private(set) var settings = AudioVideoEditingSettings()

    internal private(set) var progress: Double? {
        didSet {
            delegate?.audioVideoEditorDidChangeState(self)
        }
    }

    private let imageManager = PHImageManager()

    private var settingsRevision = UUID()

    /// 当前照片或普通视频请求的标识，用于在销毁时取消请求。
    /// Live Photo 使用 PHAssetResourceManager 写出资源，不通过这个标识管理。
    private var assetRequestID: PHImageRequestID = PHInvalidImageRequestID

    /// 加载时长、重建合成素材和渲染指令的准备任务。
    private var videoLoadTask: Task<Void, Never>?

    /// 将普通照片编码成视频的任务；编码成功后继续交给 videoLoadTask 准备。
    private var assetImportTask: Task<Void, Never>?

    /// 成功导入的照片视频和 Live Photo 视频文件，在编辑器存活期间保留。
    /// 合成轨道仍引用这些文件，因此不能在导入成功后立即删除。
    private var temporaryVideoURLs: [URL] = []

    /// 按播放顺序保留源片段的 AVAsset，新片段准备成功后插入开头。
    /// AVAsset 是媒体的逻辑表示，不能根据对象数量推断底层文件数量或文件格式。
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
            // Live Photo 也属于图片，必须在普通照片分支之前判断。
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

    internal func saveToPhotoLibrary() async throws {
        guard progress == nil, let content else {
            throw VideoImportError.invalidVideo
        }
        // 在第一次 await 前固定本次导出的最新设置，不依赖异步预览是否已完成。
        let settings = self.settings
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
        try await exportEditedVideo(asset: content.asset, settings: settings, to: outputURL)
        updateProgress(0.95)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
        }
        updateProgress(1)
    }
    
    /// 同步保存编辑设置，预览失败或取消时仍保留用户的最新选择。
    internal func updateSettings(_ settings: AudioVideoEditingSettings) {
        var settings = settings
        let scaleRange = AudioVideoEditingSettings.canvasContentScaleRange
        let scale = settings.canvasContentScale
        settings.canvasContentScale = scale.isFinite ? min(max(scale, scaleRange.lowerBound), scaleRange.upperBound) : AudioVideoEditingSettings.defaultCanvasContentScale
        
        let blurRange = AudioVideoEditingSettings.canvasBackgroundBlurRange
        let blur = settings.canvasBackgroundBlur
        settings.canvasBackgroundBlur = blur.isFinite ? min(max(blur, blurRange.lowerBound), blurRange.upperBound) : AudioVideoEditingSettings.defaultCanvasBackgroundBlur
        
        self.settings = settings
        settingsRevision = UUID()
    }

    /// 按当前设置重建预览；过期任务不能覆盖新设置对应的预览内容。
    internal func updateVideoComposition() async throws -> AudioVideoContent {
        guard let currentContent = content, let composition = currentContent.asset as? AVComposition else {
            throw VideoImportError.invalidVideo
        }
        let settings = self.settings
        let revision = settingsRevision
        let videoComposition = try await makeVideoComposition(for: composition,
                                                              background: settings.canvasBackground,
                                                              backgroundBlur: settings.canvasBackgroundBlur,
                                                              contentScale: settings.canvasContentScale)
        // 如果外部取消了旧的刷新任务，不再提交它的结果
        try Task.checkCancellation()
        
        guard content?.asset === currentContent.asset, settingsRevision == revision else {
            throw CancellationError()
        }
        let updatedContent = AudioVideoContent(asset: currentContent.asset,
                                               videoComposition: videoComposition,
                                               duration: currentContent.duration)
        content = updatedContent
        return updatedContent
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

    /// 按数组顺序拼接各片段的轨道，生成描述完整时间线的合成素材。
    /// 此处只安排媒体的时间范围和原始方向，统一画布由 makeVideoComposition 配置。
    private func makeVideoCompositionAsset(from assets: [AVAsset]) async throws -> AVMutableComposition {
        // AVMutableComposition 记录每段使用哪条源轨道、哪个源时间范围，以及在合成时间线上的位置。
        // 这些安排仍引用原有媒体数据，只有导出时才按时间线生成新的完整视频文件。
        // 因此，照片转换和 Live Photo 提取产生的临时文件在编辑期间需要继续保留。
        let composition = AVMutableComposition()
        // 下一个片段在合成时间线上的起始时间，随已插入片段的时长累加。
        var insertionTime = CMTime.zero
        for (index, asset) in assets.enumerated() {
            // checkCancellation() 检查当前任务，被取消时抛出 CancellationError，进入外层清理流程。
            try Task.checkCancellation()
            // load(.duration) 使用类型安全的异步属性加载，返回 CMTime，读取失败时抛出错误。
            // await 允许等待加载时挂起当前任务，避免用同步属性读取等待底层媒体解析。
            let clipDuration = try await asset.load(.duration)
            // CMTimeRange 由起始时间和持续时间组成，这里表示源素材从 0 到片段末尾的范围。
            // CMTime 用 value / timescale 表示秒数，不是直接存储一个浮点秒数。
            let timeRange = CMTimeRange(start: .zero, duration: clipDuration)
            // loadTracks 按媒体类型异步返回轨道数组；数组为空表示没有该类型轨道。
            // addMutableTrack 创建空的目标轨道；传入 Invalid 表示由系统分配合适的轨道 ID。
            // 源轨道用于读取内容，目标轨道用于安排其在新时间线上的位置，两者不是同一个对象。
            guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first,
                  let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw VideoImportError.invalidVideo
            }
            // 每段使用独立的视频轨道，避免一个轨道的方向设置覆盖其他片段。
            // insertTimeRange 的 timeRange 使用源素材坐标，at 使用目标合成时间线坐标。
            // 此处将源片段的完整范围插到 insertionTime，最初保持原始时长和播放速率。
            try videoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: insertionTime)
            // preferredTransform 是建议的显示变换，常包含拍摄方向所需的旋转和平移。
            // 复制该值只保留方向信息；后续渲染指令会显式应用变换，不会在这里重编码像素。
            videoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
            // 无音轨的素材仍可正常导入；有音轨时仅取第一个音轨。
            if let sourceAudioTrack = try await asset.loadTracks(withMediaType: .audio).first,
               let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let audioRange = try await sourceAudioTrack.load(.timeRange)
                // .timeRange 是音轨在源素材时间线上的有效范围，不保证从 0 开始或覆盖视频全长。
                // GetIntersection 求它与视频范围的交集，避免插入源音轨不存在的时间段。
                let availableRange = CMTimeRangeGetIntersection(timeRange, otherRange: audioRange)
                if availableRange.duration.seconds > 0 {
                    // 保留源音轨的起始偏移，避免将原本延迟出现的声音提前。
                    // 例如音轨在源素材第 0.2 秒才开始，就插到“片段起点 + 0.2 秒”。
                    // CMTimeAdd 对媒体时间求和，让不同时间刻度的值仍可参与运算。
                    try audioTrack.insertTimeRange(availableRange, of: sourceAudioTrack, at: CMTimeAdd(insertionTime, availableRange.start))
                }
            }
            insertionTime = CMTimeAdd(insertionTime, clipDuration)
            // 素材获取或编码占前 80%，轨道拼接映射到接下来的 15%。
            updateProgress(0.8 + Double(index + 1) / Double(assets.count) * 0.15)
        }
        return composition
    }

    private func makeVideoComposition(for composition: AVComposition, background: VideoCanvasBackground, backgroundBlur: Float, contentScale: CGFloat) async throws -> AVVideoComposition {
        var configuration = try await AVVideoComposition.Configuration(for: composition)
        // 获取时间线里所有的视频轨道
        let tracks = try await composition.loadTracks(withMediaType: .video)
        var renderSize = CGSize.zero
        var videoLayers: [CMPersistentTrackID: VideoCanvasLayer] = [:]
        let effectiveContentScale: CGFloat = contentScale
        for track in tracks {
            // 获取当前轨道的有效显示尺寸
            guard let format = try await track.load(.formatDescriptions).first else {
                throw VideoImportError.invalidVideo
            }
            // 编码帧的像素尺寸；用于校验视频尺寸，并将有效显示区域转换为归一化坐标。
            let encodedSize = CMVideoFormatDescriptionGetDimensions(format)
            // 编码帧中的有效显示区域，采用左下角为原点的坐标系；用于确定需要保留的画面范围。
            let cleanAperture = CMVideoFormatDescriptionGetCleanAperture(format, originIsAtTopLeft: false)
            // 考虑有效显示区域和像素宽高比后的显示尺寸，尚未应用轨道方向变换；用于计算画面的实际显示比例和变换后的范围。
            let presentationSize = CMVideoFormatDescriptionGetPresentationDimensions(format, usePixelAspectRatio: true, useCleanAperture: true)
            // 有效显示区域相对于编码帧的位置和尺寸比例；供合成器映射到输入图像并裁剪有效画面。
            let normalizedCleanAperture = CGRect(
                x: cleanAperture.minX / CGFloat(encodedSize.width),
                y: cleanAperture.minY / CGFloat(encodedSize.height),
                width: cleanAperture.width / CGFloat(encodedSize.width),
                height: cleanAperture.height / CGFloat(encodedSize.height)
            )
            // 轨道的首选显示变换，包含旋转、平移等信息；用于将画面调整到正确的显示方向。
            let preferredTransform = try await track.load(.preferredTransform)
            // 显示矩形应用轨道方向变换后的包围矩形；用于确定画面占用的宽高，并消除变换产生的原点偏移。
            let rect = CGRect(origin: .zero, size: presentationSize).applying(preferredTransform)
            if renderSize == .zero {
                // 所有轨道共用的输出画布尺寸；采用第一条视频轨道变换后的宽高，并向上取偶数以适配编码。
                renderSize = CGSize(width: ceil(rect.width / 2) * 2, height: ceil(rect.height / 2) * 2)
            }
            // 将当前画面完整放入画布的等比缩放比例；保证缩放后的宽高均不超过画布。
            let fitScale = min(renderSize.width / rect.width, renderSize.height / rect.height)
            // 最终缩放比例；在适配画布的基础上，应用内容缩放设置。
            let scale = fitScale * effectiveContentScale
            // 缩放后画面在画布中的水平、垂直偏移；用于将画面居中。
            let offsetX = (renderSize.width - rect.width * scale) / 2
            let offsetY = (renderSize.height - rect.height * scale) / 2
            // 从合成器归一后的显示坐标映射到画布的变换；依次校正方向、消除原点偏移、缩放并居中。
            let transform = preferredTransform
                .concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
            videoLayers[track.trackID] = VideoCanvasLayer(trackID: track.trackID,
                                                          transform: transform,
                                                          preferredTransform: preferredTransform,
                                                          normalizedCleanAperture: normalizedCleanAperture,
                                                          presentationSize: presentationSize)
        }
        guard renderSize != .zero else {
            throw VideoImportError.invalidVideo
        }
        configuration.renderSize = renderSize /* renderSize 决定输出画布的像素宽高，不是播放器视图的 point 尺寸 */
        configuration.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid /* sourceTrackIDForFrameTiming 指定用于派生帧时序的源轨道；这里不绑定任何单一源轨道 */
        configuration.frameDuration = CMTime(value: 1, timescale: 30)   /* 统一按 30 fps 渲染 */
        
        configuration.customVideoCompositorClass = VideoCanvasCompositor.self   /* 创建合成规则时，使用这个自定义的类，管线调用会向它要对应的接口*/
        
        configuration.instructions = try configuration.instructions.map { item in
            guard let instruction = item as? AVVideoCompositionInstruction else {
                throw VideoImportError.invalidVideo
            }
            let layers = try instruction.layerInstructions.map { layer in
                guard let videoLayer = videoLayers[layer.trackID] else {
                    throw VideoImportError.invalidVideo
                }
                return videoLayer
            }
            let backgroundTrackID: CMPersistentTrackID?
            if case .videoFrame = background {
                // 当前编辑器顺序拼接片段，每个时段只有一个视频图层，明确使用该片段作为背景来源。
                // 多图层同时显示时需另行指定来源，不能通过图层顺序推断。
                guard layers.count == 1 else {
                    throw VideoImportError.invalidVideo
                }
                backgroundTrackID = layers[0].trackID
            } else {
                backgroundTrackID = nil
            }
            return VideoCanvasInstruction(timeRange: instruction.timeRange,
                                          layers: layers,
                                          background: background,
                                          backgroundTrackID: backgroundTrackID,
                                          backgroundBlur: backgroundBlur)
        }
        return AVVideoComposition(configuration: configuration)
    }

    // MARK: - Import

    /// 读取普通照片并编码成静态视频，再按视频片段追加。
    /// 进度分配：图片获取 0...40%，视频编码 40%...80%，之后进入公共合成流程。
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
        // requestImage 返回 UIImage；targetSize 按像素指定，.aspectFit 保留原图比例并完整容纳画面。
        // 返回值是可取消请求的 ID；info 携带低质量标志、错误等请求状态。
        // 该 API 一般允许多次结果回调，因此下面仍检查低质量标志，不将临时缩略图送去编码。
        assetRequestID = imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { [weak self] image, info in
            // PHImageResultIsDegradedKey 为 true 表示临时低质量结果；PHImageErrorKey 携带读取错误。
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
                        // 照片解码和编码由独立的 renderer actor 执行，生成默认 3 秒片段。
                        try await PhotoVideoRenderer().writeVideo(from: image, to: url) { [weak self] progress in
                            self?.updateProgress(0.4 + progress * 0.4)
                        }
                        try Task.checkCancellation()
                        guard let self else {
                            try? FileManager.default.removeItem(at: url)
                            return
                        }
                        // 将临时文件交给准备流程，只有提交成功后才由编辑器长期保留。
                        self.prepareVideo(from: AVURLAsset(url: url), temporaryURL: url)
                    } catch {
                        // 编码失败或被取消时清理文件；取消任务不额外弹出导入错误。
                        try? FileManager.default.removeItem(at: url)
                        if !Task.isCancelled {
                            self?.finishAssetImport(with: error)
                        }
                    }
                }
            }
        }
    }

    /// 提取 Live Photo 的配对视频，不将封面照片重新编码成静态片段。
    private func loadLivePhotoVideo(from asset: PHAsset) {
        // 一个 PHAsset 可以关联多个底层资源，Live Photo 同时包含静态图片与配对视频。
        let resources = PHAssetResource.assetResources(for: asset)
        // .fullSizePairedVideo 表示 Live Photo 当前编辑后渲染的视频资源。
        // .pairedVideo 表示原始配对视频；优先使用当前版本，缺失时再回退到原始版本。
        guard let resource = (resources.first(where: { $0.type == .fullSizePairedVideo }))  ??  resources.first(where: { $0.type == .pairedVideo}) else {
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
        // writeData 将选中资源的底层数据异步写到本地文件，不重新编码该视频。
        PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { [weak self] error in
            Task { @MainActor [weak self] in
                // 异步写出期间编辑器可能已释放，此时由回调负责清理输出文件。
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

    /// 从 Photos 获取普通视频的 AVAsset，下载进度映射到导入的前 80%。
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

    /// 所有素材类型共用的提交入口：验证时长、重建轨道与渲染指令，然后发布结果。
    /// temporaryURL 非空时，成功后接管文件，失败或取消时删除文件。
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
                guard clipDuration.seconds.isFinite, clipDuration.seconds > 0 else {
                    throw VideoImportError.invalidVideo
                }
                // 使用临时数组尝试重建，准备失败前不改变已有片段列表和预览内容。
                let videoClips = [asset] + self.videoClips
                let composition = try await self.makeVideoCompositionAsset(from: videoClips)
                let videoComposition = try await self.makeVideoComposition(for: composition, background: self.settings.canvasBackground, backgroundBlur: self.settings.canvasBackgroundBlur, contentScale: self.settings.canvasContentScale)
                // 异步准备期间可能收到取消请求，提交状态前再确认一次。
                try Task.checkCancellation()
                let content = AudioVideoContent(asset: composition, videoComposition: videoComposition, duration: composition.duration.seconds)

                self.videoClips = videoClips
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

    //MARK: - Export

    /// 以当前编辑时间线为起点，复制合成结构，在副本上应用音量、静音和变速并导出 MP4。
    /// 此方法负责生成新的本地文件；相册写入和输出文件清理由 saveToPhotoLibrary 处理。
    private func exportEditedVideo(asset: AVAsset, settings: AudioVideoEditingSettings, to outputURL: URL) async throws {
        let sourceDuration = try await asset.load(.duration)
        let sourceTimeRange = CMTimeRange(start: .zero, duration: sourceDuration)

        // 输入 asset 来自 content.asset，是完整编辑时间线的 AVComposition。
        // mutableCopy 复制轨道、片段和时间映射等合成结构；副本仍读取同一批源媒体数据。
        // 例如只有一个本地 A.mp4 时，原合成与副本都可以引用它，复制结构不会新增一份 A.mp4。
        // 后续只修改副本的使用规则，保留当前预览和原合成，重复导出也不会叠加上次的效果。
        guard let composition = asset.mutableCopy() as? AVMutableComposition else {
            throw VideoImportError.invalidVideo
        }
        
        if settings.isMuted {
            for audioTrack in composition.tracks(withMediaType: .audio) {
                composition.removeTrack(audioTrack)
            }
        }

        // 在副本中统一缩放视频和保留音频的时间映射，源文件的时长和内容保持不变。
        // 例如 10 秒素材以 2 倍速导出，副本映射为 5 秒，源素材仍为 10 秒。
        let outputDuration = CMTimeMultiplyByFloat64(sourceDuration, multiplier: 1.0 / Double(settings.speed))
        composition.scaleTimeRange(sourceTimeRange, toDuration: outputDuration)

        let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
        // 变速后时段范围已经改变，需要基于缩放后的时间线重新生成渲染指令。
        exporter.videoComposition = try await makeVideoComposition(for: composition, background: settings.canvasBackground, backgroundBlur: settings.canvasBackgroundBlur, contentScale: settings.canvasContentScale)
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = composition.tracks(withMediaType: .audio).map { track in
            let parameters = AVMutableAudioMixInputParameters(track: track)
            parameters.setVolume(settings.volume, at: .zero)
            return parameters
        }
        exporter.audioMix = audioMix
        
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

        defer {
            progressTask.cancel()
        }
        // 按副本的时间映射和渲染规则读取源媒体，在 outputURL 写出应用编辑效果的新 MP4 文件。
        try await exporter.export(to: outputURL, as: .mp4)
    }
}
