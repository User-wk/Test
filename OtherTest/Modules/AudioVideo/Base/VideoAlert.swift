//
//  VideoAlert.swift
//  Modules
//
//  Created by wk on 2026/12/4.
//


import UIKit

@MainActor
extension UIWindowScene {
    var mainWindow: UIWindow? {
        if let sceneDelegate = delegate as? UIWindowSceneDelegate, let window = sceneDelegate.window ?? nil {
            return window
        }
        return windows.first { $0.isKeyWindow } ?? windows.first
    }
}

@MainActor
extension UIApplication {
    
    var currentWindowScene: UIWindowScene? {
        connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
    }

    var topViewController: UIViewController? {
        var controller = currentWindowScene?.mainWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}

@MainActor
final class VideoAlert: NSObject {
    static func showAlert(title: String, message: String, completion: (() -> Void)? = nil ) {
        let controller = UIAlertController( title: title, message: message, preferredStyle: .alert)
        let action = UIAlertAction(title: "确定", style: .cancel) { _ in
            completion?()
        }
        controller.addAction(action)
        UIApplication.shared.topViewController?.present(controller, animated: true)
    }
}
