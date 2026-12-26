import UIKit
import SpriteKit

public final class StageViewController: UIViewController {
    public static weak var activeStage: StageViewController?
    public private(set) var currentStageScene: StageScene!
    private let skView = SKView()
    private var playButton: UIBarButtonItem!
    public override func viewDidLoad() {
        super.viewDidLoad()
        Self.activeStage = self
        title = "Запуск проекта"
        view.backgroundColor = .black
        skView.translatesAutoresizingMaskIntoConstraints = false
        skView.ignoresSiblingOrder = true
        view.addSubview(skView)
        NSLayoutConstraint.activate([
            skView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            skView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            skView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            skView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        playButton = UIBarButtonItem(title: "Пауза", style: .plain, target: self, action: #selector(togglePause))
        navigationItem.rightBarButtonItem = playButton
        guard let project = ProjectManager.shared.currentProject else { return }
        let width = CGFloat(max(1, project.xmlHeader.virtualScreenWidth))
        let height = CGFloat(max(1, project.xmlHeader.virtualScreenHeight))
        let stage = StageScene(size: CGSize(width: width, height: height))
        stage.scaleMode = .aspectFit
        stage.backgroundColor = .darkGray
        currentStageScene = stage
        skView.presentScene(stage)
        stage.loadScene(ProjectManager.shared.currentlyPlayingScene ?? project.defaultScene)
        stage.resumeScene()
    }
    @objc private func togglePause() {
        guard let stage = currentStageScene else { return }
        if stage.isPausedState { stage.resumeScene(); playButton.title = "Пауза" }
        else { stage.pauseScene(); playButton.title = "Продолжить" }
    }
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        currentStageScene?.pauseScene()
        if Self.activeStage === self { Self.activeStage = nil }
    }
}
