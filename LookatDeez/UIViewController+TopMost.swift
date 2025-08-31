//
//  UIViewController+TopMost.swift
//  LookatDeez
//
//  Created by Phelps Merrell on 8/27/25.
//

// UIViewController+TopMost.swift
import UIKit

extension UIViewController {
    func topMostViewController() -> UIViewController {
        if let presented = presentedViewController {
            return presented.topMostViewController()
        }
        if let nav = self as? UINavigationController {
            return nav.visibleViewController?.topMostViewController() ?? nav
        }
        if let tab = self as? UITabBarController {
            return tab.selectedViewController?.topMostViewController() ?? tab
        }
        return self
    }
}

extension UIWindow {
    func topMostViewController() -> UIViewController? {
        rootViewController?.topMostViewController()
    }
}

extension UIWindowScene {
    var keyWindow: UIWindow? {
        windows.first(where: { $0.isKeyWindow })
    }
}
