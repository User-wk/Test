//
//  TabMenuNameView.swift
//  AudioVideo
//
//  Created by user on 2026/12/08.

import SnapKit
import UIKit

@MainActor
protocol TabMenuNameViewDelegate: AnyObject {
    func nameView(_ nameView: TabMenuNameView, didSelectAt index: Int, animated: Bool)
    func nameView(_ nameView: TabMenuNameView, shouldSelectAt index: Int) -> Bool
}

extension TabMenuNameViewDelegate {
    func nameView(_ nameView: TabMenuNameView, shouldSelectAt index: Int) -> Bool {
        true
    }
}

final class TabMenuNameView: UIView {

    internal weak var delegate: TabMenuNameViewDelegate?

    internal var names: [String] = [] {
        didSet {
            if !names.indices.contains(selection) {
                selection = NSNotFound
            }
            reloadData()
        }
    }

    internal var icons: [UIImage]? {
        didSet {
            reloadData()
        }
    }

    internal var showNewFeaturePoints: [Bool]? {
        didSet {
            updateVisibleCells()
        }
    }

    internal var showAdjustmentPoints: [Bool]? {
        didSet {
            updateVisibleCells()
            displayCollectionView.snp.updateConstraints { make in
                make.height.equalTo(itemHeight)
            }
            displayCollectionView.collectionViewLayout.invalidateLayout()
        }
    }

    internal var selectedIndex: Int {
        get { selection }
        set { setSelectedIndex(newValue) }
    }

    internal var leadingGridientBeginOffset: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    internal var leadingGridientEndOffset: CGFloat = 12 {
        didSet { setNeedsLayout() }
    }

    internal var trailingGridientBeginOffset: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    internal var trailingGridientEndOffset: CGFloat = 12 {
        didSet { setNeedsLayout() }
    }

    internal var contentTranslationX: CGFloat = 0 {
        didSet {
            displayCollectionView.transform = CGAffineTransform(translationX: contentTranslationX, y: 0)
        }
    }

    internal var itemSpacing: CGFloat = 28 {
        didSet {
            guard let layout = displayCollectionView.collectionViewLayout as? UICollectionViewFlowLayout else { return }
            layout.minimumLineSpacing = itemSpacing
            layout.minimumInteritemSpacing = itemSpacing
            layout.invalidateLayout()
        }
    }

    internal var selectedHorizontalPadding: CGFloat = 24 {
        didSet {
            displayCollectionView.collectionViewLayout.invalidateLayout()
        }
    }

    internal var fontSize: CGFloat = 14 {
        didSet {
            reloadData()
        }
    }

    private var selection = NSNotFound

    private var lastLayoutSize = CGSize.zero

    private var itemHeight: CGFloat {
        showAdjustmentPoints == nil ? 32 : 44
    }

    private lazy var displayCollectionView: UICollectionView = {
        let layout = MiddleLeftAlignFlowLayout()
        layout.minimumLineSpacing = itemSpacing
        layout.minimumInteritemSpacing = itemSpacing
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.showsHorizontalScrollIndicator = false
        view.contentInsetAdjustmentBehavior = .never
        view.delegate = self
        view.dataSource = self
        view.register(TabMenuNameCell.self, forCellWithReuseIdentifier: TabMenuNameCell.reuseIdentifier)
        return view
    }()

