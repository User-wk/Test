//
//  HomeViewController.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import CTMediator
import SnapKit
import TestUI
import UIKit

fileprivate struct DemoEntryItem {
    let title: String
    let subtitle: String
    let iconName: String
    let destinationBuilder: () -> UIViewController?
}

public final class HomeViewController: UIViewController {

    // MARK: - Properties

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 32, weight: .bold)
        label.textColor = .label
        label.text = "组件演示"
        return label
    }()

    private lazy var subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "通过列表进入各个独立页面"
        return label
    }()

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(DemoEntryCell.self, forCellWithReuseIdentifier: DemoEntryCell.reuseIdentifier)
        return collectionView
    }()

    private lazy var demoItems: [DemoEntryItem] = [
        DemoEntryItem(
            title: "AudioVideo",
            subtitle: "视频处理相关内容",
            iconName: "play.rectangle",
            destinationBuilder: {
                CTMediator.sharedInstance().audioVideoAssetPickerViewController()
            }
        ),
        DemoEntryItem(
            title: "Slider",
            subtitle: "查看独立滑杆页面，包含两个 CenteredNeutralSlider 示例。",
            iconName: "slider.horizontal.3",
            destinationBuilder: { SliderViewController() }
        ),
        DemoEntryItem(
            title: "Color Picker",
            subtitle: "查看独立调色盘页面，包含颜色板、颜色条和手动输入。",
            iconName: "paintpalette",
            destinationBuilder: { ColorPickerViewController() }
        ),
        DemoEntryItem(
            title: "系统浮层选择菜单",
            subtitle: "原生分辨率菜单，将系统金币表情和消耗量放在分辨率文字后面。",
            iconName: "chevron.up.chevron.down",
            destinationBuilder: { FloatingSelectionViewController() }
        ),
        DemoEntryItem(
            title: "自定义浮层选择菜单",
            subtitle: "系统 Popover 动画 + 自定义右侧图片布局，可与原生 UIMenu 对比。",
            iconName: "rectangle.and.hand.point.up.left",
            destinationBuilder: { CustomMenuViewController() }
        ),
        DemoEntryItem(
            title: "自定义绘图的使用",
            subtitle: "使用UIGraphicsGetCurrentContext、UIBezierPath画消息矩形框",
            iconName: "hand.draw",
            destinationBuilder: { GraphicsViewController() }
        ),
    ]

    // MARK: - Life Cycle

    public init() {
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    public override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - Private

    private func installUI() {
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        [titleLabel, subtitleLabel, collectionView].forEach(view.addSubview)
        makeConstraints()
    }

    private func makeConstraints() {
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.left.right.equalToSuperview().inset(20)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(20)
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(24)
            make.left.right.bottom.equalTo(view.safeAreaLayoutGuide).inset(20)
        }
    }
}

// MARK: - UICollectionViewDataSource

extension HomeViewController: UICollectionViewDataSource {
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        demoItems.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DemoEntryCell.reuseIdentifier,for: indexPath) as? DemoEntryCell else {
            return UICollectionViewCell()
        }
        cell.configure(with: demoItems[indexPath.item])
        return cell
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension HomeViewController: UICollectionViewDelegateFlowLayout {
    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let destination = demoItems[indexPath.item].destinationBuilder() else {
            let alert = UIAlertController(title: "无法打开页面", message: "请稍后重试。", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .default))
            present(alert, animated: true)
            return
        }
        navigationController?.pushViewController(destination, animated: true)
    }

    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: collectionView.bounds.width, height: 112)
    }
}

private final class DemoEntryCell: UICollectionViewCell {

    static let reuseIdentifier = "DemoEntryCell"

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 24
        return view
    }()

    private let iconContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.12)
        view.layer.cornerRadius = 22
        return view
    }()

    private let iconView: UIImageView = {
        let imageView = UIImageView()
        imageView.tintColor = .systemBlue
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 18, weight: .semibold)
        label.textColor = .label
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 13, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 2
        return label
    }()

    private let chevronView: UIImageView = {
        let imageView = UIImageView(image: UIImage(systemName: "chevron.right"))
        imageView.tintColor = .tertiaryLabel
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        InstallUI()
        makeConstraints()
    }

    private func InstallUI() {
        contentView.addSubview(cardView)
        [iconContainerView, titleLabel, subtitleLabel, chevronView].forEach(cardView.addSubview)
        iconContainerView.addSubview(iconView)
    }

    private func makeConstraints() {
        cardView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        iconContainerView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(18)
            make.centerY.equalToSuperview()
            make.size.equalTo(CGSize(width: 44, height: 44))
        }

        iconView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(CGSize(width: 20, height: 20))
        }

        chevronView.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-18)
            make.size.equalTo(CGSize(width: 12, height: 20))
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.left.equalTo(iconContainerView.snp.right).offset(14)
            make.right.lessThanOrEqualTo(chevronView.snp.left).offset(-12)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(6)
            make.left.equalTo(titleLabel)
            make.right.equalTo(chevronView.snp.left).offset(-12)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            let scale: CGFloat = isHighlighted ? 0.98 : 1
            let alpha: CGFloat = isHighlighted ? 0.86 : 1
            UIView.animate(withDuration: 0.18) {
                self.cardView.transform = CGAffineTransform(scaleX: scale, y: scale)
                self.cardView.alpha = alpha
            }
        }
    }

    func configure(with item: DemoEntryItem) {
        titleLabel.text = item.title
        subtitleLabel.text = item.subtitle
        iconView.image = UIImage(systemName: item.iconName)
    }
}
