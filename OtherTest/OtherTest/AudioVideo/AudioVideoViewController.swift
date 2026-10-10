//
//  AudioVideoViewController.swift
//  OtherTest
//
//  A minimal video preview with a video strip and a separate timeline.
//

import AVFoundation
import Photos
import PhotosUI
import SnapKit
import UIKit
import UniformTypeIdentifiers

final class AudioVideoViewController: UIViewController {
    
    private var timeObserver: Any?

    private var playerItemStatusObservation: NSKeyValueObservation?

    private var isVideoReady = false

    private var playbackDisplayLink: CADisplayLink?

    private var videoLoadTask: Task<Void, Never>?

    private var thumbnailTasks: [Task<Void, Never>] = []

    private var thumbnailGenerators: [AVAssetImageGenerator] = []

    private var temporaryVideoURLs: [URL] = []

    private var videoClips: [AVAsset] = []

    private var isImportingVideo = false
    
    private var currentAsset: AVAsset?

    private var isSavingVideo = false
    
    private var duration: Double = 0
    
    private var isFullscreen = false
    
    private var hasPresentedPicker = false
    
    private var isMovingVideoStrip = false

    private var isFinishingVideoStripScrub = false

    private var shouldResumePlaybackAfterMoving = false

    private var pendingSeekTime: CMTime?

    private var isSeekInProgress = false

    private var seekGeneration = UUID()
    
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

