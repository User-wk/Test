//
//  TabContainerViewController.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import SnapKit
import UIKit

@MainActor
protocol TabContainerViewControllerDelegate: AnyObject {
    func menuNeedUpdateContentHeight(_ menu: TabContainerViewController)
    func tabContainerViewControllerDidBeginAdjusting(_ controller: TabContainerViewController)
    func tabContainerViewController(_ controller: TabContainerViewController, didSetting settings: AudioVideoEditingSettings)
    func tabContainerViewControllerDidChangeEditingState(_ controller: TabContainerViewController)
}

final class TabContainerViewController: UIViewController {

    private struct Tool {
        let title: String
        let image: UIImage?
        let viewControllerType: SubContainerViewController.Type
    }

    internal weak var delegate: TabContainerViewControllerDelegate?

    private let editor: AudioVideoEditor

    internal var isEditingTool: Bool {
        currentMenu != nil
    }

    internal var contentHeight: CGFloat {
        currentMenu?.contentHeight ?? (collectionViewHeight + collectionViewVerticalInset * 2)
    }

    private let tools: [Tool] = [
        // VideoPrecutViewController.self 表示存储的是“类型本身”
        Tool(title: "Precut", image: UIImage(named: "icon_video_precut"), viewControllerType: VideoPrecutViewController.self),
        Tool(title: "Canvas", image: UIImage(named: "icon_video_canvas"), viewControllerType: VideoCanvasViewController.self)
    ]

    private var currentMenu: SubContainerViewController?
    
    private let collectionViewHeight: CGFloat = 88
    private let collectionViewVerticalInset: CGFloat = 6
    
    private lazy var collectionView: UICollectionView = {
        let layout = MiddleLeftAlignFlowLayout()
        layout.itemSize = AudioVideoAppearance.collectionCellSize
        layout.minimumLineSpacing = AudioVideoAppearance.collectionCellMinimumLineSpacing
        layout.sectionInset = AudioVideoAppearance.collectionViewSectionCommonInset
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.showsHorizontalScrollIndicator = false
        view.alwaysBounceHorizontal = true
        view.dataSource = self
        view.delegate = self
        view.register(AudioVideoItemCell.self, forCellWithReuseIdentifier: AudioVideoItemCell.reuseIdentifier)
        return view
    }()

    // MARK: - Life Cycle

    internal init(editor: AudioVideoEditor) {
        self.editor = editor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Overrides

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.darkGray
        view.addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.leading.trailing.centerY.equalToSuperview()
            make.height.equalTo(collectionViewHeight)
        }
    }

    // MARK: - Public

    internal func scaleCanvasContent(by factor: CGFloat) {
        (currentMenu as? VideoCanvasViewController)?.scaleContent(by: factor)
    }

    internal func moveCanvasContent(by offset: CGPoint) {
        (currentMenu as? VideoCanvasViewController)?.moveContent(by: offset)
    }

    internal func updateClipSelection() {
        currentMenu?.updateSelection(settings: editor.settings)
    }

    // MARK: - Private

    private func showSubMenu(_ tool: Tool) {
        guard currentMenu == nil else { return }
        let controller = tool.viewControllerType.init(settings: editor.settings)
        controller.delegate = self
        currentMenu = controller
        addChild(controller)
        view.addSubview(controller.view)
        
        controller.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        controller.didMove(toParent: self)
        
        collectionView.isHidden = true
        delegate?.tabContainerViewControllerDidChangeEditingState(self)
        delegate?.menuNeedUpdateContentHeight(self)
    }

    private func dismissSubMenu() {
        guard let controller = currentMenu else { return }
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        currentMenu = nil
        collectionView.isHidden = false
        delegate?.tabContainerViewControllerDidChangeEditingState(self)
        delegate?.menuNeedUpdateContentHeight(self)
    }
}

// MARK: - SubContainerViewControllerDelegate
extension TabContainerViewController: SubContainerViewControllerDelegate {

    func subContainerViewControllerDidBeginAdjusting(_ controller: SubContainerViewController) {
        guard controller === currentMenu else { return }
        delegate?.tabContainerViewControllerDidBeginAdjusting(self)
    }

    func menuNeedUpdateContentHeight(_ menu: SubContainerViewController) {
        guard menu === currentMenu else { return }
        delegate?.menuNeedUpdateContentHeight(self)
    }

    func subContainerViewController(_ controller: SubContainerViewController, didSetting settings: AudioVideoEditingSettings) {
        guard controller === currentMenu else { return }
        editor.updateSettings(settings)
        delegate?.tabContainerViewController(self, didSetting: editor.settings)
    }

    func subContainerViewController(_ controller: SubContainerViewController, didFinishWith settings: AudioVideoEditingSettings, isConfirmed: Bool) {
        guard controller === currentMenu else { return }
        // 确认和取消都提交菜单返回的最终设置，取消时菜单已恢复初始值。
        editor.updateSettings(settings)
        delegate?.tabContainerViewController(self, didSetting: editor.settings)
        dismissSubMenu()
    }
}

// MARK: - UICollectionViewDataSource
extension TabContainerViewController: UICollectionViewDataSource,UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        tools.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AudioVideoItemCell.reuseIdentifier, for: indexPath) as! AudioVideoItemCell
        let tool = tools[indexPath.item]
        cell.configure(title: tool.title, image: tool.image)
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        showSubMenu(tools[indexPath.item])
    }
}
