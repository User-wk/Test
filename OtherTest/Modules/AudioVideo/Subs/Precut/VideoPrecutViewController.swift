//
//  VideoPrecutViewController.swift
//  Modules
//
//  Created by wk on 2026/12/7.
//

import SnapKit
import UIKit

final class VideoPrecutViewController: SubContainerViewController {

    private enum Tool: CaseIterable {
        case volume
        case speed

        var title: String {
            switch self {
            case .volume: return "Volume"
            case .speed: return "Speed"
            }
        }

        var image: UIImage? {
            switch self {
            case .volume: return UIImage(named: "icon_video_clip_volume")
            case .speed: return UIImage(named: "icon_video_clip_speed")
            }
        }
    }

    private var selectedTool: Tool?

    private var settings: AudioVideoEditingSettings
    private let initialSettings: AudioVideoEditingSettings
    private var submenuSettings: AudioVideoEditingSettings?

    private lazy var mutedVolumeImage = UIImage(systemName: "speaker.slash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular))

    private lazy var volumeImage = UIImage(systemName: "speaker.wave.1", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular))

    private lazy var contentView = UIView()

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

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Precut"
        label.textColor = AudioVideoAppearance.textColor
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    private lazy var confirmButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(named: "icon_confirm"), for: .normal)
        button.tintColor = AudioVideoAppearance.textColor
        button.addTarget(self, action: #selector(confirmButtonAction), for: .touchUpInside)
        return button
    }()

    private let sliderPanelHeight: CGFloat = 72

    private let toolListVerticalInset: CGFloat = 8

    private lazy var collectionView: UICollectionView = {
        let layout = MiddleLeftAlignFlowLayout()
        layout.itemSize = AudioVideoAppearance.collectionCellSize
        layout.minimumLineSpacing = AudioVideoAppearance.collectionCellMinimumLineSpacing
        layout.sectionInset = AudioVideoAppearance.collectionViewSectionCommonInset
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.dataSource = self
        view.delegate = self
        view.showsHorizontalScrollIndicator = false
        view.alwaysBounceHorizontal = true
        view.register(AudioVideoItemCell.self, forCellWithReuseIdentifier: AudioVideoItemCell.reuseIdentifier)
        return view
    }()

    private lazy var sliderPanel: UIView = {
        let view = UIView()
        view.isHidden = true
        return view
    }()

    private lazy var slider: VideoSlider = {
        let slider = VideoSlider()
        slider.addTarget(self, action: #selector(sliderTouchDownAction), for: .touchDown)
        slider.addTarget(self, action: #selector(sliderValueChangedAction(_:)), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderTouchUpAction(_:)), for: [.touchUpInside, .touchUpOutside])
        slider.minimumValueImageAction = { [weak self] in
            self?.sliderMinimumImageAction()
        }
        return slider
    }()

    // MARK: - Life Cycle

    required init(settings: AudioVideoEditingSettings) {
        initialSettings = settings
        self.settings = settings
        super.init(settings: settings)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    override func updateSelection(settings: AudioVideoEditingSettings) {
        self.settings = settings
        guard isViewLoaded, let selectedTool else { return }
        switch selectedTool {
        case .volume:
            slider.value = settings.volume
        case .speed:
            slider.value = settings.speedSliderValue
        }
        updateSliderMinimumImage()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let layout = collectionView.collectionViewLayout as! UICollectionViewFlowLayout
        let verticalInset = max(toolListVerticalInset, (collectionView.bounds.height - layout.itemSize.height) / 2)
        var insets = layout.sectionInset
        insets.top = verticalInset
        insets.bottom = verticalInset
        if layout.sectionInset != insets {
            layout.sectionInset = insets
            layout.invalidateLayout()
        }
    }

    // MARK: - Private

    private func installUI() {
        view.addSubview(contentView)
        view.addSubview(bottomBar)
        
        contentView.addSubview(sliderPanel)
        contentView.addSubview(collectionView)
        
        bottomBar.addSubview(cancelButton)
        bottomBar.addSubview(confirmButton)
        bottomBar.addSubview(titleLabel)
        sliderPanel.addSubview(slider)
    }

    private func makeConstraints() {
        contentView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalTo(bottomBar.snp.top)
        }
        bottomBar.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(40)
        }
        cancelButton.snp.makeConstraints { make in
            make.top.leading.bottom.equalToSuperview()
            make.width.equalTo(76)
        }
        confirmButton.snp.makeConstraints { make in
            make.top.trailing.bottom.equalToSuperview()
            make.width.equalTo(76)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalTo(cancelButton.snp.trailing)
            make.trailing.equalTo(confirmButton.snp.leading)
        }
        sliderPanel.snp.makeConstraints { make in
            make.centerY.equalTo(collectionView)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(sliderPanelHeight)
        }
        slider.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.height.equalToSuperview()
            make.leading.greaterThanOrEqualTo(96)
            make.trailing.lessThanOrEqualTo(-96)
            make.width.equalTo(AudioVideoAppearance.sliderMaxWidth).priority(.high)
        }
        collectionView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(self.bottomBar.snp.top).offset(-10)
            make.height.equalTo(70)
        }
    }

    private func select(_ tool: Tool) {
        guard selectedTool == nil else { return }
        submenuSettings = settings
        titleLabel.text = tool.title
        selectedTool = tool
        switch tool {
        case .volume:
            slider.isMinimumValueImageInteractive = true
            slider.valueFormat = .percentage
            slider.minimumValue = 0
            slider.maximumValue = 1
            slider.value = settings.volume
        case .speed:
            slider.isMinimumValueImageInteractive = false
            slider.valueFormat = .number
            slider.minimumValue = AudioVideoEditingSettings.speedSliderRange.lowerBound
            slider.maximumValue = AudioVideoEditingSettings.speedSliderRange.upperBound
            slider.value = settings.speedSliderValue
        }
        updateSliderMinimumImage()
        collectionView.isHidden = true
        sliderPanel.isHidden = false
        delegate?.menuNeedUpdateContentHeight(self)
    }

    private func preview(_ settings: AudioVideoEditingSettings) {
        var settings = settings
        settings.selectedVideoTrackID = self.settings.selectedVideoTrackID
        self.settings = settings
        delegate?.subContainerViewController(self, didSetting: settings)
    }

    private func updateSliderMinimumImage() {
        guard let selectedTool else { return }
        let image: UIImage?
        switch selectedTool {
        case .volume:
            image = slider.value <= slider.minimumValue ? mutedVolumeImage : volumeImage
        case .speed:
            image = UIImage(named: "icon_video_clip_speed")
        }
        if slider.minimumValueImage != image {
            slider.minimumValueImage = image
        }
    }

    private func finishEditing(isConfirmed: Bool) {
        if let submenuSettings {
            if !isConfirmed {
                preview(submenuSettings)
            }
            self.submenuSettings = nil
            titleLabel.text = "Precut"
            selectedTool = nil
            sliderPanel.isHidden = true
            collectionView.isHidden = false
            for indexPath in collectionView.indexPathsForSelectedItems ?? [] {
                collectionView.deselectItem(at: indexPath, animated: false)
            }
            delegate?.menuNeedUpdateContentHeight(self)
            return
        }
        if !isConfirmed {
            preview(initialSettings)
        }
        delegate?.subContainerViewController(self, didFinishWith: settings, isConfirmed: isConfirmed)
    }

    // MARK: - Action



    private func sliderMinimumImageAction() {
        guard selectedTool == .volume else { return }
        var settings = self.settings
        settings.toggleMute()
        slider.value = settings.volume
        updateSliderMinimumImage()
        preview(settings)
    }

    @objc
    private func cancelButtonAction() {
        finishEditing(isConfirmed: false)
    }

    @objc
    private func confirmButtonAction() {
        finishEditing(isConfirmed: true)
    }
    
    @objc
    private func sliderTouchDownAction() {
        delegate?.subContainerViewControllerDidBeginAdjusting(self)
    }

    @objc
    private func sliderValueChangedAction(_ sender: VideoSlider) {
        guard let selectedTool else { return }
        var settings = self.settings
        switch selectedTool {
        case .volume:
            settings.updateVolume(sender.value)
        case .speed:
            settings.speedSliderValue = sender.value
        }
        self.settings = settings
        updateSliderMinimumImage()
        if selectedTool == .volume {
            preview(settings)
        }
    }
    
    @objc
    private func sliderTouchUpAction(_ sender: VideoSlider) {
        guard selectedTool == .speed else { return }
        settings.speedSliderValue = sender.value
        preview(settings)
    }
}

// MARK: - UICollectionViewDataSource
extension VideoPrecutViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        Tool.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AudioVideoItemCell.reuseIdentifier, for: indexPath) as! AudioVideoItemCell
        let tool = Tool.allCases[indexPath.item]
        cell.configure(title: tool.title, image: tool.image)
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        select(Tool.allCases[indexPath.item])
    }
}
