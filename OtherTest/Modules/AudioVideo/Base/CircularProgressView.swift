//
//  CircularProgressView.swift
//  AudioVideo
//

import UIKit

final class CircularProgressView: UIView {

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = AudioVideoAppearance.controlBackgroundColor
        view.layer.cornerRadius = 16
        return view
    }()

    private let trackLayer: CAShapeLayer = {
        let trackLayer = CAShapeLayer()
        trackLayer.fillColor = UIColor.clear.cgColor
        trackLayer.strokeColor = AudioVideoAppearance.secondaryTextColor.withAlphaComponent(0.25).cgColor
        return trackLayer
    }()

    private let progressLayer: CAShapeLayer = {
        let progressLayer = CAShapeLayer()
        progressLayer.fillColor = UIColor.clear.cgColor
        progressLayer.strokeColor = AudioVideoAppearance.tintColor.cgColor
        progressLayer.lineCap = .round
        progressLayer.strokeEnd = 0
        return progressLayer
    }()

    private let percentageLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 22, weight: .semibold)
        label.textColor = AudioVideoAppearance.textColor
        label.textAlignment = .center
        label.text = "0%"
        return label
    }()

    private var progress: CGFloat = 0

    private var isDismissing = false

    private var presentationTime: CFTimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    override func layoutSubviews() {
        super.layoutSubviews()
        let cardSize: CGFloat = 132
        let ringSize: CGFloat = 88
        cardView.frame = CGRect(x: bounds.midX - cardSize / 2, y: bounds.midY - cardSize / 2, width: cardSize, height: cardSize)
        
        let lineWidth: CGFloat = 6
        let radius = (ringSize - lineWidth) / 2
        let path = UIBezierPath(arcCenter: CGPoint(x: cardView.bounds.midX, y: cardView.bounds.midY), radius: radius, startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true)
        
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shapeLayer in [trackLayer, progressLayer] {
            shapeLayer.frame = cardView.bounds
            shapeLayer.path = path.cgPath
            shapeLayer.lineWidth = lineWidth
        }
        CATransaction.commit()
        percentageLabel.frame = cardView.bounds
    }

    // MARK: - Public

    internal func show(progress: Double) {
        let isStarting = isHidden || isDismissing
        if isStarting {
            presentationTime = CACurrentMediaTime()
        }
        isDismissing = false
        layer.removeAllAnimations()
        alpha = 1
        isHidden = false
        setProgress(progress, animated: !isStarting)
    }

    internal func hide(completion: (() -> Void)? = nil) {
        guard !isHidden else {
            completion?()
            return
        }
        guard progress == 1 else {
            isDismissing = false
            layer.removeAllAnimations()
            isHidden = true
            completion?()
            return
        }
        guard !isDismissing else { return }
        isDismissing = true
        let fadeDuration: TimeInterval = 0.2
        let elapsed = CACurrentMediaTime() - presentationTime
        // 总展示至少 0.8 秒，同时为 100% 的圆环动画留出时间。
        let delay = max(0.2, 0.8 - elapsed - fadeDuration)
        UIView.animate(withDuration: fadeDuration, delay: delay, options: [.beginFromCurrentState]) {
            self.alpha = 0
        } completion: { _ in
            guard self.isDismissing else { return }
            self.isHidden = true
            self.isDismissing = false
            completion?()
        }
    }

    // MARK: - Private
    
    private func installUI() {
        backgroundColor = UIColor.black.withAlphaComponent(0.4)
        isHidden = true
        addSubview(cardView)
        cardView.layer.addSublayer(trackLayer)
        cardView.layer.addSublayer(progressLayer)
        cardView.addSubview(percentageLabel)
    }

    private func setProgress(_ value: Double, animated: Bool) {
        let clampedProgress = CGFloat(value.isFinite ? min(max(value, 0), 1) : 0)
        let previousProgress = progress
        let visibleProgress = progressLayer.presentation()?.strokeEnd ?? previousProgress
        progress = clampedProgress
        let percentage = Int((Double(progress) * 100).rounded(.down))
        percentageLabel.text = "\(percentage)%"

        guard previousProgress != progress else { return }
        progressLayer.removeAnimation(forKey: "progress")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        progressLayer.strokeEnd = progress
        CATransaction.commit()

        guard animated, window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let animation = CABasicAnimation(keyPath: "strokeEnd")
        animation.fromValue = visibleProgress
        animation.toValue = progress
        animation.duration = 0.2
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        progressLayer.add(animation, forKey: "progress")
    }

}
