//
//  AudioVideoViewController.swift
//  OtherTest
//
//  A video preview with playback controls and an editable video strip.
//

import AVFoundation
import SnapKit
import UIKit

public final class AudioVideoViewController: UIViewController {

    private let initialClip: (asset: AVAsset, duration: Double)

    private let fullscreenOrientation: UIInterfaceOrientation

    private var navigationBackGestureStates: [(recognizer: UIGestureRecognizer, wasEnabled: Bool)] = []
    
    private var canvasUpdateTask: Task<Void, Never>?

    private let editor: AudioVideoEditor

    private var navigationBarHeight: CGFloat = 0

    private var tabContainerHeight: CGFloat {
        // 子 VC 决定内容高度，导航栏隐藏释放的空间由 TabContainer 承接
        let navigationBarSpace = tabContainerViewController.isEditingTool && !previewView.isFullscreen ? navigationBarHeight : 0
        return tabContainerViewController.contentHeight + navigationBarSpace
    }

    private let previewLayoutGuide = UILayoutGuide()
    
    private lazy var saveButton: UIBarButtonItem = {
        let button = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.down"), style: .plain, target: self, action: #selector(saveButtonAction))
        button.tintColor = AudioVideoAppearance.textColor
        return button
    }()

    private lazy var previewView: VideoPreviewView = {
        let view = VideoPreviewView()
        view.delegate = self
        return view
    }()

    private lazy var timelineStripView: TimelineStripView = {
        let view = TimelineStripView()
        view.delegate = self
        return view
    }()

