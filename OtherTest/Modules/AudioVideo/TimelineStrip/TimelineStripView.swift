//
//  TimelineStripView.swift
//  AudioVideo
//
//  Created by user on 2026/12/03.

import AVFoundation
import SnapKit
import UIKit

@MainActor
protocol TimelineStripViewDelegate: AnyObject {
    func timelineStripViewDidBeginScrubbing(_ stripView: TimelineStripView)
    func timelineStripView(_ stripView: TimelineStripView, didScrubTo seconds: Double)
    func timelineStripView(_ stripView: TimelineStripView, didEndScrubbingAt seconds: Double)
    func timelineStripViewDidRequestAddAsset(_ stripView: TimelineStripView)
    func timelineStripViewDidRequestToggleSound(_ stripView: TimelineStripView)
}

final class TimelineStripView: UIView {

    internal weak var delegate: TimelineStripViewDelegate?

    internal var isMuted = false {
        didSet {
            soundButton.setImage(UIImage(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"), for: .normal)
        }
    }

    private var duration: Double = 0

    private var currentTime: Double = 0

    private var isScrubbing = false

    private var thumbnailTasks: [Task<Void, Never>] = []

    private var thumbnailGenerators: [AVAssetImageGenerator] = []

    private var videoStripWidth: CGFloat = 0

    private let videoStripThumbnailWidth: CGFloat = 50

    private let videoStripItemSpacing: CGFloat = 0

    private let soundButtonSize: CGFloat = 44

    private let soundButtonSpacing: CGFloat = 20

    private let addButtonMaskPadding: CGFloat = 5

    // 视频 0 秒的位置；按钮占据的空间不计入视频条的时长和宽度。
    private var videoStripStartX: CGFloat {
        soundButtonSize + soundButtonSpacing
    }

    private var isUpdatingVideoStripScroll = false

    private weak var selectedVideoStripStackView: UIStackView?

    private lazy var videoStripScrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.backgroundColor = AudioVideoAppearance.backgroundColor
        scrollView.delegate = self
        return scrollView
    }()

    private lazy var videoStripContentView: UIView = {
        let videoStripContentView = UIView()
        return videoStripContentView
    }()

    private lazy var soundButton: UIButton = {
        let button = UIButton(type: .system)
        button.isHidden = true
        button.setImage(UIImage(systemName: "speaker.wave.2.fill"), for: .normal)
        button.backgroundColor = AudioVideoAppearance.controlBackgroundColor
        button.layer.cornerRadius = soundButtonSize / 2
        button.addTarget(self, action: #selector(soundButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var addButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "plus"), for: .normal)
        button.backgroundColor = AudioVideoAppearance.controlBackgroundColor
        button.layer.cornerRadius = 6
        button.addTarget(self, action: #selector(addButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var addButtonMaskLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.startPoint = CGPoint(x: 0, y: 0.5)
        layer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.colors = [
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.5).cgColor,
            UIColor.black.withAlphaComponent(0.5).cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor
        ]
        return layer
    }()

    private lazy var videoStripsStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()

    private lazy var videoCursorView: UIView = {
        let view = UIView()
        view.isHidden = true
        view.backgroundColor = .systemOrange
        view.layer.cornerRadius = 1
        view.isUserInteractionEnabled = false
        return view
    }()

    // MARK: - Life Cycle

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        thumbnailTasks.forEach { $0.cancel() }
        thumbnailGenerators.forEach { $0.cancelAllCGImageGeneration() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateVideoStripInsets()
        updateAddButtonMask()
    }

    // MARK: - Public

    internal func append(asset: AVAsset, duration clipDuration: Double, totalDuration: Double) {
        duration = totalDuration
        let videoStripStackView = makeVideoStripStackView()
        // 各片段共用固定比例，追加时不缩放已有片段。
        let pointsPerSecond = videoStripThumbnailWidth / 2
        let clipWidth = CGFloat(clipDuration) * pointsPerSecond
        let count = max(1, Int(ceil(clipWidth / videoStripThumbnailWidth)))
        let itemWidth = clipWidth / CGFloat(count)
        let thumbnailTimes = (0..<count).map {
            min(Double($0) * clipDuration / Double(count), max(0, clipDuration - 0.01))
        }
        var imageViews: [UIImageView] = []
        for _ in thumbnailTimes {
            let itemView = makeVideoStripItem(width: itemWidth)
            videoStripStackView.addArrangedSubview(itemView)
            imageViews.append(itemView.imageView)
        }
        videoStripsStackView.addArrangedSubview(videoStripStackView)
        videoStripWidth += clipWidth
        generateThumbnails(for: asset, at: thumbnailTimes, imageViews: imageViews)
        setNeedsLayout()
        layoutIfNeeded()
        updateVideoStripInsets()
        scrollVideoStrip(to: currentTime)
    }

    internal func updatePlaybackTime(_ seconds: Double, followsPlayback: Bool = true) {
        currentTime = seconds
        if followsPlayback {
            scrollVideoStrip(to: seconds)
        }
    }

    internal func updateControls(isReady: Bool, isAddEnabled: Bool, isSoundEnabled: Bool) {
        let hidden = !isReady || videoStripWidth <= 0
        videoCursorView.isHidden = hidden
        soundButton.isHidden = hidden
        addButton.isEnabled = isAddEnabled
        soundButton.isEnabled = isSoundEnabled
    }

    // MARK: - Private

    private func installUI() {
        backgroundColor = AudioVideoAppearance.backgroundColor
        [videoStripScrollView, videoCursorView, addButton].forEach(addSubview)
        videoStripScrollView.addSubview(videoStripContentView)
        videoStripContentView.addSubview(videoStripsStackView)
        videoStripContentView.addSubview(soundButton)
    }

    private func makeConstraints() {
        videoStripScrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        videoStripContentView.snp.makeConstraints { make in
            make.edges.equalTo(videoStripScrollView.contentLayoutGuide)
            make.height.equalTo(videoStripScrollView.frameLayoutGuide)
        }

        videoStripsStackView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(10)
            make.leading.equalToSuperview().offset(videoStripStartX)
            make.trailing.equalToSuperview()
            make.bottom.equalToSuperview().inset(10)
        }

        soundButton.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.trailing.equalTo(videoStripsStackView.snp.leading).offset(-soundButtonSpacing)
            make.centerY.equalTo(videoStripsStackView)
            make.size.equalTo(soundButtonSize)
        }

        addButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(12)
            make.centerY.equalTo(videoStripsStackView)
            make.size.equalTo(soundButtonSize)
        }

