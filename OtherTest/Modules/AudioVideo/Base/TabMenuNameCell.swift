//
//  TabMenuNameCell.swift
//  AudioVideo
//
//  Created by user on 2026/12/08.

import SnapKit
import UIKit

final class TabMenuNameCell: UICollectionViewCell {

    static let reuseIdentifier = "TabMenuNameCell"

    private var icon: UIImage?

    private var showsNewFeaturePoint = false

    private var showsAdjustmentPoint = false

    private lazy var containerView = UIView()

    private lazy var selectionBackgroundView: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 16
        view.isUserInteractionEnabled = false
        return view
    }()

    private lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.tintColor = AudioVideoAppearance.tintColor
        view.contentMode = .scaleAspectFit
        view.alpha = 0
        view.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
        return view
    }()

    private lazy var label: UILabel = {
        let label = UILabel()
        label.textColor = AudioVideoAppearance.secondaryTextColor
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textAlignment = .center
        return label
    }()

    private lazy var selectedLabel: UILabel = {
        let label = UILabel()
        label.textColor = AudioVideoAppearance.tintColor
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textAlignment = .center
        label.alpha = 0
        return label
    }()

    private lazy var newPointView: UIView = {
        let view = UIView()
        view.backgroundColor = .systemOrange
        view.layer.cornerRadius = 3
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }()

    private lazy var adjustmentPointView: UIView = {
        let view = UIView()
        view.backgroundColor = AudioVideoAppearance.tintColor
        view.layer.cornerRadius = 1.5
        view.isHidden = true
        view.alpha = 0
        view.isUserInteractionEnabled = false
        return view
    }()

    // MARK: - Overrides

    override var isSelected: Bool {
        didSet {
            guard isSelected != oldValue else { return }
            updateSelectionAppearance(animated: true)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public

    func configure(name: String, icon: UIImage?, fontSize: CGFloat, showsNewFeaturePoint: Bool, adjustmentPointEnabled: Bool, showsAdjustmentPoint: Bool) {
        self.icon = icon
        self.showsNewFeaturePoint = showsNewFeaturePoint
        self.showsAdjustmentPoint = showsAdjustmentPoint
        label.text = name
        selectedLabel.text = name
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        label.font = font
        selectedLabel.font = font
        imageView.image = icon
        newPointView.isHidden = !showsNewFeaturePoint
        adjustmentPointView.isHidden = !adjustmentPointEnabled
        containerView.snp.updateConstraints { make in
            make.top.equalToSuperview().offset(adjustmentPointEnabled ? 3 : 0)
        }
        UIView.performWithoutAnimation {
            updateSelectionAppearance(animated: false)
        }
    }

    // MARK: - Private

    private func installUI() {
        [selectionBackgroundView, containerView, adjustmentPointView].forEach(contentView.addSubview)
        [imageView, label, selectedLabel, newPointView].forEach(containerView.addSubview)
    }

    private func makeConstraints() {
        containerView.snp.makeConstraints { make in
            make.centerX.top.equalToSuperview()
            make.height.equalTo(32)
        }
        selectionBackgroundView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.top.equalTo(containerView)
            make.height.equalTo(32)
        }
        imageView.snp.makeConstraints { make in
            make.leading.centerY.equalToSuperview()
            make.size.equalTo(18)
        }
        label.snp.makeConstraints { make in
            make.leading.trailing.centerY.equalToSuperview()
        }
        selectedLabel.snp.makeConstraints { make in
            make.edges.equalTo(label)
        }
        newPointView.snp.makeConstraints { make in
            make.leading.equalTo(label.snp.trailing).offset(2)
            make.top.equalTo(label).offset(1)
            make.size.equalTo(6)
        }
        adjustmentPointView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(selectionBackgroundView.snp.bottom).offset(3)
            make.size.equalTo(3)
        }
    }

    private func updateSelectionAppearance(animated: Bool) {
        label.snp.remakeConstraints { make in
            make.trailing.centerY.equalToSuperview()
            if isSelected, icon != nil {
                make.leading.equalTo(imageView.snp.trailing).offset(4)
            } else {
                make.leading.equalToSuperview()
            }
        }
        let updates = {
            self.selectionBackgroundView.backgroundColor = self.isSelected ? AudioVideoAppearance.tintColor.withAlphaComponent(0.25) : .clear
            self.label.alpha = self.isSelected ? 0 : 1
            self.selectedLabel.alpha = self.isSelected ? 1 : 0
            self.imageView.alpha = self.isSelected && self.icon != nil ? 1 : 0
            self.imageView.transform = self.isSelected ? .identity : CGAffineTransform(scaleX: 0.01, y: 0.01)
            self.newPointView.alpha = self.showsNewFeaturePoint && !self.isSelected ? 1 : 0
            self.adjustmentPointView.alpha = self.showsAdjustmentPoint && !self.isSelected ? 1 : 0
            self.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut], animations: updates)
        } else {
            updates()
        }
    }
}
