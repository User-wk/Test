//
//  ColorPickerView.swift
//  OtherTest
//
//  Created by User on 2026/6/23.
//

import UIKit

extension UIColor {

    struct RGBAComponents {
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
        let alpha: CGFloat
    }

    struct HSBComponents {
        let hue: CGFloat
        let saturation: CGFloat
        let brightness: CGFloat
        let alpha: CGFloat
    }

    var rgbaComponents: RGBAComponents? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0

        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }

        return RGBAComponents(red: red, green: green, blue: blue, alpha: alpha)
    }

    var hsbComponents: HSBComponents? {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0

        guard getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return nil
        }

        return HSBComponents(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
    }

    var hexDisplayString: String {
        guard let rgbaComponents else {
            return "#000000"
        }

        let red = Int(round(rgbaComponents.red * 255))
        let green = Int(round(rgbaComponents.green * 255))
        let blue = Int(round(rgbaComponents.blue * 255))
        let alpha = Int(round(rgbaComponents.alpha * 255))

        if alpha < 255 {
            return String(format: "#%02X%02X%02X%02X", red, green, blue, alpha)
        }

        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    static func makeColor(from hexString: String) -> UIColor? {
        let cleaned = hexString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()

        guard cleaned.count == 6 || cleaned.count == 8,
              let value = UInt64(cleaned, radix: 16) else {
            return nil
        }

        if cleaned.count == 6 {
            let red = CGFloat((value & 0xFF0000) >> 16) / 255
            let green = CGFloat((value & 0x00FF00) >> 8) / 255
            let blue = CGFloat(value & 0x0000FF) / 255
            return UIColor(red: red, green: green, blue: blue, alpha: 1)
        }

        let red = CGFloat((value & 0xFF000000) >> 24) / 255
        let green = CGFloat((value & 0x00FF0000) >> 16) / 255
        let blue = CGFloat((value & 0x0000FF00) >> 8) / 255
        let alpha = CGFloat(value & 0x000000FF) / 255
        return UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

extension Comparable {

    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private final class PaletteIndicatorView: UIView {

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 14
        layer.borderWidth = 2
        layer.borderColor = UIColor.white.cgColor
        layer.shadowColor = UIColor.black.withAlphaComponent(0.18).cgColor
        layer.shadowOpacity = 1
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class SaturationBrightnessPaletteView: UIControl {

    var hue: CGFloat = 0.5 {
        didSet {
            updateBaseColor()
            updateIndicatorAppearance()
        }
    }

    var saturation: CGFloat = 0.5 {
        didSet {
            updateIndicatorPosition()
            updateIndicatorAppearance()
        }
    }

    var brightness: CGFloat = 0.5 {
        didSet {
            updateIndicatorPosition()
            updateIndicatorAppearance()
        }
    }

    var alphaValue: CGFloat = 1 {
        didSet {
            updateIndicatorAppearance()
        }
    }

    var onColorChange: ((UIColor) -> Void)?

    var interactionGestureRecognizer: UIGestureRecognizer {
        panGestureRecognizer
    }

    private let whiteOverlayLayer = CAGradientLayer()
    
    private let blackOverlayLayer = CAGradientLayer()
    
    private let indicatorView = PaletteIndicatorView()
    
    private lazy var panGestureRecognizer: UIPanGestureRecognizer = {
        let gestureRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePanGesture(_:)))
        gestureRecognizer.maximumNumberOfTouches = 1
        gestureRecognizer.cancelsTouchesInView = false
        return gestureRecognizer
    }()
    
    private lazy var tapGestureRecognizer: UITapGestureRecognizer = {
        let gestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTapGesture(_:)))
        return gestureRecognizer
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 24
        layer.masksToBounds = true

        whiteOverlayLayer.colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        whiteOverlayLayer.startPoint = CGPoint(x: 0, y: 0.5)
        whiteOverlayLayer.endPoint = CGPoint(x: 1, y: 0.5)

        blackOverlayLayer.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
        blackOverlayLayer.startPoint = CGPoint(x: 0.5, y: 0)
        blackOverlayLayer.endPoint = CGPoint(x: 0.5, y: 1)

        layer.addSublayer(whiteOverlayLayer)
        layer.addSublayer(blackOverlayLayer)
        addSubview(indicatorView)
        addGestureRecognizer(panGestureRecognizer)
        addGestureRecognizer(tapGestureRecognizer)

        updateBaseColor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        whiteOverlayLayer.frame = bounds
        blackOverlayLayer.frame = bounds
        updateIndicatorPosition()
    }

    func apply(color: UIColor) {
        guard let hsb = color.hsbComponents else { return }
        hue = hsb.hue
        saturation = hsb.saturation
        brightness = hsb.brightness
        alphaValue = hsb.alpha
    }

    private func updateSelection(at point: CGPoint) {
        let safeWidth = max(bounds.width, 1)
        let safeHeight = max(bounds.height, 1)

        saturation = (point.x / safeWidth).clamped(to: 0...1)
        brightness = (1 - point.y / safeHeight).clamped(to: 0...1)
        onColorChange?(selectedColor)
        sendActions(for: .valueChanged)
    }

    private var selectedColor: UIColor {
        UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alphaValue)
    }

    private func updateBaseColor() {
        backgroundColor = UIColor(hue: hue, saturation: 1, brightness: 1, alpha: 1)
    }

    private func updateIndicatorPosition() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let x = saturation * bounds.width
        let y = (1 - brightness) * bounds.height
        indicatorView.bounds = CGRect(x: 0, y: 0, width: 28, height: 28)
        indicatorView.center = CGPoint(x: x, y: y)
    }

    private func updateIndicatorAppearance() {
        indicatorView.backgroundColor = selectedColor
    }
    
    @objc
    private func handlePanGesture(_ gestureRecognizer: UIPanGestureRecognizer) {
        switch gestureRecognizer.state {
        case .began, .changed:
            updateSelection(at: gestureRecognizer.location(in: self))
        default:
            break
        }
    }

    @objc
    private func handleTapGesture(_ gestureRecognizer: UITapGestureRecognizer) {
        updateSelection(at: gestureRecognizer.location(in: self))
    }
}

