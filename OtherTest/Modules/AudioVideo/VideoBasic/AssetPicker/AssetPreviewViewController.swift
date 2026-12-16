//
//  AssetPreviewViewController.swift
//  OtherTest
//
//  Created by wk on 2026/12/01.

import AVFoundation
import Photos
import PhotosUI
import SnapKit
import UIKit

final class AssetPreviewViewController: UIViewController {

    private let asset: PHAsset

    private let thumbnail: UIImage?

    private let imageManager = PHImageManager()

    private var requestIDs: [PHImageRequestID] = []

    private var isPreviewVisible = false

    private lazy var imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        return imageView
    }()

    private lazy var livePhotoView: PHLivePhotoView = {
        let livePhotoView = PHLivePhotoView()
        livePhotoView.contentMode = .scaleAspectFill
        livePhotoView.isHidden = true
        return livePhotoView
    }()

    private lazy var player: AVPlayer = {
        let player = AVPlayer()
        return player
    }()

    private lazy var playerLayer: AVPlayerLayer = {
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        return layer
    }()

    // MARK: - Life Cycle

    internal init(asset: PHAsset, thumbnail: UIImage?) {
        self.asset = asset
        self.thumbnail = thumbnail
        super.init(nibName: nil, bundle: nil)
        let ratio = CGFloat(max(1, asset.pixelHeight)) / CGFloat(max(1, asset.pixelWidth))
        preferredContentSize = CGSize(width: 360, height: min(500, max(160, 360 * ratio)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        player.pause()
        requestIDs.forEach {
            imageManager.cancelImageRequest($0)
        }
    }

    // MARK: - Overrides

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        loadPreview()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = view.bounds
        CATransaction.commit()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isPreviewVisible = true
        player.play()
        if livePhotoView.livePhoto != nil {
            livePhotoView.startPlayback(with: .full)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopPlayback()
    }

    // MARK: - Public

    func stopPlayback() {
        isPreviewVisible = false
        player.pause()
        livePhotoView.stopPlayback()
    }

    // MARK: - Private

    private func installUI() {
        view.backgroundColor = .black
        view.addSubview(imageView)
        view.layer.addSublayer(playerLayer)
        view.addSubview(livePhotoView)
    }

    private func makeConstraints() {
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        livePhotoView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func loadPreview() {
        imageView.image = thumbnail
        let targetSize = CGSize(width: preferredContentSize.width * traitCollection.displayScale, height: preferredContentSize.height * traitCollection.displayScale)
        if asset.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            requestIDs.append(imageManager.requestPlayerItem(forVideo: asset, options: options) { [weak self] item, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard let item else {
                        return
                    }
                    self.player.replaceCurrentItem(with: item)
                    if self.isPreviewVisible {
                        self.player.play()
                    }
                }
            })
        } else if asset.mediaSubtypes.contains(.photoLive) {
            let options = PHLivePhotoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            requestIDs.append(imageManager.requestLivePhoto(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { [weak self] photo, info in
                guard (info?[PHImageResultIsDegradedKey] as? Bool) != true else { return }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard let photo else {
                        return
                    }
                    self.livePhotoView.livePhoto = photo
                    self.livePhotoView.isHidden = false
                    if self.isPreviewVisible {
                        self.livePhotoView.startPlayback(with: .full)
                    }
                }
            })
        } else {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            requestIDs.append(imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { [weak self] image, info in
                guard (info?[PHImageResultIsDegradedKey] as? Bool) != true else { return }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard let image else {
                        return
                    }
                    self.imageView.image = image
                }
            })
        }
    }
}