    private lazy var playerContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        return view
    }()

    private lazy var emptyStateLabel: UILabel = {
        let label = UILabel()
        label.text = "正在打开相册…"
        label.textColor = .white
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    private lazy var playerLayer: AVPlayerLayer = {
        let layer = AVPlayerLayer()
        layer.player = player
        layer.videoGravity = .resizeAspect
        return layer
    }()
    
    private lazy var player: AVPlayer = {
        let player = AVPlayer()
        player.actionAtItemEnd = .pause
        return player
    }()

    private lazy var controlsView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        return view
    }()

    private lazy var playPauseButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("暂停", for: .normal)
        button.setImage(UIImage(systemName: "pause.fill"), for: .normal)
        button.tintColor = .label
        button.addTarget(self, action: #selector(playPauseButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var fullscreenButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("全屏", for: .normal)
        button.setImage(UIImage(systemName: "arrow.up.left.and.arrow.down.right"), for: .normal)
        button.tintColor = .label
        button.addTarget(self, action: #selector(fullscreenButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var saveButton: UIBarButtonItem = {
        let button = UIBarButtonItem(title: "保存到相册", style: .plain, target: self, action: #selector(saveButtonAction))
        button.isEnabled = false
        return button
    }()

    private lazy var videoStripScrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.backgroundColor = .systemBackground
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
        button.backgroundColor = .secondarySystemBackground
        button.layer.cornerRadius = soundButtonSize / 2
        button.addTarget(self, action: #selector(soundButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var addButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "plus"), for: .normal)
        button.accessibilityLabel = "添加视频"
        button.backgroundColor = .secondarySystemBackground
        button.layer.cornerRadius = 6
        button.addTarget(self, action: #selector(addButtonAction), for: .touchUpInside)
        return button
    }()

    // 直接控制滚动内容的透明度：按钮左侧不可见，按钮下方半透明，右侧正常显示。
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

    // 刻度栏固定在可见区域，通过滚动偏移更新内部刻度，不随内容容器移出屏幕。
    private lazy var timelineView: TimelineView = {
        let view = TimelineView()
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        view.backgroundColor = .systemBackground
        view.contentMode = .redraw
        return view
    }()
    
    // 外层只负责首尾拼接，每次导入都创建独立的 videoStripStackView。
    private lazy var videoStripsStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()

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
        // 优先识别拖动，避免滑动视频条时误切换边框。
        videoStripTapGesture.require(toFail: videoStripScrollView.panGestureRecognizer)
        stack.addGestureRecognizer(videoStripTapGesture)
        return stack
    }

    private lazy var videoCursorView: UIView = {
        let view = UIView()
        view.isHidden = true
        view.backgroundColor = .systemOrange
        view.layer.cornerRadius = 1
        view.isUserInteractionEnabled = false
        return view
    }()

    private lazy var timelineTotalTimeLabel: UILabel = {
        let label = UILabel()
        label.text = "00:00 / 00:00"
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabel
        label.textAlignment = .left
        label.backgroundColor = .systemBackground
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.lineBreakMode = .byClipping
        return label
    }()

    // 总时间区域位于刻度栏上层；刻度在到达遮挡边界前先经过渐隐区。
    private lazy var timelineMaskView: UIView = {
        let view = UIView()
        view.backgroundColor = .systemBackground
        view.isUserInteractionEnabled = false
        return view
    }()
    
    private lazy var speedSlider: UISlider = {
        let slider = UISlider()
        slider.minimumValue = 1
        slider.maximumValue = 10
//        slider.addTarget(self, action: #selector(sliderValueChangedAction(_:)), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderEndAction(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return slider
    }()
    
    //MARK: - LifeCycle

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        configurePlayer()
        configureAudioSession()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startPlaybackDisplayLink()
        if !hasPresentedPicker && currentAsset == nil {
            hasPresentedPicker = true
            presentVideoPicker()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer.frame = playerContainerView.bounds
        updateVideoStripInsets()
        updateAddButtonMask()
        updateTimeline()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        playbackDisplayLink?.invalidate()
        playbackDisplayLink = nil
        cancelVideoStripMoving()
        player.pause()
    }

    deinit {
        playbackDisplayLink?.invalidate()
        videoLoadTask?.cancel()
        thumbnailTasks.forEach { $0.cancel() }
        thumbnailGenerators.forEach { $0.cancelAllCGImageGeneration() }
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        temporaryVideoURLs.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    // MARK: - Private
    
    private func installUI() {
        title = "AudioVideo"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = saveButton

        view.addSubview(playerContainerView)
        view.addSubview(controlsView)
        view.addSubview(videoStripScrollView)
        view.addSubview(timelineView)
        view.addSubview(timelineMaskView)
        view.addSubview(videoCursorView)
        view.addSubview(timelineTotalTimeLabel)
        view.addSubview(addButton)
        view.addSubview(speedSlider)
        
        playerContainerView.addSubview(emptyStateLabel)

        controlsView.addSubview(playPauseButton)
        controlsView.addSubview(fullscreenButton)

        videoStripScrollView.addSubview(videoStripContentView)
        videoStripContentView.addSubview(videoStripsStackView)
        videoStripContentView.addSubview(soundButton)
        updateVideoControlsVisibility()
    }

    private func makeConstraints() {
        
        playerContainerView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(playerContainerView.snp.width).multipliedBy(9.0 / 16.0)
        }
        
        emptyStateLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        
        controlsView.snp.makeConstraints { make in
            make.top.equalTo(playerContainerView.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(52)
        }
        
        playPauseButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.centerY.equalToSuperview()
            make.height.equalTo(40)
        }
        
        fullscreenButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.centerY.equalToSuperview()
            make.height.equalTo(40)
        }
        
        videoStripScrollView.snp.makeConstraints { make in
            make.top.equalTo(controlsView.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(104)
        }
        
        videoStripContentView.snp.makeConstraints { make in
            make.edges.equalTo(videoStripScrollView.contentLayoutGuide) // 完整滚动内容的布局范围，可以比窗口更宽
            make.height.equalTo(videoStripScrollView.frameLayoutGuide)  // 屏幕上能看到的窗口大小
        }
        
        timelineView.snp.makeConstraints { make in
            make.top.equalTo(controlsView.snp.bottom).offset(10)
            make.leading.equalToSuperview()
            make.trailing.equalToSuperview().inset(8)
            make.height.equalTo(18)
        }

        timelineMaskView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.trailing.equalTo(timelineTotalTimeLabel.snp.trailing).offset(6)
            make.top.bottom.equalTo(timelineTotalTimeLabel)
        }

        videoStripsStackView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(36)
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

        // 位于滚动容器之外，固定在屏幕最左侧并覆盖在内容上方。
        addButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(12)
            make.centerY.equalTo(videoStripScrollView.snp.top).offset(65)
            make.size.equalTo(soundButtonSize)
        }

        videoCursorView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(controlsView.snp.bottom).offset(32)
            make.height.equalTo(66)
            make.width.equalTo(2)
        }
        
        timelineTotalTimeLabel.snp.makeConstraints { make in
            make.top.equalTo(controlsView.snp.bottom).offset(10)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.trailing.lessThanOrEqualTo(videoCursorView.snp.leading).offset(-12)
            make.height.equalTo(18)
        }
        
        speedSlider.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(self.videoStripScrollView.snp.bottom).offset(20)
            make.width.equalTo(300)
        }
    }

    private func configurePlayer() {
        playerContainerView.layer.addSublayer(playerLayer)
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] time in
            guard let self, !self.isMovingVideoStrip else { return }
            self.updatePlaybackUI(for: time.seconds)
        }
    }

    private func startPlaybackDisplayLink() {
        guard playbackDisplayLink == nil else { return }
        let target = PlaybackDisplayLinkTarget { [weak self] in
            guard let self, !self.isMovingVideoStrip else { return }
            self.scrollVideoStrip(to: self.player.currentTime().seconds)
        }
        let displayLink = CADisplayLink(target: target, selector: #selector(PlaybackDisplayLinkTarget.tick))
        displayLink.isPaused = player.rate == 0 || isMovingVideoStrip || isFullscreen
        displayLink.add(to: .main, forMode: .common)
        playbackDisplayLink = displayLink
        scrollVideoStrip(to: player.currentTime().seconds)
    }

    private func configureAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func presentVideoPicker() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .videos
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }
    
    //MARK: - Action

    @objc
    private func addButtonAction() {
        guard !isImportingVideo, !isSavingVideo, presentedViewController == nil else { return }
        presentVideoPicker()
    }

    @objc
    private func soundButtonAction() {
        player.isMuted.toggle()
        soundButton.setImage(UIImage(systemName: player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"), for: .normal)
    }

    @objc
    private func saveButtonAction() {
        guard isVideoReady, !isSavingVideo, let asset = currentAsset else { return }
        // 保存点击时的编辑状态；暂停时 player.rate 为 0，不能用它作为导出速度。
        let speed = Double(speedSlider.value)
        let isMuted = player.isMuted
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("AudioVideo-Edited-\(UUID().uuidString).mp4")

        isSavingVideo = true
        saveButton.title = "正在保存…"
        updateVideoControlsVisibility()
        self.view.isUserInteractionEnabled = false

        Task { @MainActor [weak self] in
            guard let self else { return }
            // 相册写入完成或失败后再清理，不能在 performChanges 完成之前删除文件。
            defer {
                try? FileManager.default.removeItem(at: outputURL)
                self.isSavingVideo = false
                self.saveButton.title = "保存到相册"
                self.updateVideoControlsVisibility()
                self.view.isUserInteractionEnabled = true
            }

            do {
                let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard authorization == .authorized else {
                    throw VideoSaveError.photoLibraryPermissionDenied
                }

                self.saveButton.title = "正在导出…"
                try await self.exportEditedVideo(asset: asset, speed: speed, isMuted: isMuted, to: outputURL)

                self.saveButton.title = "正在写入相册…"
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
                }
                self.showSaveResult(title: "保存成功", message: "编辑后的视频已保存到相册，原视频不会被修改。")
                self.view.isUserInteractionEnabled = true
            } catch {
                self.showSaveResult(title: "保存失败", message: error.localizedDescription)
                self.view.isUserInteractionEnabled = true
            }
        }
    }

    @objc
    private func videoStripSelectionButtonAction(_ gesture: UITapGestureRecognizer) {
        guard let stack = gesture.view as? UIStackView else { return }
        let wasSelected = selectedVideoStripStackView === stack
        selectedVideoStripStackView?.layer.borderWidth = 0
        selectedVideoStripStackView = wasSelected ? nil : stack
        stack.layer.borderWidth = wasSelected ? 0 : 2
    }

    @objc
    private func playPauseButtonAction() {
        guard player.currentItem != nil else { return }
        if isMovingVideoStrip {
            shouldResumePlaybackAfterMoving.toggle()
            updatePlayButton()
            return
        }
        if player.timeControlStatus == .playing {
            player.pause()
        } else {
            player.play()
        }
        updatePlayButton()
    }

    @objc
    private func fullscreenButtonAction() {
        isFullscreen.toggle()
        navigationController?.setNavigationBarHidden(isFullscreen, animated: true)
        videoStripScrollView.isHidden = isFullscreen
        updateVideoControlsVisibility()
        timelineView.isHidden = isFullscreen
        timelineTotalTimeLabel.isHidden = isFullscreen
        timelineMaskView.isHidden = isFullscreen
        controlsView.snp.remakeConstraints { make in
            if isFullscreen {
                make.left.right.bottom.equalToSuperview()
                make.height.equalTo(52)
            } else {
                make.top.equalTo(playerContainerView.snp.bottom)
                make.left.right.equalToSuperview()
                make.height.equalTo(52)
            }
        }
        playerContainerView.snp.remakeConstraints { make in
            if isFullscreen {
                make.edges.equalToSuperview()
            } else {
                make.top.left.right.equalTo(view.safeAreaLayoutGuide)
                make.height.equalTo(playerContainerView.snp.width).multipliedBy(9.0 / 16.0)
            }
        }
        fullscreenButton.setTitle(isFullscreen ? "退出全屏" : "全屏", for: .normal)
        fullscreenButton.setImage(UIImage(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"), for: .normal)
        UIView.animate(withDuration: 0.25) {
            self.view.layoutIfNeeded()
        }
        updatePlayButton()
    }

    private func updatePlayButton() {
        playbackDisplayLink?.isPaused = player.rate == 0 || isMovingVideoStrip || isFullscreen
        let playing = isMovingVideoStrip ? shouldResumePlaybackAfterMoving : player.timeControlStatus == .playing
        playPauseButton.setTitle(playing ? "暂停" : "播放", for: .normal)
        playPauseButton.setImage(UIImage(systemName: playing ? "pause.fill" : "play.fill"), for: .normal)
    }

    // sourceURL 已在相册回调中复制，异步加载时不会因临时文件失效而丢失素材。
    private func prepareVideo(from sourceURL: URL) {
        videoLoadTask = Task { @MainActor [weak self] in
            var didAppendVideo = false
            defer {
                if !didAppendVideo {
                    try? FileManager.default.removeItem(at: sourceURL)
                }
                self?.isImportingVideo = false
                self?.updateVideoControlsVisibility()
            }
            guard let self else { return }
            do {
                let asset = AVURLAsset(url: sourceURL)
                let clipDuration = try await asset.load(.duration)
                guard clipDuration.seconds.isFinite, clipDuration.seconds > 0 else {
                    throw VideoImportError.invalidVideo
                }
                let composition = try await self.makeVideoCompositionAsset(from: self.videoClips + [asset])
                var configuration = try await AVVideoComposition.Configuration(for: composition)
                configuration.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
                configuration.frameDuration = CMTime(value: 1, timescale: 30)
                try Task.checkCancellation()

                let previousTime = self.player.currentTime()
                self.cancelVideoStripMoving()
                self.player.pause()
                self.playerItemStatusObservation = nil
                self.isVideoReady = false
                self.videoClips.append(asset)
                self.temporaryVideoURLs.append(sourceURL)
                didAppendVideo = true
                self.currentAsset = composition
                self.duration = composition.duration.seconds
                let item = AVPlayerItem(asset: composition)
                item.videoComposition = AVVideoComposition(configuration: configuration)
                self.player.replaceCurrentItem(with: item)
                self.observeVideoReadiness(of: item)
                self.appendVideoStrip(for: asset, duration: clipDuration.seconds)
                if previousTime.isValid, previousTime.seconds.isFinite {
                    await self.player.seek(to: previousTime, toleranceBefore: .zero, toleranceAfter: .zero)
                }
                self.updatePlaybackUI(for: previousTime.seconds)
            } catch is CancellationError {
                return
            } catch {
                self.showVideoImportFailure(error)
            }
        }
    }

    private func makeVideoCompositionAsset(from assets: [AVAsset]) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        var insertionTime = CMTime.zero
        for asset in assets {
            try Task.checkCancellation()
            let clipDuration = try await asset.load(.duration)
            let timeRange = CMTimeRange(start: .zero, duration: clipDuration)
            guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first,
                  let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw VideoImportError.invalidVideo
            }
            // 每段使用独立轨道，保留各自的方向；自动生成的合成指令按时间段播放。
            try videoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: insertionTime)
            videoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
            if let sourceAudioTrack = try await asset.loadTracks(withMediaType: .audio).first,
               let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let audioRange = try await sourceAudioTrack.load(.timeRange)
                let availableRange = CMTimeRangeGetIntersection(timeRange, otherRange: audioRange)
                if availableRange.duration.seconds > 0 {
                    try audioTrack.insertTimeRange(availableRange, of: sourceAudioTrack, at: CMTimeAdd(insertionTime, availableRange.start))
                }
            }
            insertionTime = CMTimeAdd(insertionTime, clipDuration)
        }
        return composition
    }

    private func showVideoImportFailure(_ error: Error) {
        emptyStateLabel.text = "视频读取失败，请点击 + 重试"
        emptyStateLabel.isHidden = currentAsset != nil
        showSaveResult(title: "添加失败", message: error.localizedDescription)
    }

    private func updateVideoControlsVisibility() {
        let hidden = !isVideoReady || videoStripWidth <= 0 || isFullscreen
        videoCursorView.isHidden = hidden
        soundButton.isHidden = hidden
        addButton.isHidden = isFullscreen
        addButton.isEnabled = !isImportingVideo && !isSavingVideo
        saveButton.isEnabled = isVideoReady && currentAsset != nil && !isSavingVideo && !isImportingVideo
        speedSlider.isEnabled = isVideoReady && !isSavingVideo
        soundButton.isEnabled = !isSavingVideo
    }

    private func observeVideoReadiness(of item: AVPlayerItem) {
        playerItemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player.currentItem === item else { return }
                self.isVideoReady = item.status == .readyToPlay
                self.updateVideoControlsVisibility()
                self.emptyStateLabel.isHidden = self.isVideoReady
                if item.status == .failed {
                    self.emptyStateLabel.text = "视频读取失败"
                }
            }
        }
    }

    // 将秒数格式化为 分钟:秒
    private func timecode(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
    
    @objc
    private func sliderValueChangedAction(_ sender: UISlider) {
        
    }
    
    @objc
    private func sliderEndAction(_ sender: UISlider) {
        player.defaultRate = sender.value
        player.rate = speedSlider.value
    }

    // MARK: - Video Export

    private func exportEditedVideo(asset: AVAsset, speed: Double, isMuted: Bool, to outputURL: URL) async throws {
        // outputURL：导出文件的目标位置，此方法只生成文件，不负责写入相册。
        // 读取素材的总时长
        let sourceDuration = try await asset.load(.duration)
        // start = .zero：从素材的第 0 秒开始；duration：取完整素材，而不是当前播放过的部分
        let sourceTimeRange = CMTimeRange(start: .zero, duration: sourceDuration)
        
        // 保留全部拼接轨道，不能仅导出第一段视频。
        guard let composition = asset.mutableCopy() as? AVMutableComposition else {
            throw VideoImportError.invalidVideo
        }
        if isMuted {
            for audioTrack in composition.tracks(withMediaType: .audio) {
                composition.removeTrack(audioTrack)
            }
        }

        // 整体缩放音视频时长
        let outputDuration = CMTimeMultiplyByFloat64(sourceDuration, multiplier: 1.0 / speed)
        composition.scaleTimeRange(sourceTimeRange, toDuration: outputDuration)

        // Configuration 是可修改的配置值，最后再用它创建 AVVideoComposition。
        var configuration = try await AVVideoComposition.Configuration(for: composition)
        configuration.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
        configuration.frameDuration = CMTime(value: 1, timescale: 30)   // 每一帧占 1 / 30 秒，即输出 30 FPS

        // 创建导出会话，输入是编辑后的组合。
        let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
        exporter.videoComposition = AVVideoComposition(configuration: configuration)
        try await exporter.export(to: outputURL, as: .mp4)
    }

    private func showSaveResult(title: String, message: String) {
        // 离开页面后仍允许已发起的保存完成，但不在别的页面弹出提示。
        guard viewIfLoaded?.window != nil, presentedViewController == nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "确定", style: .default))
        present(alert, animated: true)
    }
    
    //MARK: - Video Strip & Timeline

    private func updateAddButtonMask() {
        let bounds = videoStripScrollView.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let buttonFrame = addButton.convert(addButton.bounds, to: videoStripScrollView)
        let leadingBoundary = max(0, min(bounds.width, buttonFrame.minX - bounds.minX))
        let trailingBoundary = max(leadingBoundary, min(bounds.width, buttonFrame.maxX - bounds.minX))
        let fadeInEnd = min(leadingBoundary + addButtonMaskPadding, trailingBoundary)
        let fadeOutEnd = min(trailingBoundary + addButtonMaskPadding, bounds.width)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // UIScrollView 的 bounds.origin 随滚动改变，蒙版同步更新以固定在屏幕位置。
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

    private func appendVideoStrip(for asset: AVAsset, duration clipDuration: Double) {
        let videoStripStackView = makeVideoStripStackView()
        // 所有视频共用同一时间比例，追加后旧片段宽度和游标映射保持不变。
        let pointsPerSecond = videoStripThumbnailWidth / 2
        let clipWidth = CGFloat(clipDuration) * pointsPerSecond
        let count = max(1, Int(ceil(clipWidth / videoStripThumbnailWidth)))
        let itemWidth = clipWidth / CGFloat(count)
        let thumbnailTimes = (0..<count).map { min(Double($0) * clipDuration / Double(count), max(0, clipDuration - 0.01)) }
        var imageViews: [UIImageView] = []
        for _ in thumbnailTimes {
            let itemView = makeVideoStripItem(width: itemWidth)
            videoStripStackView.addArrangedSubview(itemView)
            imageViews.append(itemView.imageView)
        }
        videoStripsStackView.addArrangedSubview(videoStripStackView)
        videoStripWidth += clipWidth
        generateThumbnails(for: asset, at: thumbnailTimes, imageViews: imageViews)
        view.layoutIfNeeded()
        updateVideoStripInsets() // 设置视频条两端的滚动留白，使起点和终点都能移动到中央游标下方。
        scrollVideoStrip(to: player.currentTime().seconds) // 根据播放器当前时间定位视频条；当前时间为 0 时，第一个缩略图左边缘对齐游标。
        updateTimeline()
        updateVideoControlsVisibility()
    }
    
    private func updatePlaybackUI(for seconds: Double) {
        guard duration > 0, duration.isFinite else { return }
        if !isMovingVideoStrip, player.rate == 0 {
            scrollVideoStrip(to: seconds)
        }
        let text = "\(timecode(seconds)) / \(timecode(duration))"
        if timelineTotalTimeLabel.text != text {
            timelineTotalTimeLabel.text = text
        }
        updatePlayButton()
    }

    private func updateVideoStripInsets() {
        guard videoStripWidth > 0, videoStripScrollView.bounds.width > 0 else { return }
        let halfWidth = videoStripScrollView.bounds.width / 2
        let inset = UIEdgeInsets(top: 0, left: max(0, halfWidth - videoStripStartX), bottom: 0, right: halfWidth)
        
        guard videoStripScrollView.contentInset != inset else { return } // 留白未变化时直接返回，避免每次布局都重复赋值和重新定位。
        isUpdatingVideoStripScroll = true
        videoStripScrollView.contentInset = inset // 最左侧允许的 contentOffset.x 为 -inset.left。
        videoStripScrollView.scrollIndicatorInsets = inset // 同步滚动指示器的留白；当前水平指示器虽隐藏，仍保持配置一致。
        isUpdatingVideoStripScroll = false
        if !isMovingVideoStrip {
            scrollVideoStrip(to: player.currentTime().seconds)
        }
    }

    private func scrollVideoStrip(to seconds: Double, animated: Bool = false) {
        guard duration > 0, duration.isFinite, seconds.isFinite, videoStripWidth > 0 else { return }
        let ratio = max(0, min(1, seconds / duration)) // 将目标时间归一化为 0...1 的进度，超出视频范围的时间会被限制在起点或终点
        
        let videoStripPosition = videoStripStartX + videoStripWidth * ratio
        let targetOffsetX = videoStripPosition - videoStripScrollView.bounds.width / 2 // 内容坐标减去半个可见宽度，得到能将该位置放到中央游标下方的滚动偏移。
        let minOffsetX = -videoStripScrollView.contentInset.left // 计算最左侧允许偏移；起点可为负数，因为左侧 contentInset 允许显示空白区域。
        let maxOffsetX = max(minOffsetX, videoStripScrollView.contentSize.width - videoStripScrollView.bounds.width + videoStripScrollView.contentInset.right) // 最右偏移 = 内容宽 - 可见宽 + 右留白；至少不小于最左偏移。
        let clampedOffsetX = min(max(targetOffsetX, minOffsetX), maxOffsetX)
        
        // 保留亚像素移动，0.5pt 的阈值会让低速播放跳过多个刷新帧。
        guard abs(videoStripScrollView.contentOffset.x - clampedOffsetX) > 0.01 else { return }
        isUpdatingVideoStripScroll = true // 在调用 setContentOffset 前标记程序更新，避免滚动回调再次触发播放器 seek。
        videoStripScrollView.setContentOffset(CGPoint(x: clampedOffsetX, y: videoStripScrollView.contentOffset.y), animated: animated)
        
        if !animated {
            isUpdatingVideoStripScroll = false
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.isUpdatingVideoStripScroll = false
            }
        }
    }
    
    // 同步链路：播放时间 -> scrollVideoStrip 计算 contentOffset -> 本方法读取实际滚动位置 -> TimelineView 重绘刻度。
    // 用户拖动时顺序相反：contentOffset -> 更新刻度位置，同时由滚动代理反算播放时间并 seek。
    private func updateTimeline() {
        // 得到“0 秒刻度”在时间条中的横坐标；允许为负值。
        let zeroPosition = videoStripScrollView.convert(CGPoint(x: videoStripStartX, y: 0), to: timelineView).x
        // 渐隐区从该边界向右延伸，确保与标签实际位置对齐。
        let fadeBoundary = timelineMaskView.convert(CGPoint(x: timelineMaskView.bounds.maxX, y: 0), to: timelineView).x
        timelineView.update(duration: duration, videoStripWidth: videoStripWidth, zeroPosition: zeroPosition, fadeBoundary: fadeBoundary)
    }

    private func makeVideoStripItem(width: CGFloat) -> VideoStripItemView {
        let item = VideoStripItemView()
        item.snp.makeConstraints { make in
            make.width.equalTo(width)
        }
        return item
    }

    private func generateThumbnails(for asset: AVAsset, at seconds: [Double], imageViews: [UIImageView]) {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let scale = view.window?.screen.scale ?? traitCollection.displayScale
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
                imageViews[index].image = result.map { UIImage(cgImage: $0.image) }
            }
        }
        thumbnailTasks.append(task)
    }

    private func videoStripTime(at scrollView: UIScrollView) -> Double {
        guard duration > 0, videoStripWidth > 0 else { return 0 }
        let centerX = scrollView.contentOffset.x + scrollView.bounds.width / 2
        let ratio = max(0, min(1, (centerX - videoStripStartX) / videoStripWidth))
        return duration * Double(ratio)
    }

    private func requestVideoStripSeek(to seconds: Double) {
        pendingSeekTime = CMTime(seconds: seconds, preferredTimescale: 600)
        performPendingVideoStripSeek()
    }

    private func performPendingVideoStripSeek() {
        guard !isSeekInProgress, let time = pendingSeekTime else { return }
        pendingSeekTime = nil
        isSeekInProgress = true
        let generation = seekGeneration
        // 拖动中允许近似帧以降低解码成本，松手后最后一次定位使用精确时间。
        let tolerance = isFinishingVideoStripScrub ? CMTime.zero : CMTime(seconds: 0.1, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, self.seekGeneration == generation else { return }
                self.isSeekInProgress = false
                if self.pendingSeekTime != nil {
                    self.performPendingVideoStripSeek()
                } else if self.isFinishingVideoStripScrub {
                    let shouldResume = finished && self.shouldResumePlaybackAfterMoving
                    self.isMovingVideoStrip = false
                    self.isFinishingVideoStripScrub = false
                    self.shouldResumePlaybackAfterMoving = false
                    self.scrollVideoStrip(to: self.player.currentTime().seconds)
                    if shouldResume {
                        self.player.play()
                    }
                    self.updatePlaybackUI(for: self.player.currentTime().seconds)
                }
            }
        }
    }

    private func finishVideoStripMoving() {
        guard isMovingVideoStrip, !isFinishingVideoStripScrub else { return }
        isFinishingVideoStripScrub = true
        requestVideoStripSeek(to: videoStripTime(at: videoStripScrollView))
    }

    private func cancelVideoStripMoving() {
        // 让旧 completion 失效，避免离开页面或切换视频后恢复旧播放状态。
        seekGeneration = UUID()
        player.currentItem?.cancelPendingSeeks()
        pendingSeekTime = nil
        isSeekInProgress = false
        isMovingVideoStrip = false
        isFinishingVideoStripScrub = false
        shouldResumePlaybackAfterMoving = false
    }

}

