//
//  TimelineView.swift
//  OtherTest
//
//  Created by wk on 2026/11/30.
//

import UIKit

public final class TimelineView: UIView {
    
    private var duration: Double = 0
    
    private var pointsPerSecond: CGFloat = 0 // 每秒对应的水平距离，等于视频条总宽度除以总时长
    
    private var zeroPosition: CGFloat = 0 // 视频 0 秒在时间条中的 x；滚动越靠后，该值越向左，可能小于 0。
    
    private var fadeBoundary: CGFloat = 0 // 总时间遮挡层的右边缘 x；该位置左侧完全隐藏，右侧开始渐隐过渡。

    private var lastFadeMaskBounds: CGRect?

    private var lastFadeMaskStart: CGFloat?
    
    private let leadingFadeWidth: CGFloat = 24 // 渐隐区宽度为 24 point；加大可让淡出更缓，减小则更接近硬裁剪。
    
    private let labelFont = UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium) // 数字使用等宽字体，便于稳定测量时间文字宽度。

    private lazy var leadingFadeMaskLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.startPoint = CGPoint(x: 0, y: 0.5)
        layer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.colors = [
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor
        ]
        return layer
    }()
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        updateFadeMask()
    }

    public func update(duration: Double, videoStripWidth: CGFloat, zeroPosition: CGFloat, fadeBoundary: CGFloat) {
        self.duration = duration
        self.zeroPosition = zeroPosition
        self.fadeBoundary = fadeBoundary
        pointsPerSecond = duration > 0 && duration.isFinite ? videoStripWidth / CGFloat(duration) : 0
        updateFadeMask()
        setNeedsDisplay()
    }

    public override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard duration > 0, duration.isFinite, pointsPerSecond > 0, bounds.width > 0 else { return } // 没有有效时长、比例或宽度时不生成刻度。

        let attributes: [NSAttributedString.Key: Any] = [
            .font: labelFont,
            .foregroundColor: UIColor.secondaryLabel
        ]
        let total = Int(duration.rounded(.down))
        let sample = String(format: "%02d:%02d", total / 60, total % 60) as NSString // 用总时长作为测量样本，考虑长视频分钟数增加带来的文字宽度。
        let maximumLabelWidth = ceil(sample.size(withAttributes: attributes).width) + 2
        
        let halfLabelWidth = maximumLabelWidth / 2 // 刻度文字以时间位置居中，需要半宽来判断窗口边界外的文字是否仍有部分可见。
        let minimumSpacing = maximumLabelWidth + 16 // 相邻刻度中心至少相隔完整文字宽度再加 16 point，减少文字重叠。

        let minimumInterval = max(1, Double(minimumSpacing / pointsPerSecond)) // 将所需 point 间距换算为秒，最小使用 1 秒的刻度间隔。
        let magnitude = pow(10, floor(log10(minimumInterval))) // 求间隔所属的十进制数量级，例如最小间隔为 3.4 秒时得到 1。
        let interval = ([1.0, 2.0, 5.0, 10.0].first { $0 * magnitude >= minimumInterval } ?? 10) * magnitude // 选择不小于最小间隔的 1/2/5 × 10^n 秒间隔，例如 3.4 秒会使用 5 秒。
        // x(t) = zeroPosition + t × pointsPerSecond，因此 t(x) = (x - zeroPosition) / pointsPerSecond。
        // 计算范围时向左右各扩展半个文字宽度，文字部分越界仍继续绘制，不会在中心越界时突然整段消失。
        let firstTick = max(0, ceil(Double((-halfLabelWidth - zeroPosition) / pointsPerSecond) / interval)) // 左边界反算时间并换成刻度编号，向上取整；编号最低为 0，不显示负时间。
        let lastTick = floor(min(duration, Double((bounds.width + halfLabelWidth - zeroPosition) / pointsPerSecond)) / interval) // 右边界反算时间，限制在总时长内，再向下取整得到最后一个刻度编号。
        var times: [Double] = [] // 创建本次要绘制的时间列表；只计算窗口附近的刻度，不遍历整段视频的每一秒。
        if firstTick <= lastTick { // 只有当前可见范围至少包含一个常规刻度时，才生成编号序列。
            times = Array(stride(from: firstTick, through: lastTick, by: 1)).map { $0 * interval } // 按整数编号递增，乘以刻度间隔还原为秒数；through 包含最后一个编号。
        } // 结束常规刻度时间列表的生成。
        let endPosition = zeroPosition + CGFloat(duration) * pointsPerSecond // 计算总时长对应的横坐标，使用与所有常规刻度相同的映射。
        if endPosition >= -halfLabelWidth, endPosition <= bounds.width + halfLabelWidth, times.last != duration { // 末尾文字仍可能可见且未被常规刻度包含时，补充总时长刻度。
            times.append(duration) // 总时长不一定是 interval 的整数倍；是否实际绘制仍会经过下面的防重叠检查。
        } // 结束末尾刻度的补充判断。

        var previousRight: CGFloat = -.infinity // 记录上一段已绘制文字的右边缘；初始为负无穷，第一段文字不会因位置为负而被跳过。
        for seconds in times { // 按时间顺序绘制刻度，便于与上一段文字进行重叠检查。
            let total = Int(seconds.rounded(.down)) // 将该刻度秒数向下取整，避免四舍五入后显示成下一个时间。
            let text = String(format: "%02d:%02d", total / 60, total % 60) as NSString // 将秒数拆为分钟和秒，使用 NSString 的测量与绘制接口。
            let size = text.size(withAttributes: attributes) // 使用与绘制一致的字体和属性，测量这段文字的实际宽高。
            let width = ceil(size.width) + 2 // 文字宽度向上取整并保留余量，用于居中与防重叠计算，不通过 UILabel 压缩文字。
            let position = zeroPosition + CGFloat(seconds) * pointsPerSecond // 核心同步公式：将这个刻度的时间换算为随滚动变化的横坐标。
            let left = position - width / 2 // 文字以该时间点为中心；保留真实坐标，即使越过边界也不吸附到窗口边缘。
            guard left >= previousRight + 8 else { continue } // 与前一个已绘制文字至少保持 8 point 间距；不足时跳过此刻度，主要处理末尾补充刻度。
            text.draw(at: CGPoint(x: left, y: (bounds.height - size.height) / 2), withAttributes: attributes) // 水平按真实坐标绘制、垂直居中；局部蒙版使文字在标签附近逐像素渐隐。
            previousRight = left + width // 保存当前文字右边缘，为下一个刻度的重叠判断提供基准。
        }
    }
    
    private func updateFadeMask() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let fadeStart = max(0, min(fadeBoundary, bounds.width)) // 将透明区域的右边缘限制在视图范围内，确保节点合法
        guard lastFadeMaskBounds != bounds || lastFadeMaskStart != fadeStart else { return }
        lastFadeMaskBounds = bounds
        lastFadeMaskStart = fadeStart
        let fadeEnd = min(fadeStart + leadingFadeWidth, bounds.width) // 从该边缘向右延伸 24 point，最远不超过视图右边缘

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        leadingFadeMaskLayer.frame = bounds
        leadingFadeMaskLayer.locations = [
            0,
            NSNumber(value: Double(fadeStart / bounds.width)),
            NSNumber(value: Double(fadeEnd / bounds.width)),
            1
        ]
        layer.mask = leadingFadeMaskLayer
        CATransaction.commit()
    }
}
