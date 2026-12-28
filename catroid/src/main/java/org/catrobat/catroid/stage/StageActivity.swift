import UIKit
import SpriteKit

public class StageViewController: UIViewController {
    public static var stageListener: StageListener? { StageListener.shared }
    public private(set) var currentStageScene: StageScene?

    public static let tag = "StageViewController"
    public private(set) static var lastTestResult: TestResult?

    public static func finishTestWithResult(_ result: TestResult) {
        lastTestResult = result
        DispatchQueue.main.async {
            guard let controller = activeStage else { return }
            let title = result.resultCode == TestResult.stageActivityTestFail ? "Catroid test failed" : "Catroid test result"
            let alert = UIAlertController(title: title, message: result.message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            if controller.presentedViewController == nil { controller.present(alert, animated: true) }
        }
    }
    
    // Слабая ссылка на активный экземпляр (аналог activeStageActivity)
    public static weak var activeStage: StageViewController?

    // Флаг запуска по шорткату
    public var isFromShortcut: Bool = false
    
    // Спрайт-кит вьюха для рендеринга сцены (аналог LibGDX AndroidGraphics / StageListener)
    private var skView: SKView!
    
    // Менеджеры (заглушки или портированные модули)
    // var cameraManager: CameraManager?
    // var vibrationManager: VibrationManager?

    override public func viewDidLoad() {
        super.viewDidLoad()
        
        StageViewController.activeStage = self
        setupUI()
        
        print("[\(StageViewController.tag)] Stage created (iOS Port)")
        // Эквивалент StageLifeCycleController.stageCreate(self)
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        StageViewController.activeStage = self
        // Эквивалент StageLifeCycleController.stageResume(self)
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        saveLastStageScreenshot()
        currentStageScene?.pauseScene()
        stopAllSceneAudio()
        // Эквивалент StageLifeCycleController.stagePause(self)
    }

    /// Pocket Code's visual-placement editor uses the last rendered stage frame
    /// as a static, dimmed background. Save it when leaving the stage without
    /// starting or recreating the project during visual placement.
    private func saveLastStageScreenshot() {
        guard let stageScene = currentStageScene,
              let texture = skView.texture(from: stageScene),
              let projectScene = ProjectManager.shared.currentlyPlayingScene
                ?? ProjectManager.shared.currentlyEditedScene,
              let imageData = UIImage(cgImage: texture.cgImage()).pngData() else {
            return
        }

        let directory = projectScene.directory
        let screenshotURL = directory.appendingPathComponent(Constants.screenshotAutomaticFileName)
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try imageData.write(to: screenshotURL, options: .atomic)
        } catch {
            print("[\\(StageViewController.tag)] Could not save stage screenshot: \\(error)")
        }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent {
            // Эквивалент stageDestroy / finish
            manageLoadAndFinish()
        }
    }

    /// Opens the runtime from the editor's current scene. With multiple scenes,
    /// the user can explicitly choose the selected scene or the project's initial scene.
    public static func launchProject(from presenter: UIViewController, currentScene: Scene) {
        guard let project = ProjectManager.shared.currentProject,
              !project.sceneList.isEmpty else { return }
        let initialScene = project.defaultScene
        let selectedScene = project.sceneList.first(where: { $0 === currentScene }) ?? initialScene
        let manager = ProjectManager.shared
        manager.currentlyEditedScene = selectedScene
        let launch: (Scene) -> Void = { scene in
            manager.currentlyPlayingScene = scene
            manager.startScene = scene
            let stage = StageViewController()
            if let navigation = presenter.navigationController {
                navigation.pushViewController(stage, animated: true)
            } else {
                let navigation = UINavigationController(rootViewController: stage)
                navigation.modalPresentationStyle = .fullScreen
                presenter.present(navigation, animated: true)
            }
        }

        guard project.sceneList.count > 1 else {
            launch(selectedScene)
            return
        }

        let alert = UIAlertController(
            title: "Запуск проекта",
            message: "Выбери, с какой сцены начать.",
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "С этой сцены — \(selectedScene.name)", style: .default) { _ in
            launch(selectedScene)
        })
        alert.addAction(UIAlertAction(title: "С начальной — \(initialScene.name)", style: .default) { _ in
            launch(initialScene)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX,
                                        y: presenter.view.bounds.maxY - 24,
                                        width: 1, height: 1)
        }
        presenter.present(alert, animated: true)
    }

    private func setupUI() {
        EmbroideryPatternManager.shared.clear()
        view.backgroundColor = .black
        
        // Настраиваем SKView для отрисовки графики Catroid (вместо LibGDX)
        skView = SKView(frame: view.bounds)
        skView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(skView)
        let project = ProjectManager.shared.currentProject
        let width = CGFloat(max(1, project?.xmlHeader.virtualScreenWidth ?? 800))
        let height = CGFloat(max(1, project?.xmlHeader.virtualScreenHeight ?? 480))
        let scene = StageScene(size: CGSize(width: width, height: height))
        scene.scaleMode = .aspectFit
        currentStageScene = scene
        skView.presentScene(scene)
        if let project = project {
            let selected = ProjectManager.shared.currentlyPlayingScene ?? project.defaultScene
            ProjectManager.shared.currentlyPlayingScene = selected
            scene.loadScene(selected)
        }
        scene.resumeScene()
        
        // Демонстрация FPS / статистики при необходимости
        skView.showsFPS = true
        skView.showsNodeCount = true
    }

    /// Аналог onBackPressed / сброса сцены
    public func handleBackAction() {
        if isFromShortcut {
            manageLoadAndFinish()
            dismiss(animated: true)
            return
        }
        
        // Если это обычный выход, показываем диалог паузы/скриншота
        // stageDialog.show()
        manageLoadAndFinish()
        dismiss(animated: true)
    }

    /// Очистка ресурсов при закрытии сцены (аналог manageLoadAndFinish)
    public func manageLoadAndFinish() {
        print("[\(StageViewController.tag)] Cleaning up stage resources...")
        stopAllSceneAudio()
        
        // Остановка TextToSpeech, Bluetooth, RaspberryPi сервисов
        // TextToSpeechHolder.shared.shutDownTextToSpeech()
        // BluetoothDeviceService.shared.disconnectDevices()
    }

    private func stopAllSceneAudio() {
        SoundManager.shared.stopAllSounds()
        MidiSoundManager.shared.stopAllSounds()
    }

    // MARK: - Статические методы управления (аналоги из Android-версии)

    public static func finishStage() {
        DispatchQueue.main.async {
            activeStage?.dismiss(animated: true)
        }
    }

    /// Расчет размеров экрана и масштабирование (аналог calculateScreenSizes)
    public func calculateScreenSizes() {
        // Логика подгонки виртуального разрешения проекта под экран iOS-устройства
        let screenBounds = UIScreen.main.bounds
        print("[\(StageViewController.tag)] Screen size updated: \(screenBounds.width)x\(screenBounds.height)")
    }
}

/// Compatibility alias for code ported from Android's StageActivity.
public typealias StageActivity = StageViewController
