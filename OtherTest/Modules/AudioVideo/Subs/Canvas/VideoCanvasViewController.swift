//
//  VideoCanvasViewController.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import SnapKit
import UIKit

final class VideoCanvasViewController: SubContainerViewController {

    private let settings: AudioVideoEditingSettings

    private let bottomBarHeight: CGFloat = 44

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
        label.text = "Canvas"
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

    private lazy var placeholderLabel: UILabel = {
        let label = UILabel()
        label.text = "画布工具待添加"
        label.textColor = AudioVideoAppearance.secondaryTextColor
        label.font = .systemFont(ofSize: 14)
        label.textAlignment = .center
        return label
    }()

    // MARK: - Life Cycle

    required init(settings: AudioVideoEditingSettings) {
        self.settings = settings
        super.init(settings: settings)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
    }

    // MARK: - Private

    private func installUI() {
        view.addSubview(contentView)
        view.addSubview(bottomBar)
        [cancelButton, titleLabel, confirmButton].forEach(bottomBar.addSubview)
        contentView.addSubview(placeholderLabel)
    }

    private func makeConstraints() {
        contentView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalTo(bottomBar.snp.top)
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
        titleLabel.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalTo(cancelButton.snp.trailing)
            make.trailing.equalTo(confirmButton.snp.leading)
        }
        placeholderLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    // MARK: - Action

    @objc
    private func cancelButtonAction() {
        delegate?.subContainerViewController(self, didFinishWith: settings, isConfirmed: false)
    }

    @objc
    private func confirmButtonAction() {
        delegate?.subContainerViewController(self, didFinishWith: settings, isConfirmed: true)
    }
}
