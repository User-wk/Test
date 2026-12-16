//
//  AudioVideoEditingSettings.swift
//  Modules
//
//  Created by wk on 2026/12/8.
//

import UIKit

struct AudioVideoEditingSettings {

    // MARK: - Volume、Speed

    var volume: Float = 1
    var volumeBeforeMuting: Float = 1

    var isMuted: Bool {
        volume == 0
    }

    static let speedSliderRange: ClosedRange<Float> = -5...10
    private static let minimumPlaybackSpeed: Float = 0.2
    var speed: Float = 1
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

    // MARK: - Background

    var canvasBackground: VideoCanvasBackground = .none

    var canvasContentScale: CGFloat = defaultCanvasContentScale
    static let defaultCanvasContentScale: CGFloat = 1
    static let defaultCanvasBackgroundContentScale: CGFloat = 0.8
    static let canvasContentScaleRange: ClosedRange<CGFloat> = 0.2...5

    var canvasBackgroundBlur: Float = defaultCanvasBackgroundBlur
    static let defaultCanvasBackgroundBlur: Float = 0.5
    static let canvasBackgroundBlurRange: ClosedRange<Float> = 0...5
}
