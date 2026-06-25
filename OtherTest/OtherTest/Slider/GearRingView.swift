//
//  LevelRingIconView.swift
//  OtherTest
//
//  Created by User on 2026/6/24.
//

import UIKit
import SnapKit

protocol GearRingViewDelegate: AnyObject {
    func gearRingView(_ view: GearRingView, didChange outputValue: GearRingView.OutputValue)
}

@available(iOS 26.0, *)
final class GearRingView: UIView {
    
    weak var delegate: GearRingViewDelegate?

    enum OutputValue: Equatable {
        case toggle(Bool)
        case percentage(Int)
    }

    enum InteractionMode: Equatable {
        case tapSegment
        case tapCountCycle
    }
    
    var interactionMode: InteractionMode = .tapSegment

    var level: Int = 0 {
        didSet {
            updateAppearance()
        }
    }

    var segmentCount: Int = 4 {
        didSet {
            guard segmentCount > 0 else {
                segmentCount = 1
                return
            }

            rebuildSegmentLayers()
            if level > segmentCount {
                level = segmentCount
            } else {
                updateAppearance()
            }
            setNeedsLayout()
        }
    }

    private let lineWidth: CGFloat = 5
    
    private let gapAngle: CGFloat = .pi / 15
    
    //圆环点击容差，它会把圆环的可点击范围向外、向内各扩一点
    private let ringHitSlop: CGFloat = 16
    
    private let activeColor = UIColor.systemBlue
    
    private let inactiveColor = UIColor.systemGray5
    
    private var segmentLayers: [CAShapeLayer] = []
    
    private let centerBackgroundView: UIView = {
        let view = UIView()
        view.backgroundColor = .green
        view.layer.cornerRadius = 26
        view.isUserInteractionEnabled = false
        return view
    }()
    
    private let centerImageView: UIImageView = {
        let config = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        let imageView = UIImageView(image: UIImage(systemName: "fanblades.fill", withConfiguration: config))
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false
        return imageView
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateSegmentPaths()
    }

