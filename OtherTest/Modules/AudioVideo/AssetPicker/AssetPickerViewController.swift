//
//  AssetPickerViewController.swift
//  OtherTest
//
//  Created by wk on 2026/12/01.

import AVFoundation
import Photos
import PhotosUI
import SnapKit
import UIKit

enum AssetPickerFilter: Int, CaseIterable {
    
    case all, photo, video, livePhoto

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

public final class AssetPickerViewController: UIViewController {

    internal var onImport: ((AudioVideoEditor, AVAsset, Double, AudioVideoContent) -> Void)?

    private var editor: AudioVideoEditor

    private weak var previousEditorDelegate: AudioVideoEditorDelegate?

    private let progressView = CircularProgressView()

    private let filters: [AssetPickerFilter]

    private var assetsByFilter: [AssetPickerFilter: PHFetchResult<PHAsset>] = [:]

    private var assetsByCollectionView: [UICollectionView: PHFetchResult<PHAsset>] {
        var result: [UICollectionView: PHFetchResult<PHAsset>] = [:]
        for (filter, collectionView) in collectionViews {
            result[collectionView] = assetsByFilter[filter]
        }
        return result
    }

    private var pagingSize: CGSize = .zero

    private var isObservingLibrary = false

    private let imageManager = PHCachingImageManager()

    private weak var previewController: AssetPreviewViewController?

    private lazy var filterControl: UISegmentedControl = {
        let control = UISegmentedControl(items: filters.map(\.title))
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(filterChangedAction), for: .valueChanged)
        return control
    }()

    private lazy var scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        return scrollView
    }()

    private lazy var messageLabels: [AssetPickerFilter: UILabel] = Dictionary(uniqueKeysWithValues: filters.map { filter in
        let label = UILabel()
        label.textAlignment = .center
        label.numberOfLines = 0
        label.textColor = .secondaryLabel
        label.font = .systemFont(ofSize: 15)
        return (filter, label)
    })

    private lazy var collectionViews: [AssetPickerFilter: UICollectionView] = Dictionary(uniqueKeysWithValues: filters.map { filter in
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 1
        layout.minimumInteritemSpacing = 1
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .systemBackground
        collectionView.backgroundView = messageLabels[filter]
        collectionView.alwaysBounceVertical = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(AssetPickerCell.self, forCellWithReuseIdentifier: AssetPickerCell.reuseIdentifier)
        return (filter, collectionView)
    })

    private lazy var permissionButton: UIButton = {
        let button = UIButton(type: .system)
        button.addTarget(self, action: #selector(permissionButtonAction), for: .touchUpInside)
        return button
    }()

    // MARK: - Life Cycle

    public convenience init() {
        self.init(editor: AudioVideoEditor())
    }

    internal init(editor: AudioVideoEditor) {
        self.editor = editor
        self.filters = AssetPickerFilter.allCases
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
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

    public override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAuthorization()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard scrollView.bounds.width > 0, pagingSize != scrollView.bounds.size else { return }
        pagingSize = scrollView.bounds.size
        collectionViews.values.forEach { $0.collectionViewLayout.invalidateLayout() }
        scrollToSelectedFilter(animated: false)
    }

    // MARK: - Private

    private func installUI() {
        title = "选择素材"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never
        [filterControl, scrollView, permissionButton, progressView].forEach(view.addSubview)
        collectionViews.values.forEach(scrollView.addSubview)
    }

    private func makeConstraints() {
        progressView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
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
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(filterControl.snp.bottom).offset(8)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }

        var previousCollectionView: UICollectionView?
        for filter in filters {
            guard let collectionView = collectionViews[filter] else { continue }
            
            collectionView.snp.makeConstraints { make in
                make.top.bottom.equalTo(scrollView.contentLayoutGuide)
                make.width.height.equalTo(scrollView.frameLayoutGuide)
                if let previousCollectionView {
                    make.leading.equalTo(previousCollectionView.snp.trailing)
                } else {
                    make.leading.equalTo(scrollView.contentLayoutGuide)
                }
                if filter == filters.last {
                    make.trailing.equalTo(scrollView.contentLayoutGuide)
                }
            }
            previousCollectionView = collectionView
        }
    }

    private func refreshAuthorization() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            showAuthorizationMessage("请允许访问相册以选择素材")
            permissionButton.isHidden = true
            filterControl.isEnabled = false
            scrollView.isScrollEnabled = false
            // 系统相册权限弹窗
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshAuthorization()
                }
            }
            return
        }
        
        let canRead = status == .authorized || status == .limited
        filterControl.isEnabled = canRead
        scrollView.isScrollEnabled = canRead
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
            showAuthorizationMessage("无法访问相册，请在设置中允许访问照片。")
        }
    }

    private func fetchAssets() {
        // 使用系统「所有照片」相册，再通过 fetchAssets(in:options:) 查询素材。
        let collections = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil)
        for filter in filters {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.predicate = filter.predicate
            assetsByFilter[filter] = collections.firstObject.map {
                PHAsset.fetchAssets(in: $0, options: options)
            }
            collectionViews[filter]?.reloadData()
            messageLabels[filter]?.text = "暂无可访问的\(filter.title)素材"
            messageLabels[filter]?.isHidden = (assetsByFilter[filter]?.count ?? 0) > 0
        }
    }

    private func showAuthorizationMessage(_ message: String) {
        imageManager.stopCachingImagesForAllAssets()
        assetsByFilter.removeAll()
        for filter in filters {
            collectionViews[filter]?.reloadData()
            messageLabels[filter]?.text = message
            messageLabels[filter]?.isHidden = false
        }
    }

    private func scrollToSelectedFilter(animated: Bool) {
        let offset = CGPoint(x: CGFloat(filterControl.selectedSegmentIndex) * scrollView.bounds.width, y: 0)
        scrollView.setContentOffset(offset, animated: animated)
    }

    private func updateSelectedFilter() {
        guard scrollView.bounds.width > 0 else { return }
        let index = Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())
        filterControl.selectedSegmentIndex = min(max(0, index), filters.count - 1)
    }
    
    private func itemSize(for collectionView: UICollectionView) -> CGSize {
        guard let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout else { return .zero}
        let contentInset = collectionView.adjustedContentInset
        let width = max(0, collectionView.bounds.width - contentInset.left - contentInset.right - layout.sectionInset.left - layout.sectionInset.right)
        let columns = max(1, (width / 100).rounded())
        let spacing = layout.minimumInteritemSpacing * (columns - 1)
        let side = max(1, floor((width - spacing) / columns))
        return CGSize(width: side, height: side)
    }

    private func importAsset(_ asset: PHAsset) {
        guard editor.progress == nil, progressView.isHidden else { return }
        previousEditorDelegate = editor.delegate
        editor.delegate = self
        editor.append(asset: asset)
    }

    private func finishImport(completion: @escaping () -> Void) {
        progressView.hide { [weak self] in
            guard let self else { return }
            self.view.isUserInteractionEnabled = true
            self.navigationController?.view.isUserInteractionEnabled = true
            self.navigationController?.isModalInPresentation = false
            self.editor.delegate = self.previousEditorDelegate
            self.previousEditorDelegate = nil
            completion()
        }
    }

    // MARK: - Action

    @objc
    private func filterChangedAction() {
        view.layoutIfNeeded()
        scrollToSelectedFilter(animated: true)
    }

    @objc
    private func permissionButtonAction() {
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: self)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - PHPhotoLibraryChangeObserver
extension AssetPickerViewController: PHPhotoLibraryChangeObserver {
    public nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            self?.refreshAuthorization()
        }
    }
}

