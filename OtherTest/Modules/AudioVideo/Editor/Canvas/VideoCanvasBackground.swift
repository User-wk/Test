//
//  VideoCanvasBackground.swift
//  Modules
//
//  Created by user on 2026/12/08.
//

import CoreGraphics

/// 预览和导出共用的背景配置，供合成队列读取。
enum VideoCanvasBackground {
    // 保持视频默认适配尺寸，画布未覆盖的区域使用黑色。
    case none
    case solid(CGColor)
    case gradient(top: CGColor, bottom: CGColor)
    // 传入已校正方向的图像；渲染时等比铺满画布并居中裁剪。
    case image(CGImage)
    // 使用当前时刻的视频帧，随播放和拖动进度实时更新。
    case videoFrame

    var isEnabled: Bool {
        switch self {
        case .none:
            return false
        case .solid, .gradient, .image, .videoFrame:
            return true
        }
    }
}
