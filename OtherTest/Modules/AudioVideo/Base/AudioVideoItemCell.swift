//
//  AudioVideoItemCell.swift
//  Modules
//
//  Created by wk on 2026/12/7.
//

import UIKit
import SnapKit

final class AudioVideoItemCell: UICollectionViewCell {

    static let reuseIdentifier = "AudioVideoItemCell"

    private lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.tintColor = AudioVideoAppearance.textColor
        return view
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12)
        label.textColor = AudioVideoAppearance.textColor
        label.textAlignment = .center
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isSelected: Bool {
        didSet {
            updateSelectionAppearance()
        }
    }

    func configure(title: String, image: UIImage?) {
        titleLabel.text = title
        imageView.image = image
        updateSelectionAppearance()
    }

    private func installUI() {
        [imageView, titleLabel].forEach(contentView.addSubview)
    }

    private func makeConstraints() {
        imageView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.centerX.equalToSuperview()
            make.size.equalTo(25)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview()
        }
    }

    private func updateSelectionAppearance() {
        let color = isSelected ? AudioVideoAppearance.tintColor : AudioVideoAppearance.textColor
        imageView.tintColor = color
        titleLabel.textColor = color
    }
}
