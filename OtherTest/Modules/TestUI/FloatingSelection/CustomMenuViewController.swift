//
//  CustomMenuViewController.swift
//  OtherTest
//
//  Created by User on 2026/10/10.
//

import UIKit
import SnapKit

public final class CustomMenuViewController: UIViewController {

    // MARK: - Properties

    private lazy var resolutionButton: PopoverMenuButton = {
        let button = PopoverMenuButton(frame: .zero)
        var configuration = button.configuration
        configuration?.baseForegroundColor = .white
        configuration?.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        configuration?.background.strokeColor = .white
        configuration?.background.strokeWidth = 2
        configuration?.background.cornerRadius = 14
        configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.systemFont(ofSize: 20, weight: .semibold)
            return attributes
        }
        button.configuration = configuration

        let coinImage = UIImage(named: "coin")?.withRenderingMode(.alwaysOriginal) ?? UIImage(systemName: "dollarsign.circle.fill")?.withTintColor(.systemYellow, renderingMode: .alwaysOriginal)
        button.configure(items: [
            .init(title: "1K", image: coinImage, trailingText: "6"),
            .init(title: "2K", image: coinImage, trailingText: "8"),
            .init(title: "4K", image: coinImage, trailingText: "10")
        ])
        button.addTarget(self, action: #selector(showMenuAction), for: .touchUpInside)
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
        title = "可调宽度菜单"
        view.backgroundColor = .systemGray
        navigationItem.largeTitleDisplayMode = .never
        view.addSubview(resolutionButton)
    }

    private func makeConstraints() {
        resolutionButton.snp.makeConstraints { make in
            // 与保留的原生 Demo 保持相同的按钮位置与最小触控尺寸。
            make.centerY.equalTo(view.safeAreaLayoutGuide)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.width.greaterThanOrEqualTo(80)
            make.height.greaterThanOrEqualTo(44)
        }
    }

    // MARK: - Action

    @objc
    private func showMenuAction() {
        resolutionButton.presentMenu(from: self)
    }
}
