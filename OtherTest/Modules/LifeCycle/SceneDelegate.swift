//
//  SceneDelegate.swift
//  OtherTest
//
//  Created by User on 2026/6/22.
//

import Home
import UIKit

public class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    public var window: UIWindow?

    public func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let rootViewController = HomeViewController()
        let navigationController = AppNavigationController(rootViewController: rootViewController)
        navigationController.navigationBar.prefersLargeTitles = true

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = navigationController
        self.window = window
        window.makeKeyAndVisible()
    }
}

private final class AppNavigationController: UINavigationController {

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        let orientations = topViewController?.supportedInterfaceOrientations ?? .portrait
        // 普通页面保持竖屏，仅在顶层页面明确要求横屏时放行。
        return orientations.contains(.portrait) ? .portrait : orientations
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        supportedInterfaceOrientations.contains(.portrait) ? .portrait : (topViewController?.preferredInterfaceOrientationForPresentation ?? .landscapeRight)
    }
}
