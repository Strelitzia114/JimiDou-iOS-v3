import UIKit

final class ViewController: UIViewController {
    private var gameView: GameView!

    override func loadView() {
        gameView = GameView(frame: UIScreen.main.bounds)
        gameView.hostViewController = self
        view = gameView
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
}
