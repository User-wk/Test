//
//  SubContainerViewController.swift
//  AudioVideo
//
//  Created by user on 2026/12/07.

import UIKit

struct AudioVideoEditingSettings {

    static let speedSliderRange: ClosedRange<Float> = -5...10

    private static let minimumPlaybackSpeed: Float = 0.2

    var volume: Float = 1
    var volumeBeforeMuting: Float = 1

    var speed: Float = 1
    // 滑杆的 -5...1 对应 0.2...1 倍慢放，1...10 直接表示播放倍率。
    var speedSliderValue: Float {
        get {
            if speed >= 1 {
                return min(speed, Self.speedSliderRange.upperBound)
            }
            let fraction = (max(speed, Self.minimumPlaybackSpeed) - Self.minimumPlaybackSpeed) / (1 - Self.minimumPlaybackSpeed)
            return Self.speedSliderRange.lowerBound + fraction * (1 - Self.speedSliderRange.lowerBound)
        }
        set {
            let value = min(max(newValue, Self.speedSliderRange.lowerBound), Self.speedSliderRange.upperBound)
            if value >= 1 {
                speed = value
            } else {
                let fraction = (value - Self.speedSliderRange.lowerBound) / (1 - Self.speedSliderRange.lowerBound)
                speed = Self.minimumPlaybackSpeed + fraction * (1 - Self.minimumPlaybackSpeed)
            }
        }
    }

    // MARK: - Public
    
    mutating func updateVolume(_ value: Float) {
        if volume > 0 {
            volumeBeforeMuting = volume
        }
        volume = value
        if volume > 0 {
            volumeBeforeMuting = volume
        }
    }

    mutating func toggleMute() {
        updateVolume(volume > 0 ? 0 : volumeBeforeMuting)
    }
}

@MainActor
protocol SubContainerViewControllerDelegate: AnyObject {
    func menuNeedUpdateContentHeight(_ menu: SubContainerViewController)
    func subContainerViewControllerDidBeginAdjusting(_ controller: SubContainerViewController)
    func subContainerViewController(_ controller: SubContainerViewController, didPreview settings: AudioVideoEditingSettings)
    func subContainerViewController(_ controller: SubContainerViewController, didFinishWith settings: AudioVideoEditingSettings, isConfirmed: Bool)
}

class SubContainerViewController: UIViewController {

    internal weak var delegate: SubContainerViewControllerDelegate?

    // 子类提供完整面板高度，包括自行实现的操作栏。
    internal var contentHeight: CGFloat {
        120
    }

    required init(settings: AudioVideoEditingSettings) {
        super.init(nibName: nil, bundle: nil)
        self.view.backgroundColor = UIColor.darkGray
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
