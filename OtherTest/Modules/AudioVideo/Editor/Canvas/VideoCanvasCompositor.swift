//
//  VideoCanvasCompositor.swift
//  Modules
//
//  Created by wk on 2026/12/8.
//

import AVFoundation
import CoreImage
import CoreVideo
import Foundation

/// 视频画布的逐帧合成器，供播放器预览和视频导出共用。
/// AVFoundation 提供当前时刻的源视频帧；这里生成背景、变换并叠加视频，最后交回合成帧
final class VideoCanvasCompositor: NSObject, AVVideoCompositing {

    private enum RenderError: LocalizedError {
        case invalidInstruction
        case invalidRenderSize
        case missingSourceFrame(CMPersistentTrackID)
        case cannotCreatePixelBuffer
        case cannotCreateGradient

        var errorDescription: String? {
            switch self {
            case .invalidInstruction:
                return "无法读取画布合成指令。"
            case .invalidRenderSize:
                return "画布尺寸无效。"
            case let .missingSourceFrame(trackID):
                return "无法读取视频轨道 \(trackID) 的画面。"
            case .cannotCreatePixelBuffer:
                return "无法创建画布输出缓冲区。"
            case .cannotCreateGradient:
                return "无法生成渐变背景。"
            }
        }
    }

    private let renderingQueue = DispatchQueue(label: "com.peachy.video.canvas.rendering", qos: .userInitiated)

    // 复用 Core Image 渲染上下文；关闭中间图像缓存，避免连续渲染时保留过多中间结果。
    private let imageContext = CIContext(options: [.cacheIntermediates: false])