        videoCursorView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(6)
            make.height.equalTo(66)
            make.width.equalTo(2)
        }
    }

    private func makeVideoStripStackView() -> UIStackView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.spacing = videoStripItemSpacing
        stack.clipsToBounds = true
        stack.layer.cornerRadius = 8
        stack.layer.borderWidth = 0
        stack.layer.borderColor = UIColor.green.cgColor

        let videoStripTapGesture = UITapGestureRecognizer(target: self, action: #selector(videoStripSelectionButtonAction(_:)))
        videoStripTapGesture.cancelsTouchesInView = false
        videoStripTapGesture.require(toFail: videoStripScrollView.panGestureRecognizer)
        stack.addGestureRecognizer(videoStripTapGesture)
        return stack
    }

    private func updateAddButtonMask() {
        let bounds = videoStripScrollView.bounds
        guard bounds.width > 0,
              bounds.height > 0 else {
            return
        }
        let buttonFrame = addButton.convert(addButton.bounds, to: videoStripScrollView)
        let leadingBoundary = max(0, min(bounds.width, buttonFrame.minX - bounds.minX))
        let trailingBoundary = max(leadingBoundary, min(bounds.width, buttonFrame.maxX - bounds.minX))
        let fadeInEnd = min(leadingBoundary + addButtonMaskPadding, trailingBoundary)
        let fadeOutEnd = min(trailingBoundary + addButtonMaskPadding, bounds.width)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        addButtonMaskLayer.frame = bounds
        addButtonMaskLayer.locations = [
            0,
            NSNumber(value: Double(leadingBoundary / bounds.width)),
            NSNumber(value: Double(fadeInEnd / bounds.width)),
            NSNumber(value: Double(trailingBoundary / bounds.width)),
            NSNumber(value: Double(fadeOutEnd / bounds.width)),
            1
        ]
        videoStripScrollView.layer.mask = addButtonMaskLayer
        CATransaction.commit()
    }

    private func updateVideoStripInsets() {
        guard videoStripWidth > 0,
              videoStripScrollView.bounds.width > 0 else {
            return
        }
        let halfWidth = videoStripScrollView.bounds.width / 2
        let inset = UIEdgeInsets(top: 0, left: max(0, halfWidth - videoStripStartX), bottom: 0, right: halfWidth)

        guard videoStripScrollView.contentInset != inset else { return }
        isUpdatingVideoStripScroll = true
        videoStripScrollView.contentInset = inset
        videoStripScrollView.scrollIndicatorInsets = inset
        isUpdatingVideoStripScroll = false
        if !isScrubbing {
            scrollVideoStrip(to: currentTime)
        }
    }

    private func scrollVideoStrip(to seconds: Double) {
        guard duration > 0,
              duration.isFinite,
              seconds.isFinite,
              videoStripWidth > 0 else {
            return
        }
        let ratio = max(0, min(1, seconds / duration))

        let videoStripPosition = videoStripStartX + videoStripWidth * ratio
        let targetOffsetX = videoStripPosition - videoStripScrollView.bounds.width / 2
        let minOffsetX = -videoStripScrollView.contentInset.left
        let maxOffsetX = max(minOffsetX, videoStripScrollView.contentSize.width - videoStripScrollView.bounds.width + videoStripScrollView.contentInset.right)
        let clampedOffsetX = min(max(targetOffsetX, minOffsetX), maxOffsetX)

        guard abs(videoStripScrollView.contentOffset.x - clampedOffsetX) > 0.01 else { return }
        isUpdatingVideoStripScroll = true
        videoStripScrollView.setContentOffset(CGPoint(x: clampedOffsetX, y: videoStripScrollView.contentOffset.y), animated: false)

        isUpdatingVideoStripScroll = false
    }

    private func makeVideoStripItem(width: CGFloat) -> TimelineStripItemView {
        let item = TimelineStripItemView()
        item.snp.makeConstraints { make in
            make.width.equalTo(width)
        }
        return item
    }

    private func generateThumbnails(for asset: AVAsset, at seconds: [Double], imageViews: [UIImageView]) {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let maximumDimension = max(videoStripThumbnailWidth, 58) * max(1, scale) * 2
        generator.maximumSize = CGSize(width: maximumDimension, height: maximumDimension)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        thumbnailGenerators.append(generator)
        let task = Task { @MainActor in
            for (index, seconds) in seconds.enumerated() {
                guard !Task.isCancelled else { return }
                let time = CMTime(seconds: seconds, preferredTimescale: 600)
                let result = try? await generator.image(at: time)
                guard !Task.isCancelled else { return }
                imageViews[index].image = result.map {
                    UIImage(cgImage: $0.image)
                }
            }
        }
        thumbnailTasks.append(task)
    }

    private func videoStripTime(at scrollView: UIScrollView) -> Double {
        guard duration > 0,
              videoStripWidth > 0 else {
            return 0
        }
        let centerX = scrollView.contentOffset.x + scrollView.bounds.width / 2
        let ratio = max(0, min(1, (centerX - videoStripStartX) / videoStripWidth))
        return duration * Double(ratio)
    }

    private func finishScrubbing() {
        guard isScrubbing else { return }
        isScrubbing = false
        delegate?.timelineStripView(self, didEndScrubbingAt: videoStripTime(at: videoStripScrollView))
    }

    // MARK: - Action

    @objc
    private func addButtonAction() {
        delegate?.timelineStripViewDidRequestAddAsset(self)
    }

    @objc
    private func soundButtonAction() {
        delegate?.timelineStripViewDidRequestToggleSound(self)
    }

    @objc
    private func videoStripSelectionButtonAction(_ gesture: UITapGestureRecognizer) {
        guard let stack = gesture.view as? UIStackView else { return }
        let wasSelected = selectedVideoStripStackView === stack
        selectedVideoStripStackView?.layer.borderWidth = 0
        selectedVideoStripStackView = wasSelected ? nil : stack
        stack.layer.borderWidth = wasSelected ? 0 : 2
    }
}

// MARK: - UIScrollViewDelegate

extension TimelineStripView: UIScrollViewDelegate {

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard duration > 0 else { return }
        isScrubbing = true
        delegate?.timelineStripViewDidBeginScrubbing(self)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateAddButtonMask()
        guard isScrubbing,
              !isUpdatingVideoStripScroll else {
            return
        }
        let seconds = videoStripTime(at: scrollView)
        updatePlaybackTime(seconds, followsPlayback: false)
        delegate?.timelineStripView(self, didScrubTo: seconds)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            finishScrubbing()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        finishScrubbing()
    }
}

private final class TimelineStripItemView: UIView {

    // MARK: - Properties

    internal lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AudioVideoAppearance.controlBackgroundColor
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()

    // MARK: - Life Cycle

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Private

    private func installUI() {
        addSubview(imageView)
    }

    private func makeConstraints() {
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
}
