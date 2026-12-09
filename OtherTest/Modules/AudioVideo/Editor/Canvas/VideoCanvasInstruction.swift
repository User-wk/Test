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

    // 编码帧中的有效区域，使用左下角原点的 0...1 坐标，适配解码帧实际尺寸。
    let normalizedCleanAperture: CGRect

    // 已校正像素宽高比、尚未应用拍摄方向的显示尺寸。
    let presentationSize: CGSize
}

final class VideoCanvasInstruction: NSObject, AVVideoCompositionInstructionProtocol {

    let layers: [VideoCanvasLayer]
    
    let background: VideoCanvasBackground
    
    let timeRange: CMTimeRange

    let enablePostProcessing = true

    let containsTweening = false
    
    var requiredSourceTrackIDs: [NSValue]? {
        layers.map { NSNumber(value: $0.trackID) }
    }

    let passthroughTrackID = kCMPersistentTrackID_Invalid

    init(timeRange: CMTimeRange, layers: [VideoCanvasLayer], background: VideoCanvasBackground) {
        self.timeRange = timeRange
        self.layers = layers
        self.background = background
        super.init()
    }
}
