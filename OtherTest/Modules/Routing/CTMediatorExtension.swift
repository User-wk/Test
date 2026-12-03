//
//  CTMediatorExtension.swift
//  Home
//
//  Created by wk on 2026/12/03.

import CTMediator
import UIKit

extension CTMediator {

    @MainActor
    internal func audioVideoAssetPickerViewController() -> UIViewController? {
        let params: [AnyHashable: Any] = [kCTMediatorParamsKeySwiftTargetModuleName: "AudioVideo"]
        return performTarget("AudioVideo", action: "nativeAssetPickerViewController", params: params, shouldCacheTarget: false) as? UIViewController
    }
}