    private func commonInit() {
        backgroundColor = .clear
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))

        addSubview(centerBackgroundView)
        centerBackgroundView.addSubview(centerImageView)

        centerBackgroundView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(CGSize(width: 52, height: 52))
        }

        centerImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(CGSize(width: 24, height: 24))
        }

        rebuildSegmentLayers()
        updateAppearance()
    }

    private func segmentAngleInfo() -> (segmentAngle: CGFloat, slotAngle: CGFloat) {
        if segmentCount == 1 {
            return (2 * .pi, 2 * .pi)
        }

        let totalGapAngle = gapAngle * CGFloat(segmentCount)
        let segmentAngle = (2 * CGFloat.pi - totalGapAngle) / CGFloat(segmentCount)
        return (segmentAngle, segmentAngle + gapAngle)
    }

    private func ringRadius() -> CGFloat {
        return min(bounds.width, bounds.height) / 2 - lineWidth / 2 - 2
    }

    private func rebuildSegmentLayers() {
        segmentLayers.forEach { $0.removeFromSuperlayer() }
        segmentLayers.removeAll()

        (0..<segmentCount).forEach { _ in
            let layer = CAShapeLayer()
            layer.fillColor = UIColor.clear.cgColor
            layer.lineWidth = lineWidth
            layer.lineCap = .round
            self.layer.addSublayer(layer)
            segmentLayers.append(layer)
        }
    }

    private func updateSegmentPaths() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let centerPoint = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = ringRadius()

        if segmentCount == 1 {
            guard let layer = segmentLayers.first else { return }
            layer.frame = bounds
            let path = UIBezierPath(
                arcCenter: centerPoint,
                radius: radius,
                startAngle: -.pi / 2,
                endAngle: -.pi / 2 + 2 * .pi,
                clockwise: true
            )
            layer.path = path.cgPath
            return
        }

        let segmentAngle = segmentAngleInfo().segmentAngle
        var startAngle = -CGFloat.pi / 2 + gapAngle / 2

        for layer in segmentLayers {
            layer.frame = bounds
            let endAngle = startAngle + segmentAngle
            let path = UIBezierPath(
                arcCenter: centerPoint,
                radius: radius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: true
            )
            layer.path = path.cgPath
            startAngle = endAngle + gapAngle
        }
    }

    private func updateAppearance() {
        let activeSegments = min(max(level, 0), segmentCount)

        for (index, layer) in segmentLayers.enumerated() {
            layer.strokeColor = (index < activeSegments ? activeColor : inactiveColor).cgColor
        }

        centerBackgroundView.layer.borderWidth = 1
        centerBackgroundView.layer.borderColor = (level == 0 ? inactiveColor : activeColor.withAlphaComponent(0.24)).cgColor
        centerImageView.tintColor = level == 0 ? .systemGray2 : activeColor
    }

    private var outputValue: OutputValue {
        if segmentCount == 1 {
            return .toggle(level > 0)
        }

        let clampedLevel = min(max(level, 0), segmentCount)
        let percentage = Int((Double(clampedLevel) / Double(segmentCount)) * 100)
        return .percentage(percentage)
    }

    @objc
    private func handleTap(_ gesture: UITapGestureRecognizer) {
        switch interactionMode {
        case .tapSegment:
            // 这一种交互不是简单地“点到哪就算哪”，而是先把点击位置
            // 转成相对于圆心的几何信息，再分别判断：
            // 1. 点的是不是中心圆；
            // 2. 点的是不是环形轨道的有效宽度内；
            // 3. 点到的角度是不是落在某个分段上，而不是分段之间的空隙。
            let point = gesture.location(in: self)
            let centerPoint = CGPoint(x: bounds.midX, y: bounds.midY)
            let dx = point.x - centerPoint.x
            let dy = point.y - centerPoint.y
            // distance 是点击点到圆心的直线距离，它决定这次点击属于 “中心区域”还是“外圈环带”。
            let distance = hypot(dx, dy)

            guard let tappedLevel = levelForTap(distance: distance, dx: dx, dy: dy) else { return }
            level = tappedLevel
            delegate?.gearRingView(self, didChange: outputValue)
        case .tapCountCycle:
            level = nextLevelInCycle()
            delegate?.gearRingView(self, didChange: outputValue)
        }
    }

    private func nextLevelInCycle() -> Int {
        let maxLevel = max(segmentCount, 1)
        return (min(max(level, 0), maxLevel) + 1) % (maxLevel + 1)
    }

    private func isPointInsideResetArea(_ point: CGPoint) -> Bool {
        // 中心区域用于承接“回到 0 档”的点击。
        let radius = ringRadius()
        let ringInnerEdge = radius - lineWidth / 2
        let resetRadius = min(min(centerBackgroundView.bounds.width, centerBackgroundView.bounds.height) / 2 - 4, max(0, ringInnerEdge - 6))

        guard resetRadius > 0 else { return false }

        let centerPoint = CGPoint(x: bounds.midX, y: bounds.midY)
        let distance = hypot(point.x - centerPoint.x, point.y - centerPoint.y)
        return distance <= resetRadius
    }

    private func levelForTap(distance: CGFloat, dx: CGFloat, dy: CGFloat) -> Int? {
        let radius = ringRadius()
        let minDistance = max(0, radius - lineWidth / 2 - ringHitSlop)
        let maxDistance = radius + lineWidth / 2 + ringHitSlop

        guard distance >= minDistance, distance <= maxDistance else {
            // 如果不在圆环可点击带里，再尝试判断是不是点中了中心重置区。
            // 命中则直接回到 0 档；
            // 否则说明既没点到环，也没点到中心， 这次点击就忽略。
            if isPointInsideResetArea(CGPoint(x: bounds.midX + dx, y: bounds.midY + dy)) {
                return 0
            }
            return nil
        }

        if segmentCount == 1 {
            return 1
        }

        let angleInfo = segmentAngleInfo()
        // 第一个“扇区实体”的绝对起点。
        let normalizedStartAngle = -CGFloat.pi / 2 + gapAngle / 2
        // 把它的相对零点对齐到“第一个扇区的起点”。
        var normalizedAngle = atan2(dy, dx) - normalizedStartAngle
        // 将可能存在的负数角度统一转换成正数角度（加上 360°）。
        while normalizedAngle < 0 {
            normalizedAngle += 2 * .pi
        }
        normalizedAngle.formTruncatingRemainder(dividingBy: 2 * .pi)

        let slotIndex = Int(normalizedAngle / angleInfo.slotAngle)
        
        let angleInSlot = normalizedAngle.truncatingRemainder(dividingBy: angleInfo.slotAngle)

        guard slotIndex >= 0,
              slotIndex < segmentCount,
              angleInSlot <= angleInfo.segmentAngle else {
            // slotIndex 用来定位“属于第几个扇区”，angleInSlot 用来判断 当前点击是否真的落在扇区实体上 还是落在了后面的“缝隙”里。如果大于实体角度，说明点在缝隙上！
            return nil
        }
        return slotIndex + 1
    }
}
