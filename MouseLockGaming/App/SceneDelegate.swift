import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var wheelScroller: SmoothWheelScroller?

    func sceneWillResignActive(_ scene: UIScene) {
        wheelScroller?.stop()
    }

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.backgroundColor = UIColor(red: 0.055, green: 0.067, blue: 0.086, alpha: 1.0)
        window.rootViewController = GameBrowserViewController()
        self.window = window
        wheelScroller = SmoothWheelScroller(window: window)
        window.makeKeyAndVisible()
    }
}