private enum VideoSaveError: LocalizedError {
    case photoLibraryPermissionDenied

    var errorDescription: String? {
        switch self {
        case .photoLibraryPermissionDenied:
            return "请在系统设置中允许此 App 向相册添加照片和视频。"
        }
    }
}

private enum VideoImportError: LocalizedError {
    case invalidVideo

    var errorDescription: String? {
        "无法读取有效的视频内容，请选择其他视频。"
    }
}


//MARK: - UIScrollViewDelegate

extension AudioVideoViewController: UIScrollViewDelegate {
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === videoStripScrollView, duration > 0 else { return }
        let shouldResume = isMovingVideoStrip ? shouldResumePlaybackAfterMoving : player.rate > 0
        cancelVideoStripMoving()
        shouldResumePlaybackAfterMoving = shouldResume
        isMovingVideoStrip = true
        player.pause()
        updatePlayButton()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === videoStripScrollView else { return }
        updateAddButtonMask()
        updateTimeline() // 自动播放、手动拖动和回弹都同步刻度
        guard duration > 0, videoStripWidth > 0, isMovingVideoStrip, !isFinishingVideoStripScrub, !isUpdatingVideoStripScroll else { return }
        let seconds = videoStripTime(at: scrollView)
        requestVideoStripSeek(to: seconds)
        updatePlaybackUI(for: seconds)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard scrollView === videoStripScrollView else { return }
        if !decelerate {
            finishVideoStripMoving()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView === videoStripScrollView else { return }
        finishVideoStripMoving()
    }
}