final class HueSliderView: UIControl {

    private static let maximumHueValue: CGFloat = 1 - 0.0001

    var hue: CGFloat = 0.5 {
        didSet {
            hue = hue.clamped(to: 0...Self.maximumHueValue)
            updateIndicatorPosition()
            if !isApplyingColorProgrammatically {
                onHueChange?(hue)
            }
        }
    }

    var onHueChange: ((CGFloat) -> Void)?

    var horizontalInteractionGestureRecognizer: UIGestureRecognizer {
        panGestureRecognizer
    }

    private let gradientLayer = CAGradientLayer()
    
    private let indicatorView = UIView()
    
    private var isApplyingColorProgrammatically = false
    
    private lazy var panGestureRecognizer: UIPanGestureRecognizer = {
        let gestureRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePanGesture(_:)))
        gestureRecognizer.maximumNumberOfTouches = 1
        gestureRecognizer.cancelsTouchesInView = false
        return gestureRecognizer
    }()
    
    private lazy var tapGestureRecognizer: UITapGestureRecognizer = {
        let gestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTapGesture(_:)))
        return gestureRecognizer
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)

        layer.cornerRadius = 14
        layer.masksToBounds = true

        gradientLayer.colors = stride(from: 0.0, to: 1.0, by: 0.1).map {
            UIColor(hue: CGFloat($0), saturation: 1, brightness: 1, alpha: 1).cgColor
        }
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.addSublayer(gradientLayer)

        indicatorView.backgroundColor = .white
        indicatorView.layer.cornerRadius = 12
        indicatorView.layer.borderWidth = 1.5
        indicatorView.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        indicatorView.layer.shadowColor = UIColor.black.withAlphaComponent(0.22).cgColor
        indicatorView.layer.shadowOpacity = 1
        indicatorView.layer.shadowRadius = 4
        indicatorView.layer.shadowOffset = CGSize(width: 0, height: 1)
        indicatorView.isUserInteractionEnabled = false
        addSubview(indicatorView)
        
        addGestureRecognizer(panGestureRecognizer)
        addGestureRecognizer(tapGestureRecognizer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        updateIndicatorPosition()
    }

    func apply(color: UIColor) {
        guard let hsb = color.hsbComponents else { return }
        isApplyingColorProgrammatically = true
        hue = hsb.hue
        isApplyingColorProgrammatically = false
    }

    private func updateSelection(at point: CGPoint) {
        let safeWidth = max(bounds.width, 1)
        hue = (point.x / safeWidth).clamped(to: 0...Self.maximumHueValue)
        sendActions(for: .valueChanged)
    }

    @objc private func handlePanGesture(_ gestureRecognizer: UIPanGestureRecognizer) {
        switch gestureRecognizer.state {
        case .began, .changed:
            updateSelection(at: gestureRecognizer.location(in: self))
        default:
            break
        }
    }

    @objc private func handleTapGesture(_ gestureRecognizer: UITapGestureRecognizer) {
        updateSelection(at: gestureRecognizer.location(in: self))
    }

    private func updateIndicatorPosition() {
        guard bounds.width > 0 else { return }
        indicatorView.bounds = CGRect(x: 0, y: 0, width: 24, height: max(bounds.height - 6, 20))
        indicatorView.center = CGPoint(x: hue * bounds.width, y: bounds.midY)
    }
}
