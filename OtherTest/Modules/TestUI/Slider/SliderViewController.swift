//
//  SliderViewController.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import UIKit
import SnapKit

public final class SliderViewController: UIViewController, GearRingViewDelegate {
    private let topSliderTickCount = 5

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
    private lazy var topLevelIconView: GearRingView = {
       let topLevelIconView = GearRingView()
        topLevelIconView.segmentCount = 4
        topLevelIconView.delegate = self
        return topLevelIconView
    }()
    
    private lazy var leftLabel: UILabel = {
        let leftLabel = UILabel()
        leftLabel.text = "左边内容"
        leftLabel.textAlignment = .left
        return leftLabel
    }()
    
    private lazy var centerLabel: UILabel = {
        let centerLabel = UILabel()
        centerLabel.text = "中间内容"
        centerLabel.textAlignment = .center
        return centerLabel
    }()
    
    private lazy var rightLabel: UILabel = {
        let rightLabel = UILabel()
        rightLabel.text = "右边内容"
        rightLabel.textAlignment = .right
        return rightLabel
    }()
    
    
    private lazy var stackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually // 平分容器宽度
        stackView.alignment = .center        // 垂直居中
        return stackView
    }()

    @available(iOS 26.0, *)
    private lazy var interactionModeControl: UISegmentedControl = {
        let control = UISegmentedControl(items: ["按段点击", "按次循环"])
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(handleInteractionModeChanged(_:)), for: .valueChanged)
        return control
    }()

    @available(iOS 26.0, *)
    private lazy var topSlider: MySlider = {
        let slider = MySlider()
        slider.minimumValue = 0
        slider.maximumValue = 1.0
        slider.startValue = 0
        slider.value = 0.25
        return slider
    }()

    private let topSliderTickLabelsContainer = UIView()

    @available(iOS 26.0, *)
    private lazy var bottomSlider: MySlider = {
        let slider = MySlider()
        slider.minimumValue = -1
        slider.maximumValue = 1.0
        slider.startValue = 0
        return slider
    }()

    public override func viewDidLoad() {
        super.viewDidLoad()
        InstallUI()
        makeConstraints()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
    }

    private func InstallUI() {
        title = "Slider"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        [titleLabel, subtitleLabel, cardView].forEach(view.addSubview)
        topSliderTickLabelsContainer.addSubview(stackView)

        installSliderViews()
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

    private func installSliderViews() {
        [topLevelIconView, interactionModeControl, topSlider, topSliderTickLabelsContainer, bottomSlider].forEach(cardView.addSubview)
        [leftLabel, centerLabel, rightLabel].forEach(stackView.addArrangedSubview)
        

        topLevelIconView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(28)
            make.centerX.equalToSuperview()
            make.size.equalTo(CGSize(width: 68, height: 68))
        }

        interactionModeControl.snp.makeConstraints { make in
            make.top.equalTo(topLevelIconView.snp.bottom).offset(24)
            make.left.right.equalToSuperview().inset(20)
        }

        topSlider.snp.makeConstraints { make in
            make.top.equalTo(interactionModeControl.snp.bottom).offset(32)
            make.left.right.equalToSuperview().inset(20)
        }

        topSliderTickLabelsContainer.snp.makeConstraints { make in
            make.top.equalTo(topSlider.snp.bottom).offset(8)
            make.left.right.equalTo(topSlider)
            make.height.equalTo(18)
        }
        
        stackView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: -10, left: 0, bottom: -10, right: 0))
        }

        bottomSlider.snp.makeConstraints { make in
            make.top.equalTo(topSliderTickLabelsContainer.snp.bottom).offset(32)
            make.left.right.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().offset(-36)
        }
        topLevelIconView.level = 0
    }

    @objc private func handleInteractionModeChanged(_ sender: UISegmentedControl) {
        topLevelIconView.interactionMode = sender.selectedSegmentIndex == 0 ? .tapSegment : .tapCountCycle
    }
    
    func gearRingView(_ view: GearRingView, didChange outputValue: GearRingView.OutputValue) {
        switch outputValue {
        case let .toggle(isOn):
            print("\(isOn)")
        case let .percentage(strength):
            print("\(strength)")
        }
    }

    
}
