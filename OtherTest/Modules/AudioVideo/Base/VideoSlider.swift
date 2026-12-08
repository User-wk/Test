//
//  VideoSlider.swift
//  AudioVideo
//
//  Created by user on 2026/12/08.
//

import SnapKit
import UIKit

final class VideoSlider: UISlider {

    internal enum ValueFormat {
        case number
        case percentage
    }

    internal enum ValueLabelDisplayMode {
        case hidden
        case whileTracking
        case always
    }

    internal var valueFormat: ValueFormat = .number {
        didSet {
            setNeedsLayout()
        }
    }

    internal var valueLabelDisplayMode: ValueLabelDisplayMode = .whileTracking {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    internal var isMinimumValueImageInteractive = false {
        didSet {
            setNeedsLayout()
        }
    }

    internal var minimumValueImageAction: (() -> Void)?

    private var isShowingTrackingValue = false

    private let valueLabelHeight: CGFloat = 28

    private let valueLabelSpacing: CGFloat = 8

    private var valueLabelReservedHeight: CGFloat {
        valueLabelDisplayMode == .hidden ? 0 : valueLabelHeight + valueLabelSpacing
    }

    private lazy var valueFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private lazy var valueLabel: UILabel = {
        let label = UILabel()
        label.backgroundColor = .white
        label.textColor = .black
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = valueLabelHeight / 2
        label.layer.masksToBounds = true
        label.isUserInteractionEnabled = false
        label.isHidden = true
        return label
    }()

    private lazy var minimumValueImageButton: UIButton = {
        let button = UIButton(type: .custom)
        button.isHidden = true
        button.addTarget(self, action: #selector(minimumValueImageButtonTouchDownAction), for: .touchDown)
        button.addTarget(self, action: #selector(minimumValueImageButtonAction), for: .touchUpInside)
        return button
    }()

    // MARK: - Overrides

    override var isEnabled: Bool {
        didSet {
            setNeedsLayout()
        }
    }

    override var value: Float {
        didSet {
            setNeedsLayout()
        }
    }

    override var minimumValue: Float {
        didSet {
            setNeedsLayout()
        }
    }

    override var maximumValue: Float {
        didSet {
            setNeedsLayout()
        }
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width, height: size.height + valueLabelReservedHeight)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        installUI()
        makeConstraints()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateValueLabel()
        updateMinimumValueImageButton()
    }

    override func setValue(_ value: Float, animated: Bool) {
        super.setValue(value, animated: animated)
        setNeedsLayout()
    }

    override func trackRect(forBounds bounds: CGRect) -> CGRect {
        let track = super.trackRect(forBounds: bounds)
        let centerY = trackCenterY(forBounds: bounds)
        return CGRect(x: track.minX, y: centerY - 4, width: track.width, height: 8)
    }

    override func minimumValueImageRect(forBounds bounds: CGRect) -> CGRect {
        let imageRect = super.minimumValueImageRect(forBounds: bounds)
        let centerY = trackCenterY(forBounds: bounds)
        return CGRect(x: imageRect.minX, y: centerY - imageRect.height / 2, width: imageRect.width, height: imageRect.height)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let shouldTrack = super.beginTracking(touch, with: event)
        isShowingTrackingValue = shouldTrack
        setNeedsLayout()
        return shouldTrack
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let shouldContinue = super.continueTracking(touch, with: event)
        setNeedsLayout()
        return shouldContinue
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        super.endTracking(touch, with: event)
        isShowingTrackingValue = false
        setNeedsLayout()
    }

    override func cancelTracking(with event: UIEvent?) {
        super.cancelTracking(with: event)
        isShowingTrackingValue = false
        setNeedsLayout()
    }

    // MARK: - Private

    private func trackCenterY(forBounds bounds: CGRect) -> CGFloat {
        let availableHeight = max(0, bounds.height - valueLabelReservedHeight)
        return bounds.minY + valueLabelReservedHeight + availableHeight / 2
    }

    private func installUI() {
        tintColor = AudioVideoAppearance.textColor
        minimumTrackTintColor = AudioVideoAppearance.tintColor
        maximumTrackTintColor = .gray
        thumbTintColor = .white
        addSubview(valueLabel)
        addSubview(minimumValueImageButton)
        addTarget(self, action: #selector(valueChangedAction), for: .valueChanged)
    }

    private func makeConstraints() {
        valueLabel.snp.makeConstraints { make in
            make.leading.top.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(valueLabelHeight)
        }
        minimumValueImageButton.snp.makeConstraints { make in
            make.leading.top.equalToSuperview()
            make.size.equalTo(44)
        }
    }

    private func updateMinimumValueImageButton() {
        minimumValueImageButton.isHidden = !isMinimumValueImageInteractive || minimumValueImage == nil
        minimumValueImageButton.isEnabled = isEnabled
        guard !minimumValueImageButton.isHidden else { return }
        let imageRect = minimumValueImageRect(forBounds: bounds)
        let track = trackRect(forBounds: bounds)
        let thumb = thumbRect(forBounds: bounds, trackRect: track, value: minimumValue)
        let availableWidth = max(0, thumb.minX - bounds.minX - 4)
        let buttonWidth = min(imageRect.maxX - bounds.minX + 8, availableWidth)
        minimumValueImageButton.snp.updateConstraints { make in
            make.top.equalToSuperview().offset(imageRect.midY - 22 - bounds.minY)
            make.width.equalTo(max(0, buttonWidth))
        }
        bringSubviewToFront(minimumValueImageButton)
    }

    private func updateValueLabel() {
        switch valueFormat {
        case .number:
            valueFormatter.numberStyle = .decimal
            valueFormatter.maximumFractionDigits = 1
        case .percentage:
            valueFormatter.numberStyle = .percent
            valueFormatter.maximumFractionDigits = 0
        }
        valueLabel.text = valueFormatter.string(from: NSNumber(value: value))
        switch valueLabelDisplayMode {
        case .hidden:
            valueLabel.isHidden = true
        case .whileTracking:
            valueLabel.isHidden = !isShowingTrackingValue
        case .always:
            valueLabel.isHidden = false
        }
        let labelWidth = max(44, valueLabel.intrinsicContentSize.width + 16)
        let track = trackRect(forBounds: bounds)
        let thumb = thumbRect(forBounds: bounds, trackRect: track, value: value)
        let labelX = min(max(thumb.midX - labelWidth / 2, bounds.minX), max(bounds.minX, bounds.maxX - labelWidth))
        valueLabel.snp.updateConstraints { make in
            make.leading.equalToSuperview().offset(labelX - bounds.minX)
            make.top.equalToSuperview().offset(thumb.minY - valueLabelHeight - valueLabelSpacing - bounds.minY)
            make.width.equalTo(labelWidth)
        }
    }

    // MARK: - Action

    @objc
    private func minimumValueImageButtonTouchDownAction() {
        guard isEnabled, isMinimumValueImageInteractive, minimumValueImage != nil else { return }
        sendActions(for: .touchDown)
    }

    @objc
    private func minimumValueImageButtonAction() {
        guard isEnabled, isMinimumValueImageInteractive, minimumValueImage != nil else { return }
        minimumValueImageAction?()
    }

    @objc
    private func valueChangedAction() {
        setNeedsLayout()
    }
}
