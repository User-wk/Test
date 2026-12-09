//
//  VideoGradientCollectionViewCell.swift
//  AudioVideo
//
//  Created by user on 2026/12/08.

import SnapKit
import UIKit

final class VideoGradientCollectionViewCell: UICollectionViewCell {

    static let reuseIdentifier = "VideoGradientCollectionViewCell"

    private lazy var gradientView = UIView()

    private lazy var emptyImageView: UIImageView = {
        let view = UIImageView(image: UIImage(named: "icon_empty")?.withRenderingMode(.alwaysTemplate))
        view.contentMode = .scaleAspectFit
        view.tintColor = AudioVideoAppearance.textColor
        view.isHidden = true
        return view
    }()

    private lazy var gradientLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.startPoint = CGPoint(x: 0.5, y: 0)
        layer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.masksToBounds = true
        return layer
    }()

    private lazy var selectedMaskLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.lineWidth = 0
        layer.fillColor = UIColor.black.cgColor
        layer.fillRule = .evenOdd
        return layer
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

    override var isSelected: Bool {
        didSet {
            gradientLayer.mask = isSelected ? selectedMaskLayer : nil
            emptyImageView.tintColor = isSelected ? AudioVideoAppearance.tintColor : AudioVideoAppearance.textColor
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.layoutIfNeeded()
        
        let bounds = gradientView.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = min(bounds.width, bounds.height) / 2
        selectedMaskLayer.frame = bounds
        let path = UIBezierPath(rect: bounds)
        path.append(UIBezierPath(ovalIn: bounds.insetBy(dx: bounds.width * 0.115, dy: bounds.height * 0.115)))
        path.append(UIBezierPath(ovalIn: bounds.insetBy(dx: bounds.width * 0.23, dy: bounds.height * 0.23)))
        selectedMaskLayer.path = path.cgPath
        
        CATransaction.commit()
    }

    // MARK: - Public

    func configure(colors: [UIColor]) {
        gradientView.isHidden = colors.isEmpty
        emptyImageView.isHidden = !colors.isEmpty
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.colors = colors.map { $0.cgColor }
        CATransaction.commit()
    }

    // MARK: - Private

    private func installUI() {
        contentView.addSubview(gradientView)
        contentView.addSubview(emptyImageView)
        gradientView.layer.addSublayer(gradientLayer)
    }

    private func makeConstraints() {
        gradientView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        emptyImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(25)
        }
    }
}