    private lazy var tabContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = AudioVideoAppearance.backgroundColor
        return view
    }()

    private lazy var tabContainerViewController: TabContainerViewController = {
        let controller = TabContainerViewController(editor: editor)
        controller.delegate = self
        return controller
    }()

    private let saveProgressView = CircularProgressView()

    // MARK: - Life Cycle

    internal init(editor: AudioVideoEditor, asset: AVAsset, duration: Double) {
        self.editor = editor
        initialClip = (asset, duration)
        // 初始画布采用首段素材校正拍摄方向后的尺寸，后续追加素材不改变全屏方向。
        let initialSize = editor.content?.videoComposition.renderSize ?? .zero
        fullscreenOrientation = initialSize.width > initialSize.height ? .landscapeRight : .portrait
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    public override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        previewView.isFullscreen && fullscreenOrientation.isLandscape ? .landscape : .portrait
    }

    public override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        previewView.isFullscreen ? fullscreenOrientation : .portrait
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        editor.delegate = self
        if let content = editor.content {
            audioVideoEditor(editor, didAppend: initialClip.asset, duration: initialClip.duration, content: content)
        }
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateNavigationBar(animated: false)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        disableNavigationBackGestures()
        previewView.startPlaybackUpdates()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        for state in navigationBackGestureStates {
            state.recognizer.isEnabled = state.wasEnabled
        }
        navigationBackGestureStates.removeAll()
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        previewView.stopPlaybackUpdates()
    }

    // MARK: - Private
    
    // 左滑退出不可用
    private func disableNavigationBackGestures() {
        if navigationBackGestureStates.isEmpty {
            let recognizers = [navigationController?.interactivePopGestureRecognizer, navigationController?.interactiveContentPopGestureRecognizer].compactMap { $0 }
            navigationBackGestureStates = recognizers.map { (recognizer: $0, wasEnabled: $0.isEnabled) }
        }
        navigationBackGestureStates.forEach { $0.recognizer.isEnabled = false }
    }

    private func installUI() {
        title = "AudioVideo"
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = AudioVideoAppearance.backgroundColor
        view.tintColor = AudioVideoAppearance.tintColor
        navigationController?.navigationBar.titleTextAttributes = [.foregroundColor: AudioVideoAppearance.textColor]
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = saveButton
        view.addLayoutGuide(previewLayoutGuide)
        
        view.addSubview(previewView)
        view.addSubview(timelineStripView)
        view.addSubview(tabContainerView)
        view.addSubview(saveProgressView)
        tabContainerView.addSubview(tabContainerViewController.view)
        updateEditingState()
    }

    private func makeConstraints() {
        saveProgressView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        // 普通预览区从安全区顶部开始，使用时间轴和 TabContainer 上方的剩余空间。
        previewLayoutGuide.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
        }
        updatePreviewConstraints()
        
        timelineStripView.snp.makeConstraints { make in
            make.top.equalTo(previewLayoutGuide.snp.bottom)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(78)
        }
        
        // TabContainer 位于安全区底部，包含子 VC 的内容高度和导航栏隐藏释放的空间。
        tabContainerView.snp.makeConstraints { make in
            make.top.equalTo(timelineStripView.snp.bottom)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(tabContainerHeight)
        }
        
        tabContainerViewController.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func updatePreviewConstraints() {
        previewView.snp.remakeConstraints { make in
            if previewView.isFullscreen {
                // 全屏只改变预览视图，时间轴和 TabContainer 的约束保持不变。
                make.edges.equalToSuperview()
            } else {
                make.edges.equalTo(previewLayoutGuide)
            }
        }
    }

    private func updatePreviewOrientation() {
        setNeedsUpdateOfSupportedInterfaceOrientations()
        navigationController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        let orientations: UIInterfaceOrientationMask = preferredInterfaceOrientationForPresentation.isLandscape ? .landscapeRight : .portrait
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
    }

    private func updateTabContainerHeight(animated: Bool = false) {
        tabContainerView.snp.updateConstraints { make in
            make.height.equalTo(tabContainerHeight)
        }
        if animated {
            UIView.animate(withDuration: 0.25) {
                self.view.layoutIfNeeded()
            }
        } else {
            view.layoutIfNeeded()
        }
    }

    private func updateNavigationBar(animated: Bool) {
        if let navigationController, !navigationController.isNavigationBarHidden {
            navigationBarHeight = navigationController.navigationBar.bounds.height
        }
        let isNavigationBarHidden = previewView.isFullscreen || tabContainerViewController.isEditingTool
        if navigationController?.isNavigationBarHidden != isNavigationBarHidden {
            navigationController?.setNavigationBarHidden(isNavigationBarHidden, animated: animated)
        }
    }

    private func updateTimelineControls() {
        timelineStripView.updateControls(isAddEnabled: editor.progress == nil)
    }

    private func updateSelectedVideoClip(at seconds: Double) {
        guard editor.selectVideoClip(atTime: seconds) else { return }
        timelineStripView.selectVideoClip(at: editor.selectedVideoClipIndex)
        tabContainerViewController.updateClipSelection()
    }

    private func updateEditingState() {
        let isIdle = editor.progress == nil
        updateTimelineControls()
        view.isUserInteractionEnabled = isIdle
        if let progress = editor.progress {
            saveProgressView.show(progress: progress)
        } else {
            saveProgressView.hide()
        }
    }

    private func presentVideoPicker() {
        guard editor.progress == nil,
              presentedViewController == nil else {
            return
        }
        let picker = AssetPickerViewController(editor: editor)
        picker.onImport = { [weak self, weak picker] editor, asset, duration, content in
            guard let self else { return }
            self.audioVideoEditor(editor, didAppend: asset, duration: duration, content: content)
            picker?.dismiss(animated: true)
        }
        picker.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelVideoPickerAction))
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    // MARK: - Action

    @objc
    private func cancelVideoPickerAction() {
        dismiss(animated: true)
    }

    @objc
    private func saveButtonAction() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.editor.saveToPhotoLibrary()
                VideoAlert.showAlert(title: "保存成功", message: "编辑后的视频已保存到相册，原视频不会被修改。")
            } catch {
                VideoAlert.showAlert(title: "保存失败", message: error.localizedDescription)
            }
        }
    }
}

// MARK: - TabContainerViewControllerDelegate
extension AudioVideoViewController: TabContainerViewControllerDelegate {
    func tabContainerViewControllerDidBeginAdjusting(_ controller: TabContainerViewController) {
        previewView.pausePlayback()
    }

