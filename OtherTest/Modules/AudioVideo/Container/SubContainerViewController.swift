//
//  SubContainerViewController.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import UIKit

@MainActor
protocol SubContainerViewControllerDelegate: AnyObject {
    func menuNeedUpdateContentHeight(_ menu: SubContainerViewController)
    func subContainerViewControllerDidBeginAdjusting(_ controller: SubContainerViewController)
    func subContainerViewController(_ controller: SubContainerViewController, didSetting settings: AudioVideoEditingSettings)
    func subContainerViewController(_ controller: SubContainerViewController, didFinishWith settings: AudioVideoEditingSettings, isConfirmed: Bool)
}

class SubContainerViewController: UIViewController {

    internal weak var delegate: SubContainerViewControllerDelegate?

    // 子类提供完整面板高度，包括自行实现的操作栏。
    internal var contentHeight: CGFloat {
        120
    }

    internal func updateSelection(settings: AudioVideoEditingSettings) {}

    required init(settings: AudioVideoEditingSettings) {
        super.init(nibName: nil, bundle: nil)
        self.view.backgroundColor = UIColor.darkGray
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
