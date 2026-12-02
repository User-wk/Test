//
//  FloatingSelectionViewController.swift
//  OtherTest
//
//  Created by User on 2026/10/10.
//

import UIKit
import SnapKit

public final class FloatingSelectionViewController: UIViewController {

    private let resolutionOptions = [
        (title: "1K", cost: 6),
        (title: "2K", cost: 8),
        (title: "4K", cost: 10)
    ]

    private var selectedIndex = 0

    private lazy var resolutionButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "1K"
        configuration.indicator = .popup
        // 同时设置标题和箭头的基础颜色为白色。
        configuration.baseForegroundColor = .white
        // 上下各留 6pt、左右各留 12pt，避免内容紧贴边框。
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        configuration.background.strokeColor = .white
        configuration.background.strokeWidth = 2
        configuration.background.cornerRadius = 14

        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            // 分辨率标题采用 20pt 半粗系统字体。
            attributes.font = UIFont.systemFont(ofSize: 20, weight: .semibold)
            return attributes
        }

        let button = UIButton(configuration: configuration)
        button.menu = makeResolutionMenu(selectedIndex: selectedIndex)
        // 单击直接打开菜单，不需要长按按钮。
        button.showsMenuAsPrimaryAction = true
        // 关闭自动复制选项标题和图片：主按钮只显示分辨率，不显示金币消耗量。
        button.changesSelectionAsPrimaryAction = false
        // 保持 1K、2K、4K 的声明顺序，不让系统根据弹出方向调整顺序。
        button.preferredMenuElementOrder = .fixed
        return button
    }()

    // MARK: - Life Cycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
    }

    // MARK: - Private

    private func installUI() {
        title = "分辨率菜单"
        view.backgroundColor = .systemGray
        navigationItem.largeTitleDisplayMode = .never
        view.addSubview(resolutionButton)
    }

    private func makeConstraints() {
        resolutionButton.snp.makeConstraints { make in
            make.centerY.equalTo(view.safeAreaLayoutGuide)
            make.leading.equalToSuperview().offset(20)
            make.width.greaterThanOrEqualTo(80)
            make.height.greaterThanOrEqualTo(44)
        }
    }

    private func makeResolutionMenu(selectedIndex: Int) -> UIMenu {
        let sections = resolutionOptions.enumerated().map { index, option in
            let action = UIAction(
                title: "\(option.title)    \(option.cost)",
                image: UIImage(named: "coin")?.withRenderingMode(.alwaysOriginal) ?? UIImage(systemName: "dollarsign.circle.fill")?.withTintColor(.systemYellow, renderingMode: .alwaysOriginal),
                state: index == selectedIndex ? .on : .off
            ) { [weak self] _ in
                guard let self else {
                    return
                }
                self.selectedIndex = index
                var configuration = self.resolutionButton.configuration
                configuration?.title = option.title
                self.resolutionButton.configuration = configuration
                // 重新生成选项状态，让再次打开菜单时勾选正确。
                self.resolutionButton.menu = self.makeResolutionMenu(selectedIndex: index)
            }
            // displayInline 将各组直接展开，由系统绘制组间分隔线。
            return UIMenu(options: .displayInline, children: [action])
        }
        return UIMenu(options: .singleSelection, children: sections)
    }
}
