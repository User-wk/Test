//
//  ColorPickerViewController.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import UIKit
import SnapKit

public class ColorPickerViewController: UIViewController, UITextFieldDelegate {

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 28, weight: .bold)
        label.textColor = .label
        label.text = "画笔调色盘"
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "支持颜色板、颜色条，以及手动输入 HEX 颜色。"
        return label
    }()

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 28
        return view
    }()

    private let previewContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = .systemBackground
        view.layer.cornerRadius = 18
        return view
    }()

    private let colorPreviewView: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 28
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.black.withAlphaComponent(0.06).cgColor
        return view
    }()

    private let hexValueLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedSystemFont(ofSize: 20, weight: .semibold)
        label.textColor = .label
        return label
    }()

    private let rgbaValueLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 2
        return label
    }()

    private let paletteView = SaturationBrightnessPaletteView()
    private let hueSliderView = HueSliderView()

    private let manualTitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .secondaryLabel
        label.text = "手动输入"
        return label
    }()

    private let hexTextField: UITextField = {
        let textField = UITextField()
        textField.backgroundColor = .systemBackground
        textField.textColor = .label
        textField.font = .monospacedSystemFont(ofSize: 17, weight: .medium)
        textField.layer.cornerRadius = 14
        textField.layer.borderWidth = 1
        textField.layer.borderColor = UIColor.separator.cgColor
        textField.autocapitalizationType = .allCharacters
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.clearButtonMode = .whileEditing
        textField.returnKeyType = .done
        textField.placeholder = "#FF9500 / #FF9500CC"
        textField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        textField.leftViewMode = .always
        return textField
    }()

    private let applyButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("应用", for: .normal)
        button.setTitleColor(.systemBackground, for: .normal)
        button.backgroundColor = .label
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.layer.cornerRadius = 16
        return button
    }()

    private let helperLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12, weight: .regular)
        label.textColor = .tertiaryLabel
        label.numberOfLines = 0
        label.text = "输入 6 位或 8 位 HEX。8 位格式末尾两位表示透明度。"
        return label
    }()

    private var selectedColor: UIColor = UIColor(hue: 0.5, saturation: 0.5, brightness: 0.5, alpha: 1) {
        didSet {
            syncUI(with: selectedColor)
        }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        InstallUI()
        makeConstraints()
        bindActions()
        configureGesturePriority()
        selectedColor = UIColor(hue: 0.5, saturation: 0.5, brightness: 0.5, alpha: 1)
    }

    private func InstallUI() {
        title = "Color Picker"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        [titleLabel, subtitleLabel, cardView].forEach(view.addSubview)
        [previewContainerView, paletteView, hueSliderView, manualTitleLabel, hexTextField, applyButton, helperLabel].forEach(cardView.addSubview)
        [colorPreviewView, hexValueLabel, rgbaValueLabel].forEach(previewContainerView.addSubview)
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
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
        }

        previewContainerView.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview().inset(18)
        }

        colorPreviewView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(18)
            make.centerY.equalToSuperview()
            make.size.equalTo(CGSize(width: 56, height: 56))
            make.top.equalToSuperview().offset(18)
            make.bottom.equalToSuperview().offset(-18)
        }

        hexValueLabel.snp.makeConstraints { make in
            make.top.equalTo(colorPreviewView.snp.top).offset(2)
            make.left.equalTo(colorPreviewView.snp.right).offset(16)
            make.right.equalToSuperview().offset(-18)
        }

        rgbaValueLabel.snp.makeConstraints { make in
            make.left.equalTo(hexValueLabel)
            make.right.equalToSuperview().offset(-18)
            make.bottom.equalTo(colorPreviewView.snp.bottom).offset(-1)
        }

        paletteView.snp.makeConstraints { make in
            make.top.equalTo(previewContainerView.snp.bottom).offset(18)
            make.left.right.equalToSuperview().inset(18)
            make.height.equalTo(paletteView.snp.width)
        }

        hueSliderView.snp.makeConstraints { make in
            make.top.equalTo(paletteView.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(18)
            make.height.equalTo(28)
        }

        manualTitleLabel.snp.makeConstraints { make in
            make.top.equalTo(hueSliderView.snp.bottom).offset(22)
            make.left.right.equalToSuperview().inset(18)
        }

        hexTextField.snp.makeConstraints { make in
            make.top.equalTo(manualTitleLabel.snp.bottom).offset(10)
            make.left.equalToSuperview().offset(18)
            make.height.equalTo(52)
        }

        applyButton.snp.makeConstraints { make in
            make.left.equalTo(hexTextField.snp.right).offset(12)
            make.right.equalToSuperview().offset(-18)
            make.centerY.equalTo(hexTextField)
            make.width.equalTo(88)
            make.height.equalTo(52)
        }

        helperLabel.snp.makeConstraints { make in
            make.top.equalTo(hexTextField.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(18)
            make.bottom.equalToSuperview().offset(-10)
        }
    }

    private func bindActions() {
        paletteView.onColorChange = { [weak self] color in
            self?.selectedColor = color
        }

        hueSliderView.onHueChange = { [weak self] hue in
            guard let self else { return }
            let alpha = self.selectedColor.rgbaComponents?.alpha ?? 1
            let saturation = self.paletteView.saturation
            let brightness = self.paletteView.brightness
            self.selectedColor = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
        }

        hexTextField.delegate = self
        applyButton.addTarget(self, action: #selector(applyHexColor), for: .touchUpInside)
        hexTextField.addTarget(self, action: #selector(handleTextChanged), for: .editingChanged)
    }

    private func configureGesturePriority() {
        navigationController?.interactivePopGestureRecognizer?.require(toFail: paletteView.interactionGestureRecognizer)
        navigationController?.interactivePopGestureRecognizer?.require(toFail: hueSliderView.horizontalInteractionGestureRecognizer)
    }

    private func syncUI(with color: UIColor) {
        colorPreviewView.backgroundColor = color
        hexValueLabel.text = color.hexDisplayString
        hexTextField.text = color.hexDisplayString

        if let rgba = color.rgbaComponents {
            rgbaValueLabel.text = String(
                format: "R:%3d  G:%3d  B:%3d\nA:%3d%%",
                Int(round(rgba.red * 255)),
                Int(round(rgba.green * 255)),
                Int(round(rgba.blue * 255)),
                Int(round(rgba.alpha * 100))
            )
        }

        paletteView.apply(color: color)
        hueSliderView.apply(color: color)
    }

    @objc private func applyHexColor() {
        view.endEditing(true)
        applyManualColorIfPossible(animated: true)
    }

    @objc private func handleTextChanged() {
        let rawText = hexTextField.text ?? ""
        let cleanedCount = rawText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .count

        hexTextField.layer.borderColor = (cleanedCount == 0 || cleanedCount == 6 || cleanedCount == 8)
            ? UIColor.separator.cgColor
            : UIColor.systemOrange.cgColor
    }

    private func applyManualColorIfPossible(animated: Bool) {
        guard let text = hexTextField.text,
              let color = UIColor.makeColor(from: text) else {
            hexTextField.layer.borderColor = UIColor.systemRed.cgColor
            if animated {
                shake(view: hexTextField)
            }
            return
        }

        hexTextField.layer.borderColor = UIColor.separator.cgColor
        selectedColor = color
    }

    private func shake(view: UIView) {
        let animation = CABasicAnimation(keyPath: "position.x")
        animation.duration = 0.05
        animation.repeatCount = 3
        animation.autoreverses = true
        animation.fromValue = view.center.x - 6
        animation.toValue = view.center.x + 6
        view.layer.add(animation, forKey: "shake")
    }

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        applyManualColorIfPossible(animated: false)
        textField.resignFirstResponder()
        return true
    }
}
