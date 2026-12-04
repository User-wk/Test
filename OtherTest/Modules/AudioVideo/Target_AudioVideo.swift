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
        picker.onImport = { [weak picker] editor, asset, duration, _ in
            let controller = AudioVideoViewController(editor: editor, asset: asset, duration: duration)
            picker?.navigationController?.pushViewController(controller, animated: true)
        }
        return picker
    }
}