    private lazy var maskLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.colors = [UIColor.clear, .clear, .black, .black, .clear, .clear].map { $0.cgColor }
        return layer
    }()

    // MARK: - Overrides

    override var intrinsicContentSize: CGSize {
        CGSize(width: 100, height: 50)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        installUI()
        makeConstraints()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateMask()
        // 只有尺寸变化时重新居中，避免打断选中动画。
        guard lastLayoutSize != bounds.size else { return }
        lastLayoutSize = bounds.size
        displayCollectionView.collectionViewLayout.invalidateLayout()
        if names.indices.contains(selection), bounds.width > 0 {
            displayCollectionView.selectItem(at: IndexPath(item: selection, section: 0), animated: false, scrollPosition: .centeredHorizontally)
        }
    }

    // MARK: - Public

    internal func setSelectedIndex(_ index: Int, callDelegate: Bool = false, animated: Bool = false) {
        guard names.indices.contains(index) else { return }
        selection = index
        layoutIfNeeded()
        let indexPath = IndexPath(item: index, section: 0)
        displayCollectionView.selectItem(at: indexPath, animated: animated, scrollPosition: [])
        let updates = {
            self.displayCollectionView.collectionViewLayout.invalidateLayout()
            self.displayCollectionView.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut], animations: updates)
        } else {
            UIView.performWithoutAnimation(updates)
        }
        if bounds.width > 0 {
            displayCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: animated)
        }
        if callDelegate {
            delegate?.nameView(self, didSelectAt: index, animated: animated)
        }
    }

    internal func reloadData() {
        displayCollectionView.reloadData()
        displayCollectionView.collectionViewLayout.invalidateLayout()
        if names.indices.contains(selection) {
            UIView.performWithoutAnimation {
                displayCollectionView.selectItem(at: IndexPath(item: selection, section: 0), animated: false, scrollPosition: [])
            }
        }
    }

    // MARK: - Private

    private func installUI() {
        addSubview(displayCollectionView)
        layer.mask = maskLayer
    }

    private func makeConstraints() {
        displayCollectionView.snp.makeConstraints { make in
            make.leading.trailing.centerY.equalToSuperview()
            make.height.equalTo(itemHeight)
        }
    }

    private func updateMask() {
        let width = max(bounds.width, 1)
        let leadingBegin = min(max(leadingGridientBeginOffset, 0), width / 2)
        let leadingEnd = min(max(leadingGridientEndOffset, leadingBegin), width / 2)
        let trailingBegin = min(max(trailingGridientBeginOffset, 0), width / 2)
        let trailingEnd = min(max(trailingGridientEndOffset, trailingBegin), width / 2)
        let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskLayer.frame = bounds
        maskLayer.startPoint = CGPoint(x: isRTL ? 1 : 0, y: 0.5)
        maskLayer.endPoint = CGPoint(x: isRTL ? 0 : 1, y: 0.5)
        maskLayer.locations = [0, leadingBegin / width, leadingEnd / width, 1 - trailingEnd / width, 1 - trailingBegin / width, 1].map { NSNumber(value: Double($0)) }
        CATransaction.commit()
    }

    private func configure(_ cell: TabMenuNameCell, at index: Int) {
        cell.configure(name: names[index], icon: icons.flatMap { $0.indices.contains(index) ? $0[index] : nil }, fontSize: fontSize, showsNewFeaturePoint: showNewFeaturePoints.map { $0.indices.contains(index) && $0[index] } ?? false, adjustmentPointEnabled: showAdjustmentPoints != nil, showsAdjustmentPoint: showAdjustmentPoints.map { $0.indices.contains(index) && $0[index] } ?? false)
    }

    private func updateVisibleCells() {
        for case let cell as TabMenuNameCell in displayCollectionView.visibleCells {
            guard let indexPath = displayCollectionView.indexPath(for: cell), names.indices.contains(indexPath.item) else { continue }
            configure(cell, at: indexPath.item)
        }
    }
}

// MARK: - UICollectionViewDataSource

extension TabMenuNameView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        names.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: TabMenuNameCell.reuseIdentifier, for: indexPath) as! TabMenuNameCell
        configure(cell, at: indexPath.item)
        return cell
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension TabMenuNameView: UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        var width = (names[indexPath.item] as NSString).size(withAttributes: [.font: font]).width
        if indexPath.item == selection {
            width += selectedHorizontalPadding
            if let icons, icons.indices.contains(indexPath.item) {
                width += 22
            }
        }
        return CGSize(width: ceil(width), height: itemHeight)
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        UIEdgeInsets(top: 0, left: max(16 + leadingGridientBeginOffset, leadingGridientEndOffset), bottom: 0, right: max(16 + trailingGridientBeginOffset, trailingGridientEndOffset))
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        delegate?.nameView(self, shouldSelectAt: indexPath.item) ?? true
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let changed = selection != indexPath.item
        setSelectedIndex(indexPath.item, callDelegate: changed, animated: true)
    }
}
