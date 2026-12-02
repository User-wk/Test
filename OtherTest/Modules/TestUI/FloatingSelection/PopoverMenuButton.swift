//
//  PopoverMenuButton.swift
//  OtherTest
//
//  Created by User on 2026/10/10.
//

import UIKit
import SnapKit

public final class PopoverMenuButton: UIButton {

    public struct Item {

        public let title: String

        public let image: UIImage?

        public let trailingText: String

        public init(title: String, image: UIImage? = nil, trailingText: String = "") {
            self.title = title
            self.image = image
            self.trailingText = trailingText
        }
    }

    public private(set) var selectedIndex = 0

    private var items: [Item] = []
    
    public var onSelectionChanged: ((Int, Item) -> Void)?

    // MARK: - Life Cycle

    public override init(frame: CGRect) {
        super.init(frame: frame)
        var configuration = UIButton.Configuration.plain()
        configuration.indicator = .popup
        self.configuration = configuration
        isEnabled = false
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public

    public func configure(items: [Item], selectedIndex: Int = 0) {
        self.items = items
        self.selectedIndex = items.indices.contains(selectedIndex) ? selectedIndex : 0
        isEnabled = !items.isEmpty
        updateSelection()
    }

    public func presentMenu(from presenter: UIViewController) {
        guard !items.isEmpty, window != nil, presenter.presentedViewController == nil else {
            return
        }
        let menu = PopoverMenuContentViewController(items: items, selectedIndex: selectedIndex, sourceView: self)
        menu.delegate = self
        presenter.present(menu, animated: false)
    }

    private func updateSelection() {
        var configuration = configuration
        configuration?.title = items.indices.contains(selectedIndex) ? items[selectedIndex].title : nil
        self.configuration = configuration
    }
}

extension PopoverMenuButton: PopoverMenuContentViewControllerDelegate {

    fileprivate func popoverMenuContentViewController(_ menu: PopoverMenuContentViewController, didSelectItemAt index: Int) {
        guard items.indices.contains(index) else {
            return
        }
        selectedIndex = index
        UIView.performWithoutAnimation {
            updateSelection()
            layoutIfNeeded()
        }
        onSelectionChanged?(index, items[index])
    }

    fileprivate func popoverMenuContentViewController(_ menu: PopoverMenuContentViewController, willAnimateExpansion expanding: Bool) {
        isUserInteractionEnabled = !expanding
        UIView.animate(
            withDuration: 0.15,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseInOut],
            animations: { [weak self] in
                self?.alpha = expanding ? 0 : 1
            }
        )
    }

    fileprivate func popoverMenuContentViewControllerDidDismiss(_ menu: PopoverMenuContentViewController) {
        self.isHidden = false
        self.alpha = 1
        self.isUserInteractionEnabled = true
    }
}


private protocol PopoverMenuContentViewControllerDelegate: AnyObject {

    func popoverMenuContentViewController(_ menu: PopoverMenuContentViewController, didSelectItemAt index: Int)

    func popoverMenuContentViewController(_ menu: PopoverMenuContentViewController, willAnimateExpansion expanding: Bool)

    func popoverMenuContentViewControllerDidDismiss(_ menu: PopoverMenuContentViewController)
}

private final class PopoverMenuContentViewController: UIViewController {

    weak var delegate: PopoverMenuContentViewControllerDelegate?

    private let items: [PopoverMenuButton.Item]
    
    private var selectedIndex: Int
    
    private let rowHeight: CGFloat = 52

    private var pendingDismissalAnimation: Bool?

    private var isClosing = false
    
    private weak var sourceView: UIView?

