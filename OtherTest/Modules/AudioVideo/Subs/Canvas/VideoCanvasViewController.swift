//
//  VideoCanvasViewController.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import SnapKit
import UIKit

final class VideoCanvasViewController: SubContainerViewController {

    private enum BackgroundTab: Int {
        case image
        case gradient
    }

    private var selectedTab: BackgroundTab = .gradient

    private var settings: AudioVideoEditingSettings

    private let initialSettings: AudioVideoEditingSettings

    private var isScaleFeedbackArmed = true

    private lazy var scaleFeedbackGenerator = UISelectionFeedbackGenerator()

    private let bottomBarHeight: CGFloat = 50

    private let blurPanelHeight: CGFloat = 80
    
    private let collectionViewHeight: CGFloat = 60

    private var isBlurSliderVisible: Bool {
        guard selectedTab == .image else { return false }
        if case .videoFrame = settings.canvasBackground {
            return true
        }
        return false
    }

    private let imageSymbolNames = ["1.circle", "2.circle", "3.circle"]

    private lazy var backgroundImages: [CGImage?] = (1...3).map { index in
        UIImage(named: String(format: "thumbnail_background_%02d.jpg", index), in: .main, compatibleWith: nil)?.cgImage
    }

    private let gradients: [[UIColor]] = {
        let colorValues: [[UInt32]] = [
            [0x74a5ff, 0xceff7e], [0xff768d, 0xaefff8], [0x8274ff, 0xffef72], [0xd874ff, 0xffce72],
            [0xff74b7, 0x72ffbd], [0xff7476, 0x8dccff], [0xffae5e, 0x85fbff], [0x56d413, 0xcbacff],
            [0x226ee0, 0x75ff9e], [0xeebd89, 0xd13abd], [0x0c7bb3, 0xf2bae8], [0xc973ff, 0xaebaf8],
            [0x9fa5d5, 0xe8f5c8], [0xef33b1, 0xf6e6bc], [0xf9957f, 0xf2f5d0], [0xeae5c9, 0x6cc6cb],
            [0xead6ee, 0xa0f1ea], [0xccfbff, 0xef96c5], [0x72d0d5, 0xbcf590], [0xc47bff, 0x8df4ff],
            [0xffebee, 0xef9a9a], [0xffcdd2, 0xe57373], [0xef5350, 0xe53935], [0xf44336, 0xd32f2f],
            [0xd32f2f, 0xb71c1c], [0xfbe9e7, 0xffab91], [0xffccbc, 0xff8a65], [0xff7043, 0xf4511e],
            [0xff5722, 0xe64a19], [0xe64a19, 0xbf360c], [0xfff3e0, 0xffcc80], [0xffe0b2, 0xffb74d],
            [0xffa726, 0xfb8c00], [0xff9800, 0xf57c00], [0xf57c00, 0xe65100], [0xfffde7, 0xfff59d],
            [0xfff9c4, 0xfff176], [0xffee58, 0xfdd835], [0xffeb3b, 0xfbc02d], [0xfbc02d, 0xf9a117],
            [0xf9fbe7, 0xe6ee9c], [0xf0f4c3, 0xdce775], [0xd4e157, 0xc0ca33], [0xcddc39, 0xafb42b],
            [0xafb42b, 0x827717], [0xf1f8e9, 0xc5e1a5], [0xdcedc8, 0xaed581], [0x9ccc65, 0x7cb342],
            [0x8bc34a, 0x689f38], [0x689f38, 0x33691e], [0xe8f5e9, 0xa5d6a7], [0xc8e6c9, 0x81c784],
            [0x66bb6a, 0x43a047], [0x43af50, 0x388e3c], [0x388e3c, 0x1b5e20], [0xe0f7fa, 0x80deea],
            [0xb2ebf2, 0x4dd0e1], [0x26c6da, 0x00acc1], [0x00bcd4, 0x0097a7], [0x0097a7, 0x006064],
            [0xe1f5fe, 0x81d4fa], [0xb3e5fc, 0x47c3f7], [0x29b6f6, 0x039be5], [0x03a9f4, 0x0288d1],
            [0x0288d1, 0x01579b], [0xe8f5e9, 0x90caf9], [0xbbdefb, 0x64b5f6], [0x42a5f4, 0x1e88e5],
            [0x2196f3, 0x1976d2], [0x1976d2, 0x0d47a1], [0xe8eaf6, 0x9fa8da], [0xc5cae9, 0x7986cb],
            [0x5c6bc0, 0x3949ab], [0x3f51b5, 0x303f9f], [0x303f9f, 0x1a237e], [0xede7f6, 0xb39ddb],
            [0xd1c4e9, 0x9575cd], [0x7e57c2, 0x5e35b1], [0x673ab7, 0x512da8], [0x512da8, 0x311b92],
            [0xfce4ec, 0xf48fb1], [0xf8bbd0, 0xf06292], [0xec407a, 0xd81b60], [0xe91e63, 0xc2185b],
            [0xc2185b, 0x880e4f], [0xfafafa, 0xeeeeee], [0xf5f5f5, 0xe0e0e0], [0xbdbdbd, 0x757575],
            [0x9e9e9e, 0x616161], [0x616161, 0x212121]
        ]
        return colorValues.map { values in
            values.map { value in
                UIColor(red: CGFloat((value >> 16) & 0xff) / 255, green: CGFloat((value >> 8) & 0xff) / 255, blue: CGFloat(value & 0xff) / 255, alpha: 1)
            }
        }
    }()

