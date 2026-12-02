//
//  PopoverMenuCell.swift
//  OtherTest
//
//  Created by User on 2026/10/10.
//

import UIKit
import SnapKit

final class PopoverMenuCell: UITableViewCell {

    static let reuseIdentifier = "PopoverMenuCell"

    private lazy var checkView: UIImageView = {
        let configuration = UIImage.SymbolConfiguration(weight: .bold)
        let imageView = UIImageView(image: UIImage(systemName: "checkmark", withConfiguration: configuration))
        imageView.tintColor = .label
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.boldSystemFont(ofSize: 16)
        label.textColor = .label
        return label
    }()

    private lazy var itemImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .label
        return imageView
    }()

    private lazy var trailingLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14)
        label.textColor = .secondaryLabel
        label.textAlignment = .left
        return label
    }()

    // MARK: - Life Cycle

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public

    func fittingWidth(for item: PopoverMenuButton.Item) -> CGFloat {
        configure(item: item, isChecked: false)
        return ceil(contentView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width)
    }

    func configure(item: PopoverMenuButton.Item, isChecked: Bool) {
        titleLabel.text = item.title
        itemImageView.image = item.image
        itemImageView.isHidden = item.image == nil
        trailingLabel.text = item.trailingText
        setChecked(isChecked)
    }

    func setChecked(_ isChecked: Bool) {
        checkView.isHidden = !isChecked
    }

    // MARK: - Private

    private func installUI() {
        backgroundColor = .clear
        [checkView, titleLabel, itemImageView, trailingLabel].forEach(contentView.addSubview)
    }

    private func makeConstraints() {
        checkView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(14)
            make.centerY.equalToSuperview()
            make.size.equalTo(16)
        }
        titleLabel.snp.makeConstraints { make in
            make.leading.equalTo(checkView.snp.trailing).offset(8)
            make.trailing.equalTo(itemImageView.snp.leading).offset(-20)
            make.centerY.equalToSuperview()
            make.width.greaterThanOrEqualTo(0)
        }
        itemImageView.snp.makeConstraints { make in
            make.trailing.equalTo(trailingLabel.snp.leading).offset(-6)
            make.centerY.equalToSuperview()
            make.size.equalTo(20)
        }
        trailingLabel.snp.makeConstraints { make in
            make.trailing.equalToSuperview().inset(14)
            make.centerY.equalToSuperview()
            make.width.equalTo(24)
        }
    }
}
