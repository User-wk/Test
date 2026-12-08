//
//  VideoPreviewView.swift
//  AudioVideo
//
//  Created by user on 2026/12/03.

import AVFoundation
import SnapKit
import UIKit

private final class PlaybackSurfaceView: UIView {

    internal var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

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
}

final class VideoPreviewView: UIView {

    internal weak var delegate: VideoPreviewViewDelegate?

    internal private(set) var isReady = false {
        didSet {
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

    /// 保存周期时间观察者的标识，销毁时用它移除观察。
    private var timeObserver: Any?

    /// 持有当前播放项的状态观察；置空时解除旧播放项的观察。
    private var playerItemStatusObservation: NSKeyValueObservation?

    /// 按屏幕刷新节奏同步播放进度，可根据播放状态暂停回调。
    private var playbackDisplayLink: CADisplayLink?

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
    
    private lazy var player: AVPlayer = {
        let player = AVPlayer()
        player.actionAtItemEnd = .pause
        return player
    }()

    private lazy var playerContainerView: PlaybackSurfaceView = {
        let playerContainerView = PlaybackSurfaceView()
        playerContainerView.backgroundColor = UIColor.gray
        playerContainerView.playerLayer.player = player
        playerContainerView.playerLayer.videoGravity = .resizeAspect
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
        button.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 21, weight: .regular), forImageIn: .normal)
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
        
        // 每隔约 0.1 秒接收播放时间回调，在主队列同步进度和代理状态。
        // 使用弱引用，避免播放器持有的回调反过来持有预览视图。
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] _ in
            guard let self else { return }
            // 读取当前时间，避免最终定位后收到已排队回调携带的旧时间。
            self.notifyPlaybackTime(self.currentTime)
        }
        
        updatePlayButton()
        updateProgress(at: 0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // 停止屏幕刷新回调，并移除注册到播放器上的周期时间观察者。
        playbackDisplayLink?.invalidate()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }

    // MARK: - Play

    /// 替换预览内容，并尝试保留替换前的播放位置。
    internal func setContent(_ content: AudioVideoContent) {
        // 在替换播放项之前记录时间，供新播放项恢复位置使用。
        let previousTime = player.currentTime()
        
        // 结束旧内容的拖动、暂停播放，并解除旧播放项的状态观察。
        cancelScrubbing()
        player.pause()
        playerItemStatusObservation = nil

        duration = content.duration
        isReady = false
        let item = AVPlayerItem(asset: content.asset)
        item.videoComposition = content.videoComposition
        // 安装新播放项，并开始观察它是否已准备好播放
        player.replaceCurrentItem(with: item)
        observeVideoReadiness(of: item)
        // 只有数值型时间才能用于定位；两侧容差为零，要求定位到指定时间。
        if previousTime.isNumeric {
            player.seek(to: previousTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    self.notifyPlaybackTime(self.currentTime)
                }
            }
        }
        updatePlayButton()
        notifyPlaybackTime(currentTime)
    }

    /// 启用播放进度刷新；此方法本身不调用 play() 开始播放。
    internal func startPlaybackUpdates() {
        configureAudioSession()
        guard playbackDisplayLink == nil else { return }
        // 刷新器通过中间对象调用闭包，闭包弱引用预览视图。
        let target = PlaybackDisplayLinkTarget { [weak self] in
            guard let self else { return }
            self.notifyPlaybackTime(self.currentTime)
        }
        let displayLink = CADisplayLink(target: target, selector: #selector(PlaybackDisplayLinkTarget.tick))
        displayLink.add(to: .main, forMode: .common)
        playbackDisplayLink = displayLink
        // 根据当前播放状态决定是否暂停刷新器，并立即同步一次进度。
        updatePlayButton()
        notifyPlaybackTime(currentTime)
    }
    
    internal func pausePlayback() {
        player.pause()
        updatePlayButton()
    }

    internal func stopPlayback() {
        // invalidate 后不能再次启用这个刷新器，置空以便下次重新创建
        playbackDisplayLink?.invalidate()
        playbackDisplayLink = nil
        cancelScrubbing()
        player.pause()
        updatePlayButton()
    }
    
    //MARK: - Scrub

    internal func beginScrubbing() {
        guard duration > 0 else { return }
        cancelScrubbing()
        isScrubbing = true
        player.pause()
        updatePlayButton()
    }

    internal func scrub(to seconds: Double) {
        guard !isFinishingScrub else { return }
        updateProgress(at: seconds)
        requestSeek(to: seconds)
    }

    internal func endScrubbing(at seconds: Double) {
        guard !isFinishingScrub else { return }
        isFinishingScrub = true
        updateProgress(at: seconds)
        requestSeek(to: seconds)
    }
    
    /// 取消当前拖动及其未完成的定位请求，清除恢复播放的意图。
    private func cancelScrubbing() {
        // 先让旧回调失效，避免取消定位触发的回调恢复旧播放状态。
        seekGeneration = UUID()
        player.currentItem?.cancelPendingSeeks()
        // 清除等待中的目标时间及本轮拖动状态。
        pendingSeekTime = nil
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

    /// 拖动、惯性滚动和最终定位期间，由用户选中的位置主导进度。
    private func notifyPlaybackTime(_ seconds: Double) {
        guard !isScrubbing else { return }
        updateProgress(at: seconds)
        delegate?.videoPreviewView(self, didUpdateTime: seconds)
        updatePlayButton()
    }

    /// 配置并激活 App 共用的音频会话，声明当前按视频播放场景使用音频。
    /// 音频会话决定声音的播放规则，不属于某一个 AVPlayer 或预览视图。
    /// 此方法不会开始或恢复视频播放，实际播放仍由 player.play() 控制。
    private func configureAudioSession() {
        // .playback：用于以声音播放为主要用途的场景，手机处于静音模式时仍可出声。
        // 未指定 .mixWithOthers，默认不与其他 App 的音频混播，激活时可能中断其他音频。
        // .moviePlayback：声明正在播放视频，系统会针对扬声器、耳机等部分音频输出
        // 采用适合视频播放的信号处理；它需要配合 .playback 类别使用。
        // try? 表示配置失败时忽略错误，继续尝试激活会话和执行后续逻辑。
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)

        // 激活音频会话，让系统按上述配置协调当前 App 与其他音频会话的使用。
        // 激活不会调用 player.play()，也不会解除 player.isMuted 设置的静音状态。
        // 此操作可能影响其他 App 的声音，因此通常在准备实际播放时执行。
        // 激活也可能失败；这里忽略错误，不中断调用方流程，但不代表激活一定成功。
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
                self.updatePlayButton()
            }
        }
    }

    /// 将目标时间限制在内容时长内，并提交最新的定位请求。
    private func requestSeek(to seconds: Double) {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return }
        // 用 600 作为时间刻度；连续请求只保留最新目标，避免积压过时位置。
        pendingSeekTime = CMTime(seconds: min(max(0, seconds), duration), preferredTimescale: 600)
        performPendingSeek()
    }

    private func performPendingSeek() {
        guard !isSeekInProgress, let time = pendingSeekTime else { return }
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
                    guard finished, let self  else { return }
                    self.player.play()
                    self.updatePlayButton()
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