    private lazy var contentView = UIView()

    private lazy var blurPanel: UIView = {
        let view = UIView()
        view.isHidden = true
        return view
    }()

    private lazy var blurSlider: VideoSlider = {
        let slider = VideoSlider()
        slider.minimumValue = AudioVideoEditingSettings.canvasBackgroundBlurRange.lowerBound
        slider.maximumValue = AudioVideoEditingSettings.canvasBackgroundBlurRange.upperBound
        slider.valueFormat = .percentage
        slider.addTarget(self, action: #selector(blurSliderTouchDownAction), for: .touchDown)
        slider.addTarget(self, action: #selector(blurSliderValueChangedAction(_:)), for: .valueChanged)
        return slider
    }()

    private lazy var bottomBar: UIView = {
        let view = UIView()
        return view
    }()

    private lazy var cancelButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(named: "icon_cancel"), for: .normal)
        button.tintColor = AudioVideoAppearance.textColor
        button.addTarget(self, action: #selector(cancelButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var nameView: TabMenuNameView = {
        let view = TabMenuNameView()
        view.names = ["Image", "Gradient"]
        view.selectedIndex = selectedTab.rawValue
        view.delegate = self
        return view
    }()

    private lazy var imageCollectionView: UICollectionView = {
        let layout = MiddleLeftAlignFlowLayout()
        layout.itemSize = CGSize(width: AudioVideoAppearance.collectionCellSize.width, height: 60)
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.isHidden = true
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(AudioVideoItemCell.self, forCellWithReuseIdentifier: AudioVideoItemCell.reuseIdentifier)
        return collectionView
    }()

    private lazy var confirmButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(named: "icon_confirm"), for: .normal)
        button.tintColor = AudioVideoAppearance.textColor
        button.addTarget(self, action: #selector(confirmButtonAction), for: .touchUpInside)
        return button
    }()

    private lazy var gradientsCollectionView: UICollectionView = {
        let layout = MiddleLeftAlignFlowLayout()
        layout.itemSize = CGSize(width: 30, height: 30)
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(VideoGradientCollectionViewCell.self, forCellWithReuseIdentifier: VideoGradientCollectionViewCell.reuseIdentifier)
        return collectionView
    }()

    // MARK: - Life Cycle

