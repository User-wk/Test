//
//  MiddleLeftAlignFlowLayout.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import UIKit

final class MiddleLeftAlignFlowLayout: UICollectionViewFlowLayout {

    override init() {
        super.init()
        scrollDirection = .horizontal
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func prepare() {
        super.prepare()
        guard let collectionView else { return }
        let contentSize = collectionViewContentSize
        let offset: CGFloat
        let insets: UIEdgeInsets
        if scrollDirection == .horizontal {
            offset = max((collectionView.bounds.width - contentSize.width) / 2, 0)
            insets = UIEdgeInsets(top: 0, left: offset, bottom: 0, right: 0)
        } else {
            offset = max((collectionView.bounds.height - contentSize.height) / 2, 0)
            insets = UIEdgeInsets(top: offset, left: 0, bottom: 0, right: 0)
        }
        if collectionView.contentInset != insets {
            collectionView.contentInset = insets
        }
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let collectionView else { return false }
        return collectionView.bounds.size != newBounds.size
    }
}
