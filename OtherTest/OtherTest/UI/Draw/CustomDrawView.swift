//
//  CustomDrawView.swift
//  OtherTest
//
//  Created by User on 2026/7/15.
//

import UIKit

class CustomDrawView: UIView {
    
    enum ArrowPosition {
        case left
        case right
    }
    
    enum FillStyle {
        case green
        case gray
        
        var color: UIColor {
            switch self {
            case .green:
                return .green
            case .gray:
                return .systemGray5
            }
        }
    }
    
    private let contentInsets = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
    
    private let cornerRadius: CGFloat = 10
    
    private let arrowWidth: CGFloat = 10
    
    private let arrowHeight: CGFloat = 14
    
    private let arrowTipRadius: CGFloat = 5
    
    var maxWidthRatio: CGFloat = 3.0 / 5.0
    
    var arrowPosition: ArrowPosition = .left {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
            setNeedsDisplay()
        }
    }
    
    var fillStyle: FillStyle = .green {
        didSet {
            setNeedsDisplay()
        }
    }
    
    public var content: String? {
        get {
            return label.text
        }
        set {
            label.text = newValue
            invalidateIntrinsicContentSize()
            setNeedsLayout()
            setNeedsDisplay()
        }
    }
    
    private lazy var label: UILabel = {
        let label = UILabel()
        label.textColor = .black
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }()
    
    //MARK: - LiftCycle
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        addSubview(label)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        // 最大宽度依赖 superview.bounds.width。刚初始化时可能还没有父视图，
        // 加入父视图后需要让 Auto Layout 重新读取 intrinsicContentSize。
        invalidateIntrinsicContentSize()
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        // label 只应该放在圆角矩形正文区域内，不能压到三角箭头下面。
        // 先用 contentInsets 得到文字内边距区域，再根据箭头方向让出 arrowWidth。
        var labelFrame = bounds.inset(by: contentInsets)
        switch arrowPosition {
        case .left:
            // 左箭头占据 bounds 最左侧 arrowWidth，所以文字区域整体右移，
            // 同时宽度减去 arrowWidth，避免文字盖在箭头上。
            labelFrame.origin.x += arrowWidth
            labelFrame.size.width -= arrowWidth
        case .right:
            // 右箭头占据 bounds 最右侧 arrowWidth，文字起点不用变，
            // 只需要把可用宽度缩短 arrowWidth。
            labelFrame.size.width -= arrowWidth
        }
        label.frame = labelFrame
        invalidateIntrinsicContentSize()
    }
    
    override var intrinsicContentSize: CGSize {
        let labelSize = measuredLabelSize()
        // CustomDrawView 的自适应大小由三部分组成：
        // 1. label 自己根据文字测出来的尺寸
        // 2. 圆角矩形内部留给文字的 contentInsets
        // 3. 左侧或右侧三角箭头占用的 arrowWidth
        // 外部只设置位置约束时，Auto Layout 会用这个尺寸作为气泡的宽高。
        return CGSize(
            width: ceil(labelSize.width) + contentInsets.left + contentInsets.right + arrowWidth,
            height: ceil(labelSize.height) + contentInsets.top + contentInsets.bottom
        )
    }
    
    //MARK: - Private
    
    private var maximumBubbleWidth: CGFloat? {
        guard let containerWidth = superview?.bounds.width, containerWidth > 0 else {
            return nil
        }
        // 气泡整体最大宽度限制为父视图宽度的 3/5。
        // 这里限制的是“整个气泡”，包含正文矩形、contentInsets 和箭头。
        return containerWidth * maxWidthRatio
    }
    
    private var maximumLabelWidth: CGFloat? {
        guard let maximumBubbleWidth else { return nil }
        // label 能使用的最大宽度 = 气泡最大宽度 - 文字左右内边距 - 箭头宽度。
        // measuredLabelSize 会用这个宽度重新测量 label，从而让超长文本换行。
        return max(0, maximumBubbleWidth - contentInsets.left - contentInsets.right - arrowWidth)
    }
    
    private func measuredLabelSize() -> CGSize {
        let unlimitedSize = CGSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        let naturalSize = label.sizeThatFits(unlimitedSize)
        guard let maximumLabelWidth else {
            return naturalSize
        }
        
        // 先测自然宽度，再和最大宽度取较小值。
        // 短文本保持单行自适应；长文本被限制宽度后，UILabel 会计算出换行后的高度。
        let targetWidth = min(naturalSize.width, maximumLabelWidth)
        // 宽度固定，高度不限时的size
        return label.sizeThatFits(CGSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude))
    }
    
    private func point(from start: CGPoint, to end: CGPoint, distance: CGFloat) -> CGPoint {
        let fullDistance = self.distance(from: start, to: end)
        guard fullDistance > 0 else { return start }
        
        let ratio = distance / fullDistance
        return CGPoint(x: start.x + (end.x - start.x) * ratio, y: start.y + (end.y - start.y) * ratio)
    }
    
    private func distance(from start: CGPoint, to end: CGPoint) -> CGFloat {
        hypot(end.x - start.x, end.y - start.y)
    }
    
    override func draw(_ rect: CGRect) {
        
        // 获取当前的绘画上下文（画板）
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.setFillColor(fillStyle.color.cgColor)
        
        let bodyRect: CGRect
        switch arrowPosition {
        case .left:
            // rect 是整个 CustomDrawView 的绘制区域，包含“圆角矩形 + 三角箭头”。
            // 当箭头在左侧时，需要把圆角矩形的绘制区域从左边缩进 arrowWidth，
            // 这样 bounds 左侧就空出一条 arrowWidth 宽的区域，专门用来画三角箭头。
            bodyRect = rect.inset(by: UIEdgeInsets(top: 0, left: arrowWidth, bottom: 0, right: 0))
        case .right:
            // 当箭头在右侧时，需要把圆角矩形的绘制区域从右边缩进 arrowWidth，
            // 这样 bounds 右侧就空出一条 arrowWidth 宽的区域，专门用来画三角箭头。
            bodyRect = rect.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: arrowWidth))
        }
        
        // 圆角半径不能超过正文矩形宽高的一半，否则小尺寸时圆角会变形。
        let radius = min(cornerRadius, min(bodyRect.width, bodyRect.height) / 2)
        // 画矩形
        let path = UIBezierPath(roundedRect: bodyRect, cornerRadius: radius)
        
        let arrowCenterY = bodyRect.midY
        let arrowHalfHeight = min(arrowHeight / 2, bodyRect.height / 2)
        let arrowPath = UIBezierPath()
        
        switch arrowPosition {
        case .left:
            // 左箭头三角形的三个关键点：
            // top/bottom 贴在正文矩形左边缘，tip 是最左侧顶点。
            let top = CGPoint(x: bodyRect.minX, y: arrowCenterY - arrowHalfHeight)
            let tip = CGPoint(x: rect.minX, y: arrowCenterY)
            let bottom = CGPoint(x: bodyRect.minX, y: arrowCenterY + arrowHalfHeight)
            
            // 为了让顶点不尖锐，不直接画到 tip。
            // tipTop/tipBottom 是从 tip 分别沿两条边退回 arrowTipRadius 后的点。
            let tipTop = point(from: tip, to: top, distance: arrowTipRadius)
            let tipBottom = point(from: tip, to: bottom, distance: arrowTipRadius)
            
            // top -> tipTop 是直线；tipTop -> tipBottom 用 tip 做控制点画曲线，
            // 这样只有箭头顶点被圆润化，和正文矩形连接的两个角保持简单直线。
            arrowPath.move(to: top)
            arrowPath.addLine(to: tipTop)
            arrowPath.addQuadCurve(to: tipBottom, controlPoint: tip)
            arrowPath.addLine(to: bottom)
            arrowPath.close()
        case .right:
            // 右箭头和左箭头对称：top/bottom 贴在正文矩形右边缘，tip 是最右侧顶点。
            let top = CGPoint(x: bodyRect.maxX, y: arrowCenterY - arrowHalfHeight)
            let tip = CGPoint(x: rect.maxX, y: arrowCenterY)
            let bottom = CGPoint(x: bodyRect.maxX, y: arrowCenterY + arrowHalfHeight)
            // 从 tip 沿上下两条边退回一小段，再用二次贝塞尔曲线连接，
            // 只让最外侧顶点变圆润。
            let tipTop = point(from: tip, to: top, distance: arrowTipRadius)
            let tipBottom = point(from: tip, to: bottom, distance: arrowTipRadius)
            
            arrowPath.move(to: top)
            arrowPath.addLine(to: tipTop)
            arrowPath.addQuadCurve(to: tipBottom, controlPoint: tip)
            arrowPath.addLine(to: bottom)
            arrowPath.close()
        }
        path.append(arrowPath)
        
        // 将路径添加到上下文中
        context.addPath(path.cgPath)
        context.closePath()
        context.fillPath()
    }
}