    required init(settings: AudioVideoEditingSettings) {
        self.settings = settings
        initialSettings = settings
        switch settings.canvasBackground {
        case .image, .videoFrame:
            selectedTab = .image
        case .none, .solid, .gradient:
            selectedTab = .gradient
        }
        super.init(settings: settings)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    override var contentHeight: CGFloat {
        isBlurSliderVisible ? bottomBarHeight + blurPanelHeight + collectionViewHeight : super.contentHeight
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        updateContent()
    }

    // MARK: - Public

    override func updateSelection(settings: AudioVideoEditingSettings) {
        if self.settings.selectedVideoTrackID != settings.selectedVideoTrackID {
            isScaleFeedbackArmed = true // 切换片段时重置为 true，是为了让新片段拥有独立的反馈机会
        }
        self.settings = settings
    }

    internal func scaleContent(by factor: CGFloat) {
        guard factor.isFinite, factor > 0 else { return }
        let range = AudioVideoEditingSettings.canvasContentScaleRange
        let previousScale = settings.canvasContentScale
        let scale = min(max(previousScale * factor, range.lowerBound), range.upperBound)
        guard scale != previousScale else { return }
        updateScaleFeedback(from: previousScale, to: scale)
        settings.canvasContentScale = scale
        delegate?.subContainerViewController(self, didSetting: settings)
    }

    internal func moveContent(by offset: CGPoint) {
        guard offset.x.isFinite, offset.y.isFinite else { return }
        let position = CGPoint(x: settings.canvasContentOffset.x + offset.x, y: settings.canvasContentOffset.y + offset.y)
        guard position.x.isFinite, position.y.isFinite, position != settings.canvasContentOffset else { return }
        settings.canvasContentOffset = position
        delegate?.subContainerViewController(self, didSetting: settings)
    }

    // MARK: - Private

    private func updateScaleFeedback(from previousScale: CGFloat, to scale: CGFloat) {
        // 离开 1 倍附近后才允许再次触发，避免手指轻微抖动造成连续震动。
        if abs(previousScale - 1) > 0.03 {
            isScaleFeedbackArmed = true
        }
        // 捏合采样可能直接跨过 1，不能只判断浮点数是否恰好等于 1。
        let crossedOriginalScale = (previousScale < 1 && scale >= 1) || (previousScale > 1 && scale <= 1)
        if isScaleFeedbackArmed, crossedOriginalScale {
            scaleFeedbackGenerator.selectionChanged()
            isScaleFeedbackArmed = false
        } else if isScaleFeedbackArmed, abs(scale - 1) < 0.05 {
            scaleFeedbackGenerator.prepare()
        }
    }

    private func installUI() {
        view.addSubview(contentView)
        view.addSubview(bottomBar)
        [cancelButton, nameView, confirmButton].forEach(bottomBar.addSubview)
        contentView.addSubview(gradientsCollectionView)
        contentView.addSubview(imageCollectionView)
        contentView.addSubview(blurPanel)
        blurPanel.addSubview(blurSlider)
    }

    private func makeConstraints() {
        contentView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalTo(bottomBar.snp.top)
        }
        blurPanel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(self.imageCollectionView.snp.top)
            make.height.equalTo(blurPanelHeight)
        }
        blurSlider.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualTo(66)
            make.trailing.lessThanOrEqualTo(-66)
            make.width.equalTo(AudioVideoAppearance.sliderMaxWidth).priority(.high)
            make.height.equalTo(60)
        }
        gradientsCollectionView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().offset(-10)
            make.height.equalTo(collectionViewHeight)
        }
        imageCollectionView.snp.makeConstraints { make in
            make.edges.equalTo(gradientsCollectionView)
        }
        
        bottomBar.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(bottomBarHeight)
        }
        cancelButton.snp.makeConstraints { make in
            make.top.leading.bottom.equalToSuperview()
            make.width.equalTo(76)
        }
        confirmButton.snp.makeConstraints { make in
            make.top.trailing.bottom.equalToSuperview()
            make.width.equalTo(76)
        }
        nameView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalTo(cancelButton.snp.trailing)
            make.trailing.equalTo(confirmButton.snp.leading)
        }

    }

    private func updateContent() {
        imageCollectionView.isHidden = selectedTab != .image
        gradientsCollectionView.isHidden = selectedTab != .gradient
        blurPanel.isHidden = !isBlurSliderVisible
        blurSlider.value = settings.canvasBackgroundBlur
        for collectionView in [gradientsCollectionView, imageCollectionView] {
            for indexPath in collectionView.indexPathsForSelectedItems ?? [] {
                collectionView.deselectItem(at: indexPath, animated: false)
            }
        }
        if case let .gradient(top, bottom) = settings.canvasBackground,
           let index = gradients.firstIndex(where: { $0.first?.cgColor == top && $0.last?.cgColor == bottom }) {
            gradientsCollectionView.selectItem(at: IndexPath(item: index + 1, section: 0), animated: false, scrollPosition: [])
        }
        if case let .image(image) = settings.canvasBackground,
           let index = backgroundImages.firstIndex(where: { $0 === image }) {
            imageCollectionView.selectItem(at: IndexPath(item: index + 2, section: 0), animated: false, scrollPosition: [])
        }
        if case .videoFrame = settings.canvasBackground {
            imageCollectionView.selectItem(at: IndexPath(item: 1, section: 0), animated: false, scrollPosition: [])
        }
        if case .none = settings.canvasBackground {
            for collectionView in [gradientsCollectionView, imageCollectionView] {
                collectionView.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: [])
            }
        }
    }

    // MARK: - Action

    @objc
    private func blurSliderTouchDownAction() {
        delegate?.subContainerViewControllerDidBeginAdjusting(self)
    }

    @objc
    private func blurSliderValueChangedAction(_ sender: VideoSlider) {
        guard isBlurSliderVisible else { return }
        settings.canvasBackgroundBlur = sender.value
        delegate?.subContainerViewController(self, didSetting: settings)
    }

    @objc
    private func cancelButtonAction() {
        delegate?.subContainerViewController(self, didSetting: initialSettings)
        delegate?.subContainerViewController(self, didFinishWith: initialSettings, isConfirmed: false)
    }

    @objc
    private func confirmButtonAction() {
        delegate?.subContainerViewController(self, didFinishWith: settings, isConfirmed: true)
    }

}

