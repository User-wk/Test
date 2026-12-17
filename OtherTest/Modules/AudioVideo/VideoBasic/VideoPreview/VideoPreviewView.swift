//
//  VideoPreviewView.swift
//  AudioVideo
//
//  Created by user on 2026/12/03.

import AVFoundation
import SnapKit
import UIKit

private final class PlaybackSurfaceView: UIView {

    // playerLayer 只是方便访问的计算属性
    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    // UIView 自带一个 layer，其类型是 CALayer
    // 重写layerClass,告诉它UIKit，要采用一个AVPlayerLayer作为layer
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }
}

private final class PlaybackDisplayLinkTarget: NSObject {
    /// 保存每次屏幕刷新时需要执行的进度同步操作。
    private let onTick: () -> Void

    internal init(onTick: @escaping () -> Void) {
        self.onTick = onTick
        super.init()
    }

    /// 供 CADisplayLink 的 selector 调用。
    @objc
    internal func tick() {
        onTick()
    }
}

@MainActor
protocol VideoPreviewViewDelegate: AnyObject {
    /// 通知外部当前播放位置或用户拖动到的位置，单位为秒。
    func videoPreviewView(_ previewView: VideoPreviewView, didUpdateTime seconds: Double)
    /// 通知外部当前视频是否已准备好播放。
    func videoPreviewView(_ previewView: VideoPreviewView, didChangeReadiness isReady: Bool)
    /// 通知外部切换全屏状态，由外部调整预览视图的展示方式。
    func videoPreviewView(_ previewView: VideoPreviewView, didChangeFullscreen isFullscreen: Bool)
    /// 识别到缩放手势，外部处理
    func videoPreviewView(_ previewView: VideoPreviewView, didScaleBy factor: CGFloat)
    /// 通知外部视频内容的平移增量，以显示画布的宽高为单位。
    func videoPreviewView(_ previewView: VideoPreviewView, didMoveBy offset: CGPoint)
}

final class VideoPreviewView: UIView {

    internal weak var delegate: VideoPreviewViewDelegate?

    internal private(set) var isReady = false {
        didSet {
            canvasPinchGesture.isEnabled = isReady
            canvasPanGesture.isEnabled = isReady
            delegate?.videoPreviewView(self, didChangeReadiness: isReady)
        }
    }

    internal private(set) var isFullscreen = false
    internal private(set) var duration: Double = 0
    
    internal var currentTime: Double {
        player.currentTime().seconds
    }
    
    internal var isMuted: Bool {
        get { player.isMuted }
        set { player.isMuted = newValue }
    }

