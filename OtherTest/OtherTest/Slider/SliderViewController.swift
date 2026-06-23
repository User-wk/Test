//
//  SliderViewController.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import UIKit
import SnapKit

final class SliderViewController: UIViewController {

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 28, weight: .bold)
        label.textColor = .label
        label.text = "Slider"
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "独立展示滑杆组件，便于单独调试和查看交互效果。"
        return label
    }()

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 28
        return view
    }()

    @available(iOS 26.0, *)
    private lazy var topSlider: CenteredNeutralSlider = {
        let slider = CenteredNeutralSlider()
        slider.minimumValue = 0
        slider.maximumValue = 1.0
        slider.startValue = 0
        slider.value = 0.25
        return slider
    }()

    @available(iOS 26.0, *)
    private lazy var bottomSlider: CenteredNeutralSlider = {
        let slider = CenteredNeutralSlider()
        slider.minimumValue = 0
        slider.maximumValue = 1.0
        slider.startValue = 0
        slider.value = 0.72
        return slider
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        InstallUI()
        makeConstraints()
    }

    private func InstallUI() {
        title = "Slider"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        [titleLabel, subtitleLabel, cardView].forEach(view.addSubview)

        if #available(iOS 26.0, *) {
            installSliderViews()
        } else {
            installFallbackView()
        }
    }

    private func makeConstraints() {
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.left.right.equalToSuperview().inset(24)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(24)
        }

        cardView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(24)
            make.left.right.equalToSuperview().inset(16)
        }
    }

    @available(iOS 26.0, *)
    private func installSliderViews() {
        [topSlider, bottomSlider].forEach(cardView.addSubview)

        topSlider.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(36)
            make.left.right.equalToSuperview().inset(20)
        }

        bottomSlider.snp.makeConstraints { make in
            make.top.equalTo(topSlider.snp.bottom).offset(56)
            make.left.right.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().offset(-36)
        }
    }

    private func installFallbackView() {
        let fallbackLabel = UILabel()
        fallbackLabel.font = .systemFont(ofSize: 15, weight: .medium)
        fallbackLabel.textColor = .secondaryLabel
        fallbackLabel.numberOfLines = 0
        fallbackLabel.textAlignment = .center
        fallbackLabel.text = "当前系统版本不支持 CenteredNeutralSlider。"
        cardView.addSubview(fallbackLabel)

        fallbackLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(24)
        }
    }
}