// MARK: - TabMenuNameViewDelegate

extension VideoCanvasViewController: TabMenuNameViewDelegate {

    func nameView(_ nameView: TabMenuNameView, didSelectAt index: Int, animated: Bool) {
        guard let tab = BackgroundTab(rawValue: index) else { return }
        let previousHeight = contentHeight
        selectedTab = tab
        updateContent()
        if contentHeight != previousHeight {
            delegate?.menuNeedUpdateContentHeight(self)
        }
    }
}

// MARK: - UICollectionViewDataSource,UICollectionViewDelegate
extension VideoCanvasViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        collectionView === imageCollectionView ? backgroundImages.count + 2 : gradients.count + 1
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if collectionView === imageCollectionView {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AudioVideoItemCell.reuseIdentifier, for: indexPath) as! AudioVideoItemCell
            if indexPath.item == 0 {
                cell.configure(title: "Empty", image: UIImage(named: "icon_empty")?.withRenderingMode(.alwaysTemplate))
            } else if indexPath.item == 1 {
                cell.configure(title: "Video", image: UIImage(systemName: "video"))
            } else {
                cell.configure(title: String(indexPath.item - 1), image: UIImage(systemName: imageSymbolNames[indexPath.item - 2]))
            }
            return cell
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: VideoGradientCollectionViewCell.reuseIdentifier, for: indexPath) as! VideoGradientCollectionViewCell
        cell.configure(colors: indexPath.item == 0 ? [] : gradients[indexPath.item - 1])
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let previousHeight = contentHeight
        let previousBackground = settings.canvasBackground
        if indexPath.item == 0 {
            settings.canvasBackground = .none
        } else if collectionView === imageCollectionView {
            if indexPath.item == 1 {
                settings.canvasBackground = .videoFrame
            } else {
                guard let image = backgroundImages[indexPath.item - 2] else {
                    updateContent()
                    return
                }
                settings.canvasBackground = .image(image)
            }
        } else {
            let colors = gradients[indexPath.item - 1]
            settings.canvasBackground = .gradient(top: colors[0].cgColor, bottom: colors[1].cgColor)
        }
        // 从无背景切换到有背景时应用默认缩放，切换背景样式时保留当前缩放。
        if case .none = previousBackground, indexPath.item != 0, settings.canvasContentScale == 1{
            settings.canvasContentScale = AudioVideoEditingSettings.defaultCanvasBackgroundContentScale
        }
        updateContent()
        if contentHeight != previousHeight {
            delegate?.menuNeedUpdateContentHeight(self)
        }
        delegate?.subContainerViewController(self, didSetting: settings)
    }
    
}
