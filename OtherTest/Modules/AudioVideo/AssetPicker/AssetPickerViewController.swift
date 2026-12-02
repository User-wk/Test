//
//  AssetPickerViewController.swift
//  OtherTest
//
//  Created by user on 2026/12/01.

import Photos
import PhotosUI
import SnapKit
import UIKit

enum AssetPickerFilter: Int, CaseIterable {
    case all, photo, video, livePhoto

    // MARK: - Properties

    internal var title: String {
        switch self {
        case .all:
            return "All"
        case .photo:
            return "Photo"
        case .video:
            return "Video"
        case .livePhoto:
            return "Live Photo"
        }
    }

    internal var predicate: NSPredicate {
        let imageType = PHAssetMediaType.image.rawValue
        let videoType = PHAssetMediaType.video.rawValue
        let liveSubtype = PHAssetMediaSubtype.photoLive.rawValue
        switch self {
        case .all:
            return NSPredicate(format: "mediaType == %d OR mediaType == %d", imageType, videoType)
        case .photo:
            // Live Photo 单独分类，Photo 只显示普通照片。
            return NSPredicate(format: "mediaType == %d AND (mediaSubtypes & %d) == 0", imageType, liveSubtype)
        case .video:
            return NSPredicate(format: "mediaType == %d", videoType)
        case .livePhoto:
            return NSPredicate(format: "mediaType == %d AND (mediaSubtypes & %d) != 0", imageType, liveSubtype)
        }
    }
}

/// 只负责选取并回传 PHAsset，由调用方决定选中后的导航行为。
final class AssetPickerViewController: UIViewController, PHPhotoLibraryChangeObserver {

    // MARK: - Properties

    internal var onSelect: ((PHAsset) -> Void)?

    private let filters: [AssetPickerFilter]

    private var assets: PHFetchResult<PHAsset>?

    private var isObservingLibrary = false

    private let imageManager = PHCachingImageManager()

    private weak var previewController: AssetPreviewViewController?

    private lazy var filterControl: UISegmentedControl = {
        let control = UISegmentedControl(items: filters.map(\.title))
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(filterChangedAction), for: .valueChanged)
        return control
    }()

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 2
        layout.minimumInteritemSpacing = 2
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .systemBackground
        view.alwaysBounceVertical = true
        view.dataSource = self
        view.delegate = self
        view.register(AssetPickerCell.self, forCellWithReuseIdentifier: AssetPickerCell.reuseIdentifier)
        return view
    }()

    private lazy var messageLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.numberOfLines = 0
        label.textColor = .secondaryLabel
        label.font = .systemFont(ofSize: 15)
        return label
    }()

    private lazy var permissionButton: UIButton = {
        let button = UIButton(type: .system)
        button.addTarget(self, action: #selector(permissionButtonAction), for: .touchUpInside)
        return button
    }()

    // MARK: - Life Cycle

    internal init(filters: [AssetPickerFilter] = AssetPickerFilter.allCases) {
        precondition(!filters.isEmpty)
        self.filters = filters
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if isObservingLibrary {
            PHPhotoLibrary.shared().unregisterChangeObserver(self)
        }
        imageManager.stopCachingImagesForAllAssets()
    }

    // MARK: - Overrides

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshAuthorizationAction), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAuthorization()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let layout = collectionView.collectionViewLayout as! UICollectionViewFlowLayout
        let width = floor((collectionView.bounds.width - 6) / 4)
        let size = CGSize(width: max(1, width), height: max(1, width))
        if layout.itemSize != size {
            layout.itemSize = size
            layout.invalidateLayout()
        }
    }

    // MARK: - Private

    private func installUI() {
        title = "选择素材"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never
        [filterControl, collectionView, messageLabel, permissionButton].forEach(view.addSubview)
    }

    private func makeConstraints() {
        filterControl.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(12)
            make.height.equalTo(34)
        }
        permissionButton.snp.makeConstraints { make in
            make.top.equalTo(filterControl.snp.bottom).offset(8)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(12)
            make.height.equalTo(36)
        }
        collectionView.snp.makeConstraints { make in
            make.top.equalTo(permissionButton.snp.bottom).offset(8)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        messageLabel.snp.makeConstraints { make in
            make.center.equalTo(collectionView)
            make.leading.trailing.equalTo(collectionView).inset(24)
        }
    }

    private func refreshAuthorization() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            messageLabel.text = "请允许访问相册以选择素材"
            permissionButton.isHidden = true
            filterControl.isEnabled = false
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshAuthorization()
                }
            }
            return
        }
        let canRead = status == .authorized || status == .limited
        filterControl.isEnabled = canRead
        permissionButton.isHidden = status == .authorized
        permissionButton.snp.updateConstraints { make in
            make.height.equalTo(status == .authorized ? 0 : 36)
        }
        permissionButton.setTitle(status == .limited ? "管理可访问的照片" : "前往设置，允许访问相册", for: .normal)
        if canRead {
            if !isObservingLibrary {
                PHPhotoLibrary.shared().register(self)
                isObservingLibrary = true
            }
            fetchAssets()
        } else {
            assets = nil
            collectionView.reloadData()
            messageLabel.text = "无法访问相册，请在设置中允许访问照片。"
            messageLabel.isHidden = false
        }
    }

    private func fetchAssets() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = filters[filterControl.selectedSegmentIndex].predicate
        // 使用系统「所有照片」相册，再通过 fetchAssets(in:options:) 查询素材。
        let collections = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil)
        assets = collections.firstObject.map {
            PHAsset.fetchAssets(in: $0, options: options)
        }
        collectionView.reloadData()
        messageLabel.text = "暂无可访问的\(filters[filterControl.selectedSegmentIndex].title)素材"
        messageLabel.isHidden = (assets?.count ?? 0) > 0
    }

    // MARK: - Action

    @objc
    private func refreshAuthorizationAction() {
        refreshAuthorization()
    }

    @objc
    private func filterChangedAction() {
        collectionView.setContentOffset(.zero, animated: false)
        fetchAssets()
    }

    @objc
    private func permissionButtonAction() {
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: self)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - PHPhotoLibraryChangeObserver

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            self?.refreshAuthorization()
        }
    }
}

