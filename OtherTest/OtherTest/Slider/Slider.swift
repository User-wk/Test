//
//  Slider.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import SnapKit

@available(iOS 26.0, *)
final class CenteredNeutralSlider: UISlider {

    // MARK: - Properties

    override var minimumValue: Float {
        didSet {
            updateTrackConfiguration()
        }
    }

    override var maximumValue: Float {
        didSet {
            updateTrackConfiguration()
        }
    }

    var startValue: Float = 0 {
        didSet {
            updateTrackConfiguration()
        }
    }

    private var isShowingValueLabel = false

    private let valueLabel: UILabel = {
        let label = UILabel()
        label.backgroundColor = .white
        label.textColor = .black
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 15
        label.layer.masksToBounds = true
        label.layer.borderWidth = 0.5
        label.layer.borderColor = UIColor.systemGray4.cgColor
        label.isHidden = true
        return label
    }()

    // MARK: - Initializers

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
        updateValueLabel()
    }

    private func commonInit() {
        minimumTrackTintColor = .systemBlue
        maximumTrackTintColor = .systemGray5
        thumbTintColor = .white

        addSubview(valueLabel)
        addTarget(self, action: #selector(handleValueChanged), for: .valueChanged)
        addTarget(self, action: #selector(handleTouchUpEvent), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        updateTrackConfiguration()
        updateValueLabel()
    }

    override func trackRect(forBounds bounds: CGRect) -> CGRect {
        let defaultRect = super.trackRect(forBounds: bounds)
        return CGRect(x: defaultRect.origin.x, y: defaultRect.origin.y, width: defaultRect.width, height: 8)
    }

    // MARK: - Tracking

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let shouldTrack = super.beginTracking(touch, with: event)
        if shouldTrack {
            showValueLabel()
        }
        return shouldTrack
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let shouldContinue = super.continueTracking(touch, with: event)
        updateValueLabel()
        showValueLabel()
        return shouldContinue
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        super.endTracking(touch, with: event)
        hideValueLabel()
    }

    override func cancelTracking(with event: UIEvent?) {
        super.cancelTracking(with: event)
        hideValueLabel()
    }

    // MARK: - Private Helpers

    private func updateTrackConfiguration() {
        guard maximumValue != minimumValue else {
            var config = UISlider.TrackConfiguration(numberOfTicks: 0)
            config.allowsTickValuesOnly = false
            config.neutralValue = 0
            trackConfiguration = config
            return
        }

        let clampedStartValue = min(max(startValue, minimumValue), maximumValue)
        var config = UISlider.TrackConfiguration(numberOfTicks: 0)
        config.allowsTickValuesOnly = false
        config.neutralValue = (clampedStartValue - minimumValue) / (maximumValue - minimumValue)
        trackConfiguration = config
    }

    private func updateValueLabel() {
        valueLabel.text = "\(Int(round(value * 100)))"
        let labelSize = valueLabel.systemLayoutSizeFitting(
            CGSize(width: UIView.layoutFittingCompressedSize.width, height: 28)
        )
        let width = max(44, labelSize.width + 16)
        let height: CGFloat = 28
        let track = trackRect(forBounds: bounds)
        let thumb = thumbRect(forBounds: bounds, trackRect: track, value: value)
        valueLabel.frame = CGRect(x: thumb.midX - width / 2, y: thumb.minY - height - 10, width: width, height: height
        )
    }

    private func showValueLabel() {
        isShowingValueLabel = true
        valueLabel.isHidden = false
    }

    private func hideValueLabel() {
        isShowingValueLabel = false
        valueLabel.isHidden = true
    }

    // MARK: - Actions

    @objc private func handleValueChanged() {
        updateValueLabel()
        if isTracking || isShowingValueLabel {
            valueLabel.isHidden = false
        }
    }

    @objc private func handleTouchUpEvent() {
        DispatchQueue.main.async { [weak self] in
            self?.hideValueLabel()
        }
    }
}
