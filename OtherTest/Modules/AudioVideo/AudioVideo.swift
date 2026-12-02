//
//  AudioVideo.swift
//  AudioVideo
//
//  Created by wk on 2026/12/1.
//

import UIKit

@MainActor
public enum AudioVideoModule {

    // MARK: - Public

    public static func makeViewController() -> UIViewController {
        let picker = AssetPickerViewController()
        picker.onSelect = { [weak picker] asset in
            let controller = AudioVideoViewController(asset: asset)
            picker?.navigationController?.pushViewController(controller, animated: true)
        }
        return picker
    }
}

