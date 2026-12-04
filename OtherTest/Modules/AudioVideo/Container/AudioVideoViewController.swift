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

    private var navigationBackGestureStates: [(recognizer: UIGestureRecognizer, wasEnabled: Bool)] = []

    private let editor: AudioVideoEditor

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

    private lazy var editingControlsView: UIView = {
        let view = UIView()
        view.backgroundColor = AudioVideoAppearance.backgroundColor
        return view
    }()

    private lazy var saveButton: UIBarButtonItem = {
        let button = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.down"), style: .plain, target: self, action: #selector(saveButtonAction))
        button.tintColor = AudioVideoAppearance.textColor
        return button
    }()

    private lazy var speedSlider: UISlider = {
        let slider = UISlider()
        slider.minimumValue = 1
        slider.maximumValue = 10
        slider.minimumTrackTintColor = AudioVideoAppearance.tintColor
        slider.maximumTrackTintColor = .gray
        slider.addTarget(self, action: #selector(sliderEndAction(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return slider
    }()

    private let saveProgressView = CircularProgressView()

    // MARK: - Life Cycle

    internal init(editor: AudioVideoEditor, asset: AVAsset, duration: Double) {
        self.editor = editor
        initialClip = (asset, duration)
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    public override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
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
        disableNavigationBackGestures()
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
        previewView.stopPlayback()
    }

    // MARK: - Private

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
        [previewView, timelineStripView, editingControlsView, saveProgressView].forEach(view.addSubview)
        editingControlsView.addSubview(speedSlider)
        updateEditingControls()
    }

    private func makeConstraints() {
        saveProgressView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        updatePreviewConstraints()
        timelineStripView.snp.makeConstraints { make in
            make.top.equalTo(previewView.snp.bottom)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(78)
        }
        speedSlider.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.equalTo(300).priority(.high)
            make.leading.greaterThanOrEqualToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().inset(20)
            make.height.equalTo(44)
        }
    }

    private func updatePreviewConstraints() {
        previewView.snp.remakeConstraints { make in
            if previewView.isFullscreen {
                make.edges.equalToSuperview()
            } else {
                make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            }
        }
        editingControlsView.snp.remakeConstraints { make in
            make.top.equalTo(timelineStripView.snp.bottom)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(180)
            if !previewView.isFullscreen {
                make.bottom.equalTo(view.safeAreaLayoutGuide)
            }
        }
    }

    private func updateEditingControls() {
        timelineStripView.isHidden = previewView.isFullscreen
        editingControlsView.isHidden = previewView.isFullscreen
        let isIdle = editor.progress == nil
        timelineStripView.updateControls(isReady: previewView.isReady, isAddEnabled: isIdle, isSoundEnabled: isIdle)
        saveButton.isEnabled = isIdle && editor.content != nil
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
        let speed = Double(speedSlider.value)
        let isMuted = previewView.isMuted
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.editor.saveToPhotoLibrary(speed: speed, isMuted: isMuted)
                VideoAlert.showAlert(title: "保存成功", message: "编辑后的视频已保存到相册，原视频不会被修改。")
            } catch {
                VideoAlert.showAlert(title: "保存失败", message: error.localizedDescription)
            }
        }
    }

    @objc
    private func sliderEndAction(_ sender: UISlider) {
        previewView.playbackRate = sender.value
    }
}

// MARK: - VideoPreviewViewDelegate
extension AudioVideoViewController: VideoPreviewViewDelegate {

    func videoPreviewView(_ previewView: VideoPreviewView, didUpdateTime seconds: Double) {
        timelineStripView.updatePlaybackTime(seconds)
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didChangeReadiness isReady: Bool) {
        updateEditingControls()
    }

    func videoPreviewView(_ previewView: VideoPreviewView, didChangeFullscreen isFullscreen: Bool) {
        navigationController?.setNavigationBarHidden(isFullscreen, animated: true)
        updatePreviewConstraints()
        updateEditingControls()
        UIView.animate(withDuration: 0.25) {
            self.view.layoutIfNeeded()
        }
    }
}

// MARK: - TimelineStripViewDelegate
extension AudioVideoViewController: TimelineStripViewDelegate {

    func timelineStripViewDidBeginScrubbing(_ stripView: TimelineStripView) {
        previewView.beginScrubbing()
    }

    func timelineStripView(_ stripView: TimelineStripView, didScrubTo seconds: Double) {
        previewView.scrub(to: seconds)
    }

    func timelineStripView(_ stripView: TimelineStripView, didEndScrubbingAt seconds: Double) {
        previewView.endScrubbing(at: seconds)
    }

    func timelineStripViewDidRequestAddAsset(_ stripView: TimelineStripView) {
        presentVideoPicker()
    }

    func timelineStripViewDidRequestToggleSound(_ stripView: TimelineStripView) {
        previewView.isMuted.toggle()
        stripView.isMuted = previewView.isMuted
    }
}

// MARK: - AudioVideoEditorDelegate
extension AudioVideoViewController: AudioVideoEditorDelegate {

    func audioVideoEditorDidChangeState(_ editor: AudioVideoEditor) {
        updateEditingControls()
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didAppend asset: AVAsset, duration: Double, content: AudioVideoContent) {
        previewView.setContent(content)
        timelineStripView.append(asset: asset, duration: duration, totalDuration: content.duration)
        timelineStripView.updatePlaybackTime(previewView.currentTime)
        updateEditingControls()
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didFailImport error: Error) {
        VideoAlert.showAlert(title: "添加失败", message: error.localizedDescription)
    }
}