    // 当前输出统一使用 sRGB，与下方不接收 HDR、广色域源帧的配置对应。
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // 告诉 AVFoundation：交给合成器的源帧需要使用每通道 8 位的 BGRA 像素格式。
    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
    }

    // 指定输出像素缓冲区的格式，并要求缓冲区能够用于 Metal 渲染。
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    }

    // 当前渲染流程按 SDR 处理，不声明能够直接处理 HDR 源帧。
    var supportsHDRSourceFrames: Bool {
        false
    }

    // 当前使用 sRGB 输出，不声明能够保留源视频的广色域。
    var supportsWideColorSourceFrames: Bool {
        false
    }

    // MARK: - AVVideoCompositing

    // AVFoundation 在输出尺寸、缓冲池等渲染环境变化时调用。
    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        // 每个请求都使用自己的 renderContext，
        // 不缓存旧的输出尺寸和缓冲池。
    }

    // 每个请求对应一个待合成的输出帧，包含该时刻的源帧、合成指令和渲染上下文。
    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        renderingQueue.async { [self] in
            autoreleasepool {
                do {
                    let buffer = try render(request)
                    // 将最终像素交还给 AVFoundation，完成当前帧请求。
                    request.finish(withComposedVideoFrame: buffer)
                } catch {
                    // 失败也必须结束请求，避免播放器或导出流程一直等待这一帧。
                    request.finish(with: error)
                }
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {
        // 当前实现不丢弃已排队请求，而是等待此前提交的请求全部完成。
        // 串行队列执行到这个空任务时，前面的请求都已通过 finish 返回结果或错误。
        renderingQueue.sync {}
    }

    // MARK: - Private

    /// 合成一帧：创建背景 → 叠加视频图层 → 适配输出尺寸 → 写入像素缓冲区。
    private func render(_ request: AVAsynchronousVideoCompositionRequest) throws -> CVPixelBuffer {
        // 自定义指令保存当前时间段的轨道 ID、各图层的变换矩阵和背景配置。
        guard let instruction = request.videoCompositionInstruction as? VideoCanvasInstruction else {
            throw RenderError.invalidInstruction
        }

        let renderContext = request.renderContext
        // canvasSize 是编辑时使用的画布尺寸，图层位置和缩放都基于这个坐标空间。
        let canvasSize = renderContext.videoComposition.renderSize
        // outputSize 是当前实际输出缓冲区的尺寸，可能因 renderScale 等设置而与画布不同。
        let outputSize = renderContext.size

        guard canvasSize.width > 0, canvasSize.height > 0, outputSize.width > 0, outputSize.height > 0 else {
            throw RenderError.invalidRenderSize
        }

        let canvasRect = CGRect(origin: .zero, size: canvasSize)
        // 先铺满画布；视频缩小后露出的区域就是这里生成的纯色、渐变或图片背景。
        var image = try makeBackground(instruction.background, bounds: canvasRect)

        // 原始 layerInstructions 的第一个图层位于最上方，因此反向遍历，从底层向上叠加。
        for layer in instruction.layers.reversed() {
            // 源帧由 AVFoundation 按当前合成时间提供，这里根据轨道 ID 获取
            guard let sourceBuffer = request.sourceFrame(byTrackID: layer.trackID) else {
                throw RenderError.missingSourceFrame(layer.trackID)
            }

            let sourceImage = try makePresentationImage(from: sourceBuffer, layer: layer)
            // 编辑器传来的矩阵包含视频方向、缩放和居中；先转换为 Core Image 的坐标约定。
            let transform = coreImageTransform(layer.transform, sourceHeight: layer.presentationSize.height, destinationHeight: canvasSize.height)
            let videoImage = sourceImage.transformed(by: transform)
            image = videoImage.composited(over: image)
        }

        // 把编辑画布映射到当前输出缓冲区，应用渲染上下文提供的缩放等变换。
        let outputTransform = coreImageTransform(renderContext.renderTransform, sourceHeight: canvasSize.height, destinationHeight: outputSize.height)
        let outputRect = CGRect(origin: .zero, size: outputSize)

        // 先裁掉超出画布的图层内容，再变换到输出坐标，最后限定实际输出范围。
        image = image.cropped(to: canvasRect)
            .transformed(by: outputTransform)
            .cropped(to: outputRect)

        // 通过当前渲染上下文申请输出缓冲区，以匹配它管理的尺寸、像素格式和缓冲池。
        guard let outputBuffer = renderContext.newPixelBuffer() else {
            throw RenderError.cannotCreatePixelBuffer
        }

        // 前面的 CIImage 操作描述图像处理步骤；这里才将合成结果实际渲染成输出像素
        imageContext.render(image, to: outputBuffer, bounds: outputRect, colorSpace: outputColorSpace)
        // 为输出帧附上 sRGB 色彩空间信息，并允许后续处理继续传递该信息。
        CVBufferSetAttachment(outputBuffer, kCVImageBufferCGColorSpaceKey, outputColorSpace, .shouldPropagate)
        return outputBuffer
    }

    /// 先裁出有效画面并校正像素宽高比，使源帧与布局计算使用相同的显示坐标。
    private func makePresentationImage(from buffer: CVPixelBuffer, layer: VideoCanvasLayer) throws -> CIImage {
        // 显式保留编码帧，在这里统一裁剪，避免依赖解码帧是否附带 clean aperture 信息。
        let image = CIImage(cvPixelBuffer: buffer, options: [.applyCleanAperture: false])
        let bounds = image.extent
        let aperture = layer.normalizedCleanAperture
        let sourceRect = CGRect(x: bounds.minX + aperture.minX * bounds.width, y: bounds.minY + aperture.minY * bounds.height, width: aperture.width * bounds.width, height: aperture.height * bounds.height)
        guard sourceRect.width > 0, sourceRect.height > 0 else {
            throw RenderError.invalidRenderSize
        }
        return image.cropped(to: sourceRect)
            .transformed(by: CGAffineTransform(translationX: -sourceRect.minX, y: -sourceRect.minY))
            .transformed(by: CGAffineTransform(scaleX: layer.presentationSize.width / sourceRect.width, y: layer.presentationSize.height / sourceRect.height))
    }

    /// 根据枚举生成背景；颜色和图片的透明区域统一叠在黑色底图上。
    private func makeBackground(_ background: VideoCanvasBackground, bounds: CGRect) throws -> CIImage {
        let blackImage = CIImage(color: .black).cropped(to: bounds)

        switch background {
        case .none:
            return blackImage
        case let .solid(color):
            // 常量颜色图像的范围无限，需要裁剪到画布大小。
            return CIImage(color: CIColor(cgColor: color)).composited(over: blackImage).cropped(to: bounds)
        case let .gradient(top, bottom):
            // Core Image 的原点在左下角，所以 maxY 对应顶部，minY 对应底部。
            guard let gradient = CIFilter(
                name: "CILinearGradient",
                parameters: [
                    "inputPoint0": CIVector(x: bounds.midX, y: bounds.maxY),
                    "inputPoint1": CIVector(x: bounds.midX, y: bounds.minY),
                    "inputColor0": CIColor(cgColor: top),
                    "inputColor1": CIColor(cgColor: bottom)
                ]
            )?.outputImage else {
                throw RenderError.cannotCreateGradient
            }
            return gradient.composited(over: blackImage).cropped(to: bounds)
        case let .image(cgImage):
            // 复用调用方传入的 CGImage，不在逐帧渲染时读取图片文件。
            let sourceImage = CIImage(cgImage: cgImage)
            let imageSize = sourceImage.extent.size
            // 使用较大的缩放比例铺满画布，超出的部分在居中后裁掉，图片不会被拉伸。
            let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
            let offsetX = bounds.midX - sourceImage.extent.midX * scale
            let offsetY = bounds.midY - sourceImage.extent.midY * scale
            let transform = CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
            return sourceImage.transformed(by: transform)
                .composited(over: blackImage)
                .cropped(to: bounds)
        }
    }

    /// 将基于左上角原点的仿射变换，换算为 Core Image 左下角原点下的等效变换。
    private func coreImageTransform(_ transform: CGAffineTransform, sourceHeight: CGFloat, destinationHeight: CGFloat) -> CGAffineTransform {
        // 第一步：把源图像的 Core Image 坐标转换为左上角原点坐标。
        // y 取反后再平移一个源图像高度，即 y' = sourceHeight - y。
        let sourceFlip = CGAffineTransform(
            a: 1, b: 0,
            c: 0, d: -1,
            tx: 0, ty: sourceHeight
        )

        // 第三步：将变换后的目标坐标转回 Core Image 坐标。
        // 这里使用目标高度，因为源视频与目标画布的高度可能不同。
        let destinationFlip = CGAffineTransform(
            a: 1, b: 0,
            c: 0, d: -1,
            tx: 0, ty: destinationHeight
        )

        // 按顺序执行：源坐标翻转 → 原有视频变换（第二步）→ 目标坐标翻转。
        // 这是同一个几何变换在两套坐标系下的换算，不是额外给视频添加上下翻转效果。
        return sourceFlip.concatenating(transform).concatenating(destinationFlip)
    }
}