    internal var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }

    internal var playbackRate: Float {
        get { player.defaultRate }
        set {
            player.defaultRate = newValue
            if player.rate != 0 {
                player.rate = newValue
            }
            updatePlayButton()
        }
    }

    /// 持有当前播放项的状态观察；置空时解除旧播放项的观察。
    private var playerItemStatusObservation: NSKeyValueObservation?
    /// 独立监听播放状态，确保播放结束后仍能刷新按钮。
    private var playerTimeControlStatusObservation: NSKeyValueObservation?
    /// 按屏幕刷新节奏同步播放进度，可根据播放状态暂停回调。
    private var playbackDisplayLink: CADisplayLink?
    /// 同一屏幕刷新周期内只处理最后一次拖动位置。
    private var pendingScrubTime: Double?
    /// 从开始拖动到惯性滚动结束、最终定位完成前，屏蔽播放器进度同步。
    private var isScrubbing = false
    /// 用户已经结束拖动，正在等待最终定位完成。
    private var isFinishingScrub = false
    /// 保存最新的待定位时间；连续拖动时，新位置覆盖尚未执行的旧位置。
    private var pendingSeekTime: CMTime?
    /// 标记当前是否有定位请求正在执行，让拖动定位按顺序进行。
    private var isSeekInProgress = false
    /// 标识当前一轮拖动，取消时更换标识，使旧定位回调失效。
    private var seekGeneration = UUID()

    private lazy var canvasPinchGesture: UIPinchGestureRecognizer = {
        let gesture = UIPinchGestureRecognizer(target: self, action: #selector(canvasPinchAction(_:)))
        gesture.isEnabled = false
        return gesture
    }()
    
    private lazy var canvasPanGesture: UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target: self, action: #selector(canvasPanAction(_:)))
        gesture.maximumNumberOfTouches = 1
        gesture.isEnabled = false
        return gesture
    }()

    private lazy var player: AVPlayer = {
        let player = AVPlayer()
        player.actionAtItemEnd = .pause
        return player
    }()

    // preview 收到的已经是一张包含背景和前景的完整视频帧，因此界面层不需要再添加一个 Canvas 视图来显示背景
    private lazy var playerContainerView: PlaybackSurfaceView = {
        let playerContainerView = PlaybackSurfaceView()
        playerContainerView.backgroundColor = UIColor.gray  // 预览容器的颜色
        playerContainerView.playerLayer.player = player
        playerContainerView.playerLayer.videoGravity = .resizeAspect
        
        playerContainerView.addGestureRecognizer(canvasPinchGesture)
        playerContainerView.addGestureRecognizer(canvasPanGesture)
        return playerContainerView
    }()

    private lazy var controlsView: UIView = {
        let view = UIView()
        view.backgroundColor = AudioVideoAppearance.backgroundColor
        return view
    }()

    private lazy var playPauseButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "pause.fill"), for: .normal)
        button.tintColor = AudioVideoAppearance.textColor
        button.addTarget(self, action: #selector(playPauseButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var timeLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    private lazy var progressSlider: PlaybackProgressSlider = {
        let slider = PlaybackProgressSlider()
        slider.addTarget(self, action: #selector(progressSliderDidBeginScrubbing), for: .editingDidBegin)
        slider.addTarget(self, action: #selector(progressSliderValueChanged(_:)), for: .valueChanged)
        slider.addTarget(self, action: #selector(progressSliderDidEndScrubbing(_:)), for: .editingDidEnd)
        return slider
    }()

    private lazy var fullscreenButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "arrow.up.left.and.arrow.down.right"), for: .normal)
        button.tintColor = AudioVideoAppearance.textColor
        button.addTarget(self, action: #selector(fullscreenButtonAction), for: .touchUpInside)
        return button
    }()

    // MARK: - Life Cycle

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
        observePlaybackState()
        
        updatePlayButton()
        updateProgress(at: 0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // 停止屏幕刷新回调。
        playbackDisplayLink?.invalidate()
    }

    // MARK: - Public Play

    /// 替换预览内容并定位到指定时间，默认从开头开始。
    internal func setContent(_ content: AudioVideoContent, at seconds: Double = 0) {
        // 结束旧内容的拖动、暂停播放，并解除旧播放项的状态观察。
        cancelScrubbing()
        player.pause()
        playerItemStatusObservation = nil

        duration = content.duration
        isReady = false
        let item = AVPlayerItem(asset: content.asset)
        item.videoComposition = content.videoComposition
        item.audioMix = content.audioMix
        player.defaultRate = 1
        player.volume = 1
        player.isMuted = false
        player.replaceCurrentItem(with: item)
        observeVideoReadiness(of: item)
        updatePlayButton()
        let target = seconds >= duration ? max(0, duration - content.videoComposition.frameDuration.seconds) : seconds
        seek(to: target)
    }

    internal func updateContent(_ content: AudioVideoContent, at seconds: Double) {
        guard let item = player.currentItem, item.asset === content.asset else {
            setContent(content, at: seconds)
            return
        }
        item.audioMix = content.audioMix
        updateVideoComposition(content.videoComposition)
    }

    /// 暂停播放并精确定位；播放项尚未就绪时保留请求，等待就绪后执行。
    internal func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        seek(to: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000))
    }

    internal func seek(to time: CMTime) {
        guard time.isNumeric, duration.isFinite, duration > 0, player.currentItem != nil else { return }
        beginScrubbing()
        endScrubbing(at: time)
    }

    /// 更新画面渲染规则；播放已结束时定位到最后一个有效合成帧以刷新画面。
    internal func updateVideoComposition(_ videoComposition: AVVideoComposition) {
        guard let item = player.currentItem else { return }
        item.videoComposition = videoComposition
        
        let time = player.currentTime()
        guard time.isNumeric, item.duration.isNumeric, CMTimeCompare(time, item.duration) >= 0 else {
            return
        }
        let lastFrameTime = CMTimeMaximum(.zero, CMTimeSubtract(item.duration, videoComposition.frameDuration))
        seek(to: lastFrameTime.seconds)
    }

    internal func startPlaybackUpdates() {
        guard playbackDisplayLink == nil else { return }
        configureAudioSession()
        // 刷新器通过中间对象调用闭包，闭包弱引用预览视图。
        let target = PlaybackDisplayLinkTarget { [weak self] in
            guard let self else { return }
            self.updatePlaybackFrame()
        }
        let displayLink = CADisplayLink(target: target, selector: #selector(PlaybackDisplayLinkTarget.tick))
        let maximumFrameRate = Float(window?.windowScene?.screen.maximumFramesPerSecond ?? 60)
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: maximumFrameRate, preferred: maximumFrameRate)
        displayLink.add(to: .main, forMode: .common)
        playbackDisplayLink = displayLink
        // 根据当前播放状态决定是否暂停刷新器，并立即同步一次进度。
        updatePlayButton()
        notifyPlaybackTime(currentTime)
    }
    
    /// 视图离屏时才销毁刷新器；调整编辑设置只停止播放。
    internal func stopPlaybackUpdates() {
        stopPlayback()
        playbackDisplayLink?.invalidate()
        playbackDisplayLink = nil
    }
    
    internal func pausePlayback() {
        player.pause()
        updatePlayButton()
    }

    internal func stopPlayback() {
        cancelScrubbing()
        pausePlayback()
    }

    //MARK: - Public Scrub

    internal func beginScrubbing() {
        guard duration > 0 else { return }
        cancelScrubbing()
        isScrubbing = true
        player.pause()
        updatePlayButton()
    }

    internal func scrub(to seconds: Double) {
        guard isScrubbing, !isFinishingScrub, seconds.isFinite else { return }
        pendingScrubTime = seconds
        updatePlaybackDisplayLinkState()
    }

    internal func endScrubbing(at seconds: Double) {
        guard seconds.isFinite else { return }
        endScrubbing(at: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000))
    }

    private func endScrubbing(at time: CMTime) {
        guard !isFinishingScrub else { return }
        pendingScrubTime = nil
        isFinishingScrub = true
        updateProgress(at: time.seconds)
        requestSeek(to: time)
    }
    
    /// 取消当前拖动及其未完成的定位请求，清除恢复播放的意图。
    private func cancelScrubbing() {
        // 先让旧回调失效，避免取消定位触发的回调恢复旧播放状态。
        seekGeneration = UUID()
        player.currentItem?.cancelPendingSeeks()
        // 清除等待中的目标时间及本轮拖动状态。
        pendingSeekTime = nil
        pendingScrubTime = nil
        isSeekInProgress = false
        isFinishingScrub = false
        isScrubbing = false
    }

    // MARK: - Private

    private func installUI() {
        backgroundColor = AudioVideoAppearance.backgroundColor
        clipsToBounds = true
        addSubview(playerContainerView)
        addSubview(controlsView)
        controlsView.addSubview(playPauseButton)
        controlsView.addSubview(timeLabel)
        controlsView.addSubview(progressSlider)
        controlsView.addSubview(fullscreenButton)
    }

    private func makeConstraints() {
        playerContainerView.snp.remakeConstraints { make in
            make.top.leading.trailing.equalTo(safeAreaLayoutGuide)
            make.bottom.equalTo(controlsView.snp.top)
        }
        controlsView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(safeAreaLayoutGuide)
            make.height.equalTo(50)
        }
        playPauseButton.snp.makeConstraints { make in
            make.leading.equalTo(safeAreaLayoutGuide).offset(4)
            make.centerY.equalToSuperview()
            make.size.equalTo(44)
        }
        timeLabel.snp.makeConstraints { make in
            make.leading.equalTo(playPauseButton.snp.trailing).offset(4)
            make.centerY.equalToSuperview()
        }
        progressSlider.snp.makeConstraints { make in
            make.leading.equalTo(timeLabel.snp.trailing).offset(12)
            make.trailing.equalTo(fullscreenButton.snp.leading).offset(-12)
            make.centerY.equalToSuperview()
            make.height.equalTo(44)
        }
        fullscreenButton.snp.makeConstraints { make in
            make.trailing.equalTo(safeAreaLayoutGuide).inset(4)
            make.centerY.equalToSuperview()
            make.size.equalTo(44)
        }
    }
    
    private func updatePlaybackFrame() {
        // 每次回调，优先处理拖动，否则同步播放进度
        if let seconds = pendingScrubTime {
            pendingScrubTime = nil
            updateProgress(at: seconds)
            requestSeek(to: seconds)
        } else if player.timeControlStatus == .playing {
            notifyPlaybackTime(currentTime)
        }
        updatePlaybackDisplayLinkState()
    }

    private func updatePlaybackDisplayLinkState() {
        // 有播放或拖动任务时，唤醒刷新器
        playbackDisplayLink?.isPaused = player.timeControlStatus != .playing && pendingScrubTime == nil
    }

    /// 拖动、惯性滚动和最终定位期间，由用户选中的位置主导进度。
    private func notifyPlaybackTime(_ seconds: Double) {
        guard !isScrubbing else { return }
        updateProgress(at: seconds)
        delegate?.videoPreviewView(self, didUpdateTime: seconds)
    }

    private func configureAudioSession() {
        // .playback：用于以声音播放为主要用途的场景，手机处于静音模式时仍可出声。
        // 未指定 .mixWithOthers，默认不与其他 App 的音频混播，激活时可能中断其他音频。
        // .moviePlayback：声明正在播放视频，系统会针对扬声器、耳机等部分音频输出
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        // 激活音频会话，让系统按上述配置协调当前 App 与其他音频会话的使用。
        // 激活不会调用 player.play()，也不会解除 player.isMuted 设置的静音状态。
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// 观察播放项的初始状态和后续变化，同步是否已经就绪。
    private func observeVideoReadiness(of item: AVPlayerItem) {
        playerItemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player.currentItem === item else {
                    return
                }
                self.isReady = item.status == .readyToPlay
                if self.isReady {
                    self.performPendingSeek()
                }
                self.updatePlayButton()
            }
        }
    }

    private func observePlaybackState() {
        playerTimeControlStatusObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updatePlayButton()
                self.notifyPlaybackTime(self.currentTime)
            }
        }
    }

    /// 将目标时间限制在内容时长内，并提交最新的定位请求。
    private func requestSeek(to seconds: Double) {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return }
        requestSeek(to: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000))
    }

    private func requestSeek(to time: CMTime) {
        guard time.isNumeric, duration.isFinite, duration > 0 else { return }
        let itemDuration = player.currentItem?.duration ?? .invalid
        let end = itemDuration.isNumeric ? itemDuration : CMTime(seconds: duration, preferredTimescale: 1_000_000_000)
        // 保留片段边界原有的时间精度，避免舍入后落到前一个片段。
        pendingSeekTime = CMTimeMinimum(CMTimeMaximum(time, .zero), end)
        performPendingSeek()
    }

    private func performPendingSeek() {
        guard !isSeekInProgress, let time = pendingSeekTime, player.currentItem?.status == .readyToPlay else {
            return
        }
        pendingSeekTime = nil
        isSeekInProgress = true
        // 回调通过此标识确认自己仍属于当前这轮拖动。
        let generation = seekGeneration
        // 拖动中允许近似帧以降低解码成本，松手后最后一次定位使用精确时间,不允许误差
        let tolerance = isFinishingScrub ? CMTime.zero : CMTime(seconds: 0.1, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, self.seekGeneration == generation else { return }
                self.isSeekInProgress = false
                if self.pendingSeekTime != nil {
                    // 定位期间收到了新目标，接着定位到最新位置。
                    self.performPendingSeek()
                } else if self.isFinishingScrub {
                    // 最终定位已结束，恢复播放器进度同步。
                    self.isFinishingScrub = false
                    self.isScrubbing = false
                    self.notifyPlaybackTime(self.currentTime)
                    self.updatePlayButton()
                }
            }
        }
    }

    private func updatePlayButton() {
        let playing = player.timeControlStatus == .playing
        playPauseButton.setImage(UIImage(systemName: playing ? "pause.fill" : "play.fill"), for: .normal)
        updatePlaybackDisplayLinkState()
    }

    private func updateProgress(at seconds: Double) {
        let totalDuration = duration.isFinite ? max(0, duration) : 0
        let time = seconds.isFinite ? min(max(0, seconds), totalDuration) : 0
        progressSlider.value = totalDuration > 0 ? Float(time / totalDuration) : 0
        let currentText = timecode(time)
        let durationText = timecode(totalDuration)
        let text = "\(currentText)/\(durationText)"
        if timeLabel.attributedText?.string != text {
            let attributedText = NSMutableAttributedString(string: currentText, attributes: [.foregroundColor: AudioVideoAppearance.textColor])
            attributedText.append(NSAttributedString(string: "/\(durationText)", attributes: [.foregroundColor: UIColor(white: 0.4, alpha: 1)]))
            timeLabel.attributedText = attributedText
        }
    }

    /// 向下取整到完整秒，并格式化为“分钟:秒”；分钟数可以超过 59。
    private func timecode(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - Action

    @objc
    private func canvasPinchAction(_ gesture: UIPinchGestureRecognizer) {
        guard isReady else { return }
        switch gesture.state {
        case .began:
            pausePlayback()
        case .changed, .ended:
            let factor = gesture.scale
            gesture.scale = 1
            guard factor.isFinite, factor > 0 else { return }
            delegate?.videoPreviewView(self, didScaleBy: factor)
        default:
            break
        }
    }

    @objc
    private func canvasPanAction(_ gesture: UIPanGestureRecognizer) {
        guard isReady else { return }
        switch gesture.state {
        case .began:
            pausePlayback()
            gesture.setTranslation(.zero, in: playerContainerView)
        case .changed, .ended:
            let translation = gesture.translation(in: playerContainerView)
            gesture.setTranslation(.zero, in: playerContainerView)
            // videoRect 排除了等比适配留下的留白，只按实际显示的画布计算位移。
            let videoRect = playerContainerView.playerLayer.videoRect
            guard videoRect.width.isFinite, videoRect.height.isFinite, videoRect.width > 0, videoRect.height > 0,
                  translation.x.isFinite, translation.y.isFinite else {
                return
            }
            let offset = CGPoint(x: translation.x / videoRect.width, y: translation.y / videoRect.height)
            delegate?.videoPreviewView(self, didMoveBy: offset)
        default:
            break
        }
    }

    @objc
    private func progressSliderDidBeginScrubbing() {
        beginScrubbing()
    }

    @objc
    private func progressSliderValueChanged(_ sender: PlaybackProgressSlider) {
        let seconds = Double(sender.value) * duration
        scrub(to: seconds)
        delegate?.videoPreviewView(self, didUpdateTime: seconds)
    }

    @objc
    private func progressSliderDidEndScrubbing(_ sender: PlaybackProgressSlider) {
        let seconds = Double(sender.value) * duration
        endScrubbing(at: seconds)
        delegate?.videoPreviewView(self, didUpdateTime: seconds)
    }

    @objc
    private func playPauseButtonAction() {
        guard let currentItem = player.currentItem else { return }
        if player.timeControlStatus == .playing {
            player.pause()
            updatePlayButton()
        } else {
            let currentTime = player.currentTime()
            let duration = currentItem.duration
            let isAtEnd: Bool
            if(duration.isNumeric) {
                let tolerance = CMTime(seconds: 0.05, preferredTimescale: duration.timescale)
                isAtEnd = CMTimeCompare(CMTimeAdd(currentTime, tolerance), duration) >= 0
            } else {
                isAtEnd = false
            }
            if(isAtEnd) {
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                    Task { @MainActor [weak self] in
                        guard finished, let self, self.player.currentItem === currentItem else { return }
                        self.player.play()
                        self.updatePlayButton()
                    }
                }
            } else {
                player.play()
                self.updatePlayButton()
            }
        }
    }

    @objc
    private func fullscreenButtonAction() {
        isFullscreen.toggle()
        fullscreenButton.setImage(UIImage(systemName: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"), for: .normal)
        updatePlayButton()
        delegate?.videoPreviewView(self, didChangeFullscreen: isFullscreen)
    }
}