    private lazy var outsideControl: UIControl = {
        let control = UIControl()
        control.addTarget(self, action: #selector(dismissAction), for: .touchUpInside)
        return control
    }()

    private lazy var menuView: UIVisualEffectView = {
        let effect = UIGlassEffect(style: .clear)
        let view = UIVisualEffectView(effect: effect)
        view.cornerConfiguration = .uniformCorners(radius: .fixed(14))
        view.contentView.layer.cornerRadius = 14
        view.contentView.clipsToBounds = true
        return view
    }()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.backgroundColor = .clear
        tableView.rowHeight = rowHeight
        tableView.alwaysBounceVertical = false
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PopoverMenuCell.self, forCellReuseIdentifier: PopoverMenuCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - Life Cycle

    init(items: [PopoverMenuButton.Item], selectedIndex: Int, sourceView: UIView) {
        self.items = items
        self.selectedIndex = selectedIndex
        self.sourceView = sourceView
        let sizingCell = PopoverMenuCell(style: .default, reuseIdentifier: nil)
        
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        let width = items.map { sizingCell.fittingWidth(for: $0) }.max() ?? 0
        preferredContentSize = CGSize(width: width, height: rowHeight * CGFloat(items.count))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let pendingDismissalAnimation {
            self.pendingDismissalAnimation = nil
            dismissMenu(animated: pendingDismissalAnimation)
        } else if menuView.alpha == 0 && !isClosing {
            view.layoutIfNeeded()
            menuView.transform = collapsedTransform()
            animateMenu(expanding: true) { [weak self] in
                guard let self, !self.isClosing else {
                    return
                }
                self.tableView.isUserInteractionEnabled = true
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let frame = menuFrame()
        // 比较未变换的尺寸和中心点，避免动画缩放触发重复布局。
        guard menuView.bounds.size != frame.size || menuView.center != CGPoint(x: frame.midX, y: frame.midY) else {
            return
        }
        menuView.snp.updateConstraints { make in
            make.leading.equalToSuperview().offset(frame.minX)
            make.top.equalToSuperview().offset(frame.minY)
            make.width.equalTo(frame.width)
            make.height.equalTo(frame.height)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed || presentingViewController == nil else {
            return
        }
        self.delegate?.popoverMenuContentViewControllerDidDismiss(self)
    }

    // MARK: - Public

    func dismissMenu(animated: Bool) {
        // 展开期间的数据刷新或页面退出延后至转场结束，避免重叠转场。
        if isBeingPresented {
            pendingDismissalAnimation = animated
            return
        }
        guard !isClosing, !isBeingDismissed else { return }
        isClosing = true
        menuView.isUserInteractionEnabled = false
        if animated {
            animateMenu(expanding: false) { [weak self] in
                self?.dismiss(animated: false)
            }
        } else {
            dismiss(animated: false)
        }
    }
    
    // MARK: - Private

    private func installUI() {
        view.backgroundColor = .clear
        menuView.alpha = 0
        // 等展开和按钮淡出完成后再允许选择，避免快速点击时更新可见标题。
        tableView.isUserInteractionEnabled = false
        [outsideControl, menuView].forEach(view.addSubview)
        menuView.contentView.addSubview(tableView)
    }

    private func makeConstraints() {
        outsideControl.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        let frame = menuFrame()
        menuView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(frame.minX)
            make.top.equalToSuperview().offset(frame.minY)
            make.width.equalTo(frame.width)
            make.height.equalTo(frame.height)
        }
        
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    // 计算菜单最终的位置和尺寸
    private func menuFrame() -> CGRect {
        let safeFrame = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 12, dy: 12)
        // 获取入口在当前页面中的位置
        let sourceFrame = sourceView?.convert(sourceView?.bounds ?? .zero, to: view) ?? CGRect(x: safeFrame.midX, y: safeFrame.midY, width: 0, height: 0)
        let width = min(preferredContentSize.width, max(safeFrame.width, 1))
        let height = min(preferredContentSize.height, max(safeFrame.height, 1))
        // 底部对齐入口，优先向上展开；靠近屏幕边缘时限制在安全区内。
        return CGRect(
            x: min(max(sourceFrame.minX, safeFrame.minX), safeFrame.maxX - width),
            y: min(max(sourceFrame.maxY - height, safeFrame.minY), safeFrame.maxY - height),
            width: width,
            height: height
        )
    }

    private func collapsedTransform() -> CGAffineTransform {
        guard !UIAccessibility.isReduceMotionEnabled, let sourceView else {
            return .identity
        }
        let sourceFrame = sourceView.convert(sourceView.bounds, to: view)
        return CGAffineTransform(
            a: max(sourceFrame.width, 1) / max(menuView.bounds.width, 1),
            b: 0,
            c: 0,
            d: max(sourceFrame.height, 1) / max(menuView.bounds.height, 1),
            tx: sourceFrame.midX - menuView.center.x,
            ty: sourceFrame.midY - menuView.center.y
        )
    }

    private func animateMenu(expanding: Bool, completion: (() -> Void)? = nil) {
        let transform: CGAffineTransform = expanding ? .identity : collapsedTransform()
        delegate?.popoverMenuContentViewController(self, willAnimateExpansion: expanding)
        // 统一处理两种方向，并允许收起从当前动画进度继续。
        UIView.animate(
            withDuration: expanding ? 0.20 : 0.18,
            delay: 0,
            usingSpringWithDamping: expanding ? 0.70 : 0.90,
            initialSpringVelocity: 0,
            options: [.beginFromCurrentState],
            animations: {
                self.menuView.alpha = expanding ? 1 : 0
                self.menuView.transform = transform
            },
            completion: { _ in
                completion?()
            }
        )
    }

    @objc
    private func dismissAction() {
        dismissMenu(animated: true)
    }
}

// MARK: - UITableViewDelegate

extension PopoverMenuContentViewController: UITableViewDelegate, UITableViewDataSource {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: PopoverMenuCell.reuseIdentifier, for: indexPath) as? PopoverMenuCell else {
            return UITableViewCell()
        }
        cell.configure(item: items[indexPath.row], isChecked: indexPath.row == selectedIndex)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard !isClosing, !isBeingPresented, !isBeingDismissed, items.indices.contains(indexPath.row) else {
            return
        }
        selectedIndex = indexPath.row
        tableView.deselectRow(at: indexPath, animated: false)
        for case let cell as PopoverMenuCell in tableView.visibleCells {
            if let cellIndexPath = tableView.indexPath(for: cell) {
                cell.setChecked(cellIndexPath.row == selectedIndex)
            }
        }
        delegate?.popoverMenuContentViewController(self, didSelectItemAt: selectedIndex)
        dismissMenu(animated: true)
    }

}
