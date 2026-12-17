//
//  AudioVideoEditingSettings.swift
//  Modules
//
//  Created by wk on 2026/12/8.
//

import AVFoundation
import UIKit

struct VideoCanvasContentTransform {
    var scale: CGFloat = AudioVideoEditingSettings.defaultCanvasContentScale
    var offset: CGPoint = .zero /* 相对于居中位置的偏移，以画布宽高为单位；向右、向下为正 */
}

struct VideoClipPlaybackSettings: Equatable {
    var volume: Float = 1
    var volumeBeforeMuting: Float = 1
    var speed: Float = 1
}

struct AudioVideoEditingSettings {
    
    var selectedVideoTrackID: CMPersistentTrackID?

    // MARK: - Volume、Speed
    static let speedSliderRange: ClosedRange<Float> = -5...10
    static let minimumPlaybackSpeed: Float = 0.2

    var clipPlaybackSettings: [CMPersistentTrackID: VideoClipPlaybackSettings] = [:]

    var volume: Float {
        get {
            guard let selectedVideoTrackID else { return 1 }
            return clipPlaybackSettings[selectedVideoTrackID]?.volume ?? 1
        }
        set {
            guard let selectedVideoTrackID else { return }
            clipPlaybackSettings[selectedVideoTrackID, default: VideoClipPlaybackSettings()].volume = newValue
        }
    }

    var volumeBeforeMuting: Float {
        get {
            guard let selectedVideoTrackID else { return 1 }
            return clipPlaybackSettings[selectedVideoTrackID]?.volumeBeforeMuting ?? 1
        }
        set {
            guard let selectedVideoTrackID else { return }
            clipPlaybackSettings[selectedVideoTrackID, default: VideoClipPlaybackSettings()].volumeBeforeMuting = newValue
        }
    }

    var isMuted: Bool {
        volume == 0
    }

    var speed: Float {
        get {
            guard let selectedVideoTrackID else { return 1 }
            return clipPlaybackSettings[selectedVideoTrackID]?.speed ?? 1
        }
        set {
            guard let selectedVideoTrackID else { return }
            clipPlaybackSettings[selectedVideoTrackID, default: VideoClipPlaybackSettings()].speed = newValue
        }
    }
    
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
    static let defaultCanvasContentScale: CGFloat = 1
    static let defaultCanvasBackgroundContentScale: CGFloat = 0.8
    static let canvasContentScaleRange: ClosedRange<CGFloat> = 0.2...5
    
    var canvasBackgroundBlur: Float = defaultCanvasBackgroundBlur
    static let defaultCanvasBackgroundBlur: Float = 0.5
    static let canvasBackgroundBlurRange: ClosedRange<Float> = 0...5

    var canvasContentTransforms: [CMPersistentTrackID: VideoCanvasContentTransform] = [:]

    var canvasContentScale: CGFloat {
        get {
            guard let selectedVideoTrackID else { return Self.defaultCanvasContentScale }
            return canvasContentTransforms[selectedVideoTrackID]?.scale ?? Self.defaultCanvasContentScale
        }
        set {
            guard let selectedVideoTrackID else { return }
            canvasContentTransforms[selectedVideoTrackID, default: VideoCanvasContentTransform()].scale = newValue
        }
    }

    var canvasContentOffset: CGPoint {
        get {
            guard let selectedVideoTrackID else { return .zero }
            return canvasContentTransforms[selectedVideoTrackID]?.offset ?? .zero
        }
        set {
            guard let selectedVideoTrackID else { return }
            canvasContentTransforms[selectedVideoTrackID, default: VideoCanvasContentTransform()].offset = newValue
        }
    }

}