//MARK: - PHPickerViewControllerDelegate

extension AudioVideoViewController: PHPickerViewControllerDelegate {
    public func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let result = results.first else {
            if currentAsset == nil {
                emptyStateLabel.text = "点击 + 添加视频"
            }
            return
        }
        loadVideo(from: result.itemProvider)
    }

    private func loadVideo(from provider: NSItemProvider) {
        guard !isImportingVideo else { return }
        guard provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) else {
            showVideoImportFailure(VideoImportError.invalidVideo)
            return
        }
        isImportingVideo = true
        updateVideoControlsVisibility()
        if currentAsset == nil {
            emptyStateLabel.text = "正在读取视频…"
            emptyStateLabel.isHidden = false
        }
        
        provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, error in
            // 相册提供的 URL 只保证在回调内有效，必须先复制再切回主线程。
            let result: Result<URL, Error> = Result {
                guard let url else { throw error ?? VideoImportError.invalidVideo }
                let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
                let destinationURL = FileManager.default.temporaryDirectory.appendingPathComponent("AudioVideo-\(UUID().uuidString).\(ext)")
                try FileManager.default.copyItem(at: url, to: destinationURL)
                return destinationURL
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    if case .success(let url) = result { try? FileManager.default.removeItem(at: url) }
                    return
                }
                switch result {
                case .success(let url):
                    self.prepareVideo(from: url)
                case .failure(let error):
                    self.isImportingVideo = false
                    self.updateVideoControlsVisibility()
                    self.showVideoImportFailure(error)
                }
            }
        }
    }
}

// CADisplayLink 会强持有 target，通过弱引用回调避免控制器无法释放。
private final class PlaybackDisplayLinkTarget: NSObject {
    private let onTick: () -> Void

    init(onTick: @escaping () -> Void) {
        self.onTick = onTick
        super.init()
    }

    @objc func tick() {
        onTick()
    }
}

private final class VideoStripItemView: UIView {
    
    lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = .tertiarySystemFill
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}


private final class TimelineView: UIView {
    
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
