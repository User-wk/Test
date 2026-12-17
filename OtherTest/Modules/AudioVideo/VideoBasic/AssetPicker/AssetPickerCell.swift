//
//  AssetPickerCell.swift
//  Modules
//
//  Created by wk on 2026/12/3.
//

import UIKit
import Photos
import PhotosUI
import SnapKit

final class AssetPickerCell: UICollectionViewCell {

    static let reuseIdentifier = "AssetPickerCell"

    var thumbnail: UIImage? {
        imageView.image
    }

    // 当前绑定资源的标识，用于丢弃 cell 复用前的异步缩略图回调。
    private var currentAssetIdentifier: String?

    private var requestID: PHImageRequestID = PHInvalidImageRequestID

    private weak var imageManager: PHImageManager?

    private var onRemove: (() -> Void)?

    private lazy var imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }()

    private lazy var durationLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        label.isHidden = true
        return label
    }()

    private lazy var livePhotoBadgeView: UIImageView = {
        let imageView = UIImageView(image: PHLivePhotoView.livePhotoBadgeImage(options: .overContent))
        imageView.contentMode = .scaleAspectFit
        imageView.isHidden = true
        return imageView
    }()

    private lazy var selectionImageView: UIImageView = {
        let imageView = UIImageView(image: UIImage(named: "icon_select"))
        imageView.contentMode = .scaleAspectFit
        imageView.isHidden = true
        return imageView
    }()

    private lazy var removeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_remove"), for: .normal)
        button.imageView?.contentMode = .scaleAspectFit
        button.isHidden = true
        button.addTarget(self, action: #selector(removeButtonAction), for: .touchUpInside)
        return button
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
        durationLabel.text = nil
        durationLabel.isHidden = true
        livePhotoBadgeView.isHidden = true
        selectionImageView.isHidden = true
        removeButton.isHidden = true
        onRemove = nil
    }

    // MARK: - Public

    internal func updateSelection(isSelected: Bool) {
        selectionImageView.isHidden = !isSelected
    }

    internal func configure(asset: PHAsset, imageManager: PHImageManager, thumbnailPixelSize: CGSize, isAssetSelected: Bool = false, onRemove: (() -> Void)? = nil) {
        cancelImageRequest()
        imageView.image = nil
        self.imageManager = imageManager
        currentAssetIdentifier = asset.localIdentifier
        self.onRemove = onRemove
        removeButton.isHidden = onRemove == nil
        updateSelection(isSelected: isAssetSelected)
        
        durationLabel.text = nil
        durationLabel.isHidden = asset.mediaType != .video
        livePhotoBadgeView.isHidden = asset.mediaType != .image || !asset.mediaSubtypes.contains(.photoLive)
        
        if asset.mediaType == .video {
            let duration = Int(asset.duration)
            durationLabel.text = String(format: " %02d:%02d ", duration / 60, duration % 60)
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .opportunistic
        requestID = imageManager.requestImage(for: asset, targetSize: thumbnailPixelSize, contentMode: .aspectFill, options: options) { [weak self] image, _ in
            Task { @MainActor [weak self] in
                guard let self, self.currentAssetIdentifier == asset.localIdentifier else {
                    return
                }
                self.imageView.image = image
            }
        }
    }

    // MARK: - Private

    private func installUI() {
        contentView.backgroundColor = .secondarySystemBackground
        [imageView, durationLabel, livePhotoBadgeView, selectionImageView, removeButton].forEach(contentView.addSubview)
    }

    private func makeConstraints() {
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        durationLabel.snp.makeConstraints { make in
            make.leading.bottom.equalToSuperview().inset(4)
        }
        livePhotoBadgeView.snp.makeConstraints { make in
            make.leading.top.equalToSuperview().inset(4)
            make.size.equalTo(24)
        }
        selectionImageView.snp.makeConstraints { make in
            make.top.trailing.equalToSuperview().inset(4)
            make.size.equalTo(24)
        }
        removeButton.snp.makeConstraints { make in
            make.top.trailing.equalToSuperview().inset(4)
            make.size.equalTo(24)
        }
    }

    private func cancelImageRequest() {
        currentAssetIdentifier = nil
        if requestID != PHInvalidImageRequestID {
            imageManager?.cancelImageRequest(requestID)
        }
        requestID = PHInvalidImageRequestID
    }

    // MARK: - Action

    @objc
    private func removeButtonAction() {
        onRemove?()
    }
}