    func menuNeedUpdateContentHeight(_ menu: TabContainerViewController) {
        updateTabContainerHeight(animated: true)
    }

    func tabContainerViewController(_ controller: TabContainerViewController, didSetting settings: AudioVideoEditingSettings) {
        previewView.pausePlayback()

        canvasUpdateTask?.cancel()
        canvasUpdateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let content = try await self.editor.updateVideoComposition()
                try Task.checkCancellation()
                let time = self.previewView.currentTime
                self.timelineStripView.updateClipDurations(content.clips.map(\.duration), totalDuration: content.duration)
                self.timelineStripView.updatePlaybackTime(time)
                self.previewView.updateContent(content, at: time)
                self.updateSelectedVideoClip(at: time)
                self.tabContainerViewController.updateClipSelection()
            } catch is CancellationError {
                // 新设置已到来，忽略被取消的旧任务。
            } catch {
                VideoAlert.showAlert(title: "预览更新失败", message: error.localizedDescription)
            }
        }
    }

    func tabContainerViewControllerDidChangeEditingState(_ controller: TabContainerViewController) {
        view.layoutIfNeeded()
        updateNavigationBar(animated: true)
    }
}

// MARK: - VideoPreviewViewDelegate
extension AudioVideoViewController: VideoPreviewViewDelegate {

    func videoPreviewView(_ previewView: VideoPreviewView, didScaleBy factor: CGFloat) {
        tabContainerViewController.scaleCanvasContent(by: factor)
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didMoveBy offset: CGPoint) {
        tabContainerViewController.moveCanvasContent(by: offset)
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didUpdateTime seconds: Double) {
        timelineStripView.updatePlaybackTime(seconds)
        updateSelectedVideoClip(at: seconds)
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didChangeReadiness isReady: Bool) {
        updateTimelineControls()
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didChangeFullscreen isFullscreen: Bool) {
        view.layoutIfNeeded()
        updatePreviewConstraints()
        timelineStripView.isHidden = isFullscreen
        tabContainerView.isHidden = isFullscreen
        updateTabContainerHeight(animated: true)
        updateNavigationBar(animated: true)
        updatePreviewOrientation()
    }
}

// MARK: - TimelineStripViewDelegate
extension AudioVideoViewController: TimelineStripViewDelegate {

    func timelineStripViewDidBeginScrubbing(_ stripView: TimelineStripView) {
        previewView.beginScrubbing()
    }

    func timelineStripView(_ stripView: TimelineStripView, didScrubTo seconds: Double) {
        updateSelectedVideoClip(at: seconds)
        previewView.scrub(to: seconds)
    }

    func timelineStripView(_ stripView: TimelineStripView, didEndScrubbingAt seconds: Double) {
        updateSelectedVideoClip(at: seconds)
        previewView.endScrubbing(at: seconds)
    }

    func timelineStripView(_ stripView: TimelineStripView, didSelectVideoClipAt index: Int) {
        guard let startTime = editor.selectVideoClip(at: index) else { return }
        tabContainerViewController.updateClipSelection()
        previewView.seek(to: startTime)
    }

    func timelineStripViewDidRequestAddAsset(_ stripView: TimelineStripView) {
        presentVideoPicker()
    }
}

// MARK: - AudioVideoEditorDelegate
extension AudioVideoViewController: AudioVideoEditorDelegate {

    func audioVideoEditorDidChangeState(_ editor: AudioVideoEditor) {
        updateEditingState()
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didAppend asset: AVAsset, duration: Double, content: AudioVideoContent) {
        previewView.setContent(content)
        timelineStripView.append(asset: asset, duration: duration, totalDuration: content.duration)
        timelineStripView.updateClipDurations(content.clips.map(\.duration), totalDuration: content.duration)
        tabContainerViewController.updateClipSelection()
        updateTimelineControls()
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didFailImport error: Error) {
        VideoAlert.showAlert(title: "添加失败", message: error.localizedDescription)
    }
}
