//
//  Target_AudioVideo.swift
//  AudioVideo
//
//  Created by wk on 2026/12/03.

import UIKit

@MainActor
final class Target_AudioVideo: NSObject {

    @objc
    internal func Action_nativeAssetPickerViewController(_ params: NSDictionary?) -> UIViewController {
        let picker = AssetPickerViewController()
        picker.onSelect = { [weak picker] asset in
            let controller = AudioVideoViewController(asset: asset)
            picker?.navigationController?.pushViewController(controller, animated: true)
        }
        return picker
    }
}