// MARK: - UICollectionViewDataSource

extension AssetPickerViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        assets?.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AssetPickerCell.reuseIdentifier, for: indexPath) as! AssetPickerCell
        if let asset = assets?.object(at: indexPath.item) {
            let side = (collectionView.collectionViewLayout as! UICollectionViewFlowLayout).itemSize.width
            let scale = view.window?.screen.scale ?? traitCollection.displayScale
            cell.configure(asset: asset, imageManager: imageManager, targetSize: CGSize(width: side * scale, height: side * scale))
        }
        return cell
    }
}

// MARK: - UICollectionViewDelegate

extension AssetPickerViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        guard let asset = assets?.object(at: indexPath.item) else { return }
        onSelect?(asset)
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard indexPaths.count == 1,
              let indexPath = indexPaths.first,
              let asset = assets?.object(at: indexPath.item) else {
            return nil
        }
        let thumbnail = (collectionView.cellForItem(at: indexPath) as? AssetPickerCell)?.thumbnail
        // 只提供系统 Preview，不提供菜单；用稳定的 asset ID 处理预览点击。
        return UIContextMenuConfiguration(identifier: asset.localIdentifier as NSString, previewProvider: { [weak self] in
            let preview = AssetPreviewViewController(asset: asset, thumbnail: thumbnail)
            self?.previewController = preview
            return preview
        }, actionProvider: nil)
    }

    func collectionView(_ collectionView: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
        guard let identifier = configuration.identifier as? String,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            return
        }
        previewController?.stopPlayback()
        animator.preferredCommitStyle = .dismiss
        animator.addCompletion { [weak self] in
            self?.onSelect?(asset)
        }
    }

    func collectionView(_ collectionView: UICollectionView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        previewController?.stopPlayback()
    }
}

private final class AssetPickerCell: UICollectionViewCell {

    // MARK: - Properties

    internal static let reuseIdentifier = "AssetPickerCell"

    internal var thumbnail: UIImage? {
        imageView.image
    }

    private var representedAssetID: String?

    private var requestID: PHImageRequestID = PHInvalidImageRequestID

    private weak var imageManager: PHImageManager?

    private lazy var imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }()

    private lazy var badgeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        return label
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

    // MARK: - Overrides

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelImageRequest()
        imageView.image = nil
        badgeLabel.text = nil
    }

    // MARK: - Public

    internal func configure(asset: PHAsset, imageManager: PHImageManager, targetSize: CGSize) {
        cancelImageRequest()
        imageView.image = nil
        self.imageManager = imageManager
        representedAssetID = asset.localIdentifier
        if asset.mediaType == .video {
            let duration = Int(asset.duration)
            badgeLabel.text = String(format: " %02d:%02d ", duration / 60, duration % 60)
            accessibilityLabel = "视频，\(duration)秒"
        } else {
            let isLivePhoto = asset.mediaSubtypes.contains(.photoLive)
            badgeLabel.text = isLivePhoto ? " LIVE " : nil
            accessibilityLabel = isLivePhoto ? "Live Photo" : "照片"
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .opportunistic
        requestID = imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFill, options: options) { [weak self] image, _ in
            Task { @MainActor [weak self] in
                guard let self, self.representedAssetID == asset.localIdentifier else {
                    return
                }
                self.imageView.image = image
            }
        }
    }

    // MARK: - Private

    private func installUI() {
        contentView.backgroundColor = .secondarySystemBackground
        isAccessibilityElement = true
        accessibilityTraits = .button
        [imageView, badgeLabel].forEach(contentView.addSubview)
    }

    private func makeConstraints() {
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        badgeLabel.snp.makeConstraints { make in
            make.trailing.bottom.equalToSuperview().inset(4)
        }
    }

    private func cancelImageRequest() {
        representedAssetID = nil
        if requestID != PHInvalidImageRequestID {
            imageManager?.cancelImageRequest(requestID)
        }
        requestID = PHInvalidImageRequestID
    }
}
