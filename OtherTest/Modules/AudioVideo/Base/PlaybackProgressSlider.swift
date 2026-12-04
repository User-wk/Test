//
//  PlaybackProgressSlider.swift
//  Modules
//
//  Created by wk on 2026/12/3.
//

import UIKit

final class PlaybackProgressSlider: UIControl {

    internal var value: Float {
        get { progress }
        set {
            progress = newValue.isFinite ? min(max(newValue, 0), 1) : 0
            setNeedsLayout()
        }
    }

    private var progress: Float = 0

    private let thumbRadius: CGFloat = 8

    private lazy var trackLayer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = UIColor(white: 0.28, alpha: 1).cgColor
        layer.cornerRadius = 1
        return layer
    }()

    private lazy var progressLayer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = AudioVideoAppearance.textColor.cgColor
        layer.cornerRadius = 1
        return layer
    }()

    private lazy var thumbLayer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = AudioVideoAppearance.textColor.cgColor
        layer.cornerRadius = thumbRadius
        return layer
    }()

    // MARK: - Overrides

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.addSublayer(trackLayer)
        layer.addSublayer(progressLayer)
        layer.addSublayer(thumbLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let trackWidth = max(0, bounds.width - thumbRadius * 2)
        let progressWidth = trackWidth * CGFloat(value)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = CGRect(x: thumbRadius, y: bounds.midY - 1, width: trackWidth, height: 2)
        progressLayer.frame = CGRect(x: thumbRadius, y: bounds.midY - 1, width: progressWidth, height: 2)
        thumbLayer.frame = CGRect(x: progressWidth, y: bounds.midY - thumbRadius, width: thumbRadius * 2, height: thumbRadius * 2)
        CATransaction.commit()
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard isEnabled else { return false }
        sendActions(for: .editingDidBegin)
        updateValue(at: touch.location(in: self).x)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        updateValue(at: touch.location(in: self).x)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch {
            updateValue(at: touch.location(in: self).x)
        }
        sendActions(for: .editingDidEnd)
    }

    override func cancelTracking(with event: UIEvent?) {
        sendActions(for: .editingDidEnd)
    }

    private func updateValue(at position: CGFloat) {
        let trackWidth = max(0, bounds.width - thumbRadius * 2)
        guard trackWidth > 0 else { return }
        value = Float((position - thumbRadius) / trackWidth)
        sendActions(for: .valueChanged)
    }
}
