//
//  VideoCanvasInstruction.swift
//  Modules
//
//  Created by wk on 2026/12/8.
//

import AVFoundation

struct VideoCanvasLayer {
    let trackID: CMPersistentTrackID

    let transform: CGAffineTransform

    // 源视频的显示方向，不包含前景的缩放和居中变换。
    let preferredTransform: CGAffineTransform

    // 编码帧中的有效区域，使用左下角原点的 0...1 坐标，适配解码帧实际尺寸。
    let normalizedCleanAperture: CGRect

    // 已校正像素宽高比、尚未应用拍摄方向的显示尺寸。
    let presentationSize: CGSize
}

final class VideoCanvasInstruction: NSObject, AVVideoCompositionInstructionProtocol {

    let layers: [VideoCanvasLayer]
    
    let background: VideoCanvasBackground

    // 视频帧背景的来源轨道，必须包含在 layers 中；其他背景类型不使用。
    let backgroundTrackID: CMPersistentTrackID?

    let backgroundBlur: Float
    
    // MARK: - AVVideoCompositionInstructionProtocol
    
    let timeRange: CMTimeRange

    let enablePostProcessing = true

    let containsTweening: Bool
    
    var requiredSourceTrackIDs: [NSValue]? {
        layers.map { NSNumber(value: $0.trackID) }
    }

    let passthroughTrackID = kCMPersistentTrackID_Invalid
    
    //MARK: - init

    init(timeRange: CMTimeRange, layers: [VideoCanvasLayer], background: VideoCanvasBackground, backgroundTrackID: CMPersistentTrackID?, backgroundBlur: Float, containsTweening: Bool = false) {
        self.timeRange = timeRange
        self.layers = layers
        self.background = background
        self.backgroundTrackID = backgroundTrackID
        self.backgroundBlur = backgroundBlur
        self.containsTweening = containsTweening
        super.init()
    }
}