// MARK: - UICollectionViewDataSource,UICollectionViewDelegate
extension AssetPickerViewController: UICollectionViewDataSource,UICollectionViewDelegate,UICollectionViewDelegateFlowLayout {
    
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return assetsByCollectionView[collectionView]?.count ?? 0
    }

    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        return itemSize(for: collectionView)
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AssetPickerCell.reuseIdentifier, for: indexPath) as! AssetPickerCell
        if let asset = assetsByCollectionView[collectionView]?.object(at: indexPath.item) {
            let size = itemSize(for: collectionView)
            let scale = view.window?.screen.scale ?? traitCollection.displayScale
            cell.configure(asset: asset, imageManager: imageManager, thumbnailPixelSize: CGSize(width: size.width * scale, height: size.height * scale))
        }
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard indexPaths.count == 1, let indexPath = indexPaths.first, let asset = assetsByCollectionView[collectionView]?.object(at: indexPath.item) else {
            return nil
        }
        let thumbnail = (collectionView.cellForItem(at: indexPath) as? AssetPickerCell)?.thumbnail
        return UIContextMenuConfiguration(identifier: asset.localIdentifier as NSString, previewProvider: { [weak self] in
            let preview = AssetPreviewViewController(asset: asset, thumbnail: thumbnail)
            self?.previewController = preview
            return preview
        }, actionProvider: nil)
    }

    public func collectionView(_ collectionView: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
        guard let identifier = configuration.identifier as? String,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            return
        }
        previewController?.stopPlayback()
        animator.preferredCommitStyle = .dismiss
        animator.addCompletion { [weak self] in
            self?.importAsset(asset)
        }
    }

    public func collectionView(_ collectionView: UICollectionView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        previewController?.stopPlayback()
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        guard let asset = assetsByCollectionView[collectionView]?.object(at: indexPath.item) else { return }
        importAsset(asset)
    }
}

// MARK: - AudioVideoEditorDelegate
extension AssetPickerViewController: AudioVideoEditorDelegate {

    func audioVideoEditorDidChangeState(_ editor: AudioVideoEditor) {
        guard let progress = editor.progress else { return }
        view.isUserInteractionEnabled = false
        navigationController?.view.isUserInteractionEnabled = false
        navigationController?.isModalInPresentation = true
        progressView.show(progress: progress)
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didAppend asset: AVAsset, duration: Double, content: AudioVideoContent) {
        finishImport { [weak self] in
            guard let self else { return }
            // 首次选择后将 editor 交给编辑页，下次返回选择器时从新工程开始。
            self.editor = AudioVideoEditor()
            self.onImport?(editor, asset, duration, content)
        }
    }

    func audioVideoEditor(_ editor: AudioVideoEditor, didFailImport error: Error) {
        finishImport { [weak self] in
            guard let self else { return }
            let alert = UIAlertController(title: "添加失败", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .cancel))
            self.present(alert, animated: true)
        }
    }
}

// MARK: - UIScrollViewDelegate
extension AssetPickerViewController {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        updateSelectedFilter()
    }
}
