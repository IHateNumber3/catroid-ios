import UIKit
import SpriteKit

/// Static Pocket Code-style placement surface. It never starts the game:
/// the last stage screenshot is only a dimmed background, while one sprite
/// or text preview is moved above it until the user confirms.
public final class VisualPlacementViewController: UIViewController {
    public enum Preview {
        case sprite(Sprite)
        case text(String)
    }

    private let scene: Scene
    private let preview: Preview
    private let initialX: Int
    private let initialY: Int
    private let onApply: (Int, Int) -> Void

    private let canvas = UIView()
    private let backgroundImageView = UIImageView()
    private let dimView = UIView()
    private let movableView = UIView()
    private let movableImageView = UIImageView()
    private let movableTextLabel = UILabel()
    private let coordinateLabel = UILabel()

    private var stageRect: CGRect = .zero
    private var fitScale: CGFloat = 1
    private var currentX: Int
    private var currentY: Int
    private var dragStartCenter: CGPoint = .zero
    private var previewImage: UIImage?
    private var previewSize: CGSize = CGSize(width: 48, height: 48)
    private var previewRotation: CGFloat = 0
    private var isTextPreview = false

    private var virtualWidth: CGFloat {
        CGFloat(max(1, scene.project?.xmlHeader.virtualScreenWidth ?? 800))
    }
    private var virtualHeight: CGFloat {
        CGFloat(max(1, scene.project?.xmlHeader.virtualScreenHeight ?? 480))
    }

    public init(scene: Scene,
                sprite: Sprite,
                initialX: Int,
                initialY: Int,
                preview: Preview? = nil,
                onApply: @escaping (Int, Int) -> Void) {
        self.scene = scene
        self.initialX = initialX
        self.initialY = initialY
        self.currentX = initialX
        self.currentY = initialY
        self.preview = preview ?? .sprite(sprite)
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        self.title = "Разместить визуально"
    }

    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        title = "Разместить визуально"
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Выйти", style: .plain, target: self, action: #selector(exitTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(confirmTapped)
        )

        canvas.translatesAutoresizingMaskIntoConstraints = false
        canvas.backgroundColor = .white
        canvas.clipsToBounds = true
        view.addSubview(canvas)

        backgroundImageView.contentMode = .scaleToFill
        backgroundImageView.clipsToBounds = true
        canvas.addSubview(backgroundImageView)

        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        canvas.addSubview(dimView)

        movableView.backgroundColor = .clear
        movableView.layer.borderWidth = 1.5
        movableView.layer.borderColor = UIColor.systemBlue.cgColor
        movableView.layer.cornerRadius = 4
        movableView.layer.shadowColor = UIColor.black.cgColor
        movableView.layer.shadowOpacity = 0.25
        movableView.layer.shadowRadius = 4
        movableView.layer.shadowOffset = CGSize(width: 0, height: 2)
        canvas.addSubview(movableView)

        movableImageView.contentMode = .scaleAspectFit
        movableView.addSubview(movableImageView)
        movableTextLabel.textAlignment = .center
        movableTextLabel.numberOfLines = 0
        movableTextLabel.textColor = .black
        movableTextLabel.backgroundColor = UIColor.white.withAlphaComponent(0.82)
        movableView.addSubview(movableTextLabel)

        coordinateLabel.translatesAutoresizingMaskIntoConstraints = false
        coordinateLabel.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        coordinateLabel.textColor = .white
        coordinateLabel.textAlignment = .center
        view.addSubview(coordinateLabel)

        NSLayoutConstraint.activate([
            canvas.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            canvas.bottomAnchor.constraint(equalTo: coordinateLabel.topAnchor, constant: -8),
            coordinateLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            coordinateLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            coordinateLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            coordinateLabel.heightAnchor.constraint(equalToConstant: 24)
        ])

        configureBackground()
        configurePreview()
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        canvas.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.require(toFail: pan)
        canvas.addGestureRecognizer(tap)
        updateCoordinateLabel()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutStage()
    }

    private func configureBackground() {
        let screenshot = scene.directory.appendingPathComponent(Constants.screenshotAutomaticFileName)
        let image = UIImage(contentsOfFile: screenshot.path)
            ?? scene.backgroundSprite?.lookList.first.flatMap { UIImage(contentsOfFile: $0.file.path) }
        backgroundImageView.image = image
    }

    private func configurePreview() {
        switch preview {
        case .sprite(let sprite):
            isTextPreview = false
            if let look = sprite.look {
                let path = look.imagePath.isEmpty ? sprite.lookList.first?.file.path ?? "" : look.imagePath
                previewImage = path.isEmpty ? nil : UIImage(contentsOfFile: path)
                movableImageView.image = previewImage ?? UIImage(systemName: "photo")
                let width = look.width > 0 ? CGFloat(look.width) : (previewImage?.size.width ?? 48)
                let height = look.height > 0 ? CGFloat(look.height) : (previewImage?.size.height ?? 48)
                previewSize = CGSize(width: max(24, width * abs(CGFloat(look.scaleX))),
                                     height: max(24, height * abs(CGFloat(look.scaleY))))
                previewRotation = -CGFloat(look.node.zRotation)
            } else {
                // A sprite can temporarily have no active Look while its editor is loading.
                // Keep the placement control usable with a neutral placeholder.
                previewImage = nil
                movableImageView.image = UIImage(systemName: "photo")
                previewSize = CGSize(width: 48, height: 48)
                previewRotation = 0
            }
        case .text(let value):
            isTextPreview = true
            movableTextLabel.text = value.isEmpty ? "Текст" : value
            movableTextLabel.font = .systemFont(ofSize: 22, weight: .regular)
            movableTextLabel.sizeToFit()
            previewSize = CGSize(width: max(48, movableTextLabel.bounds.width + 12),
                                 height: max(32, movableTextLabel.bounds.height + 8))
        }
        movableImageView.isHidden = isTextPreview
        movableTextLabel.isHidden = !isTextPreview
    }

    private func layoutStage() {
        guard canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        fitScale = min(canvas.bounds.width / virtualWidth, canvas.bounds.height / virtualHeight)
        let width = virtualWidth * fitScale
        let height = virtualHeight * fitScale
        stageRect = CGRect(
            x: (canvas.bounds.width - width) / 2,
            y: (canvas.bounds.height - height) / 2,
            width: width,
            height: height
        )
        backgroundImageView.frame = stageRect
        dimView.frame = stageRect

        let size = CGSize(width: max(28, previewSize.width * fitScale),
                          height: max(28, previewSize.height * fitScale))
        movableView.bounds = CGRect(origin: .zero, size: size)
        movableImageView.frame = movableView.bounds.insetBy(dx: 3, dy: 3)
        movableTextLabel.frame = movableView.bounds.insetBy(dx: 4, dy: 3)
        movableView.transform = CGAffineTransform(rotationAngle: previewRotation)
        movableView.center = point(forX: currentX, y: currentY)
    }

    private func point(forX x: Int, y: Int) -> CGPoint {
        CGPoint(x: stageRect.midX + CGFloat(x) * fitScale,
                y: stageRect.midY - CGFloat(y) * fitScale)
    }

    private func updateCoordinatesFromCenter() {
        guard fitScale > 0 else { return }
        currentX = Int(((movableView.center.x - stageRect.midX) / fitScale).rounded())
        currentY = Int(((stageRect.midY - movableView.center.y) / fitScale).rounded())
        updateCoordinateLabel()
    }

    private func updateCoordinateLabel() {
        coordinateLabel.text = "X: \(currentX)     Y: \(currentY)"
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            dragStartCenter = movableView.center
        case .changed, .ended:
            let translation = gesture.translation(in: canvas)
            movableView.center = CGPoint(x: dragStartCenter.x + translation.x,
                                         y: dragStartCenter.y + translation.y)
            updateCoordinatesFromCenter()
        default:
            break
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        movableView.center = gesture.location(in: canvas)
        updateCoordinatesFromCenter()
    }

    @objc private func confirmTapped() {
        onApply(currentX, currentY)
        navigationController?.popViewController(animated: true)
    }

    @objc private func exitTapped() {
        guard currentX != initialX || currentY != initialY else {
            navigationController?.popViewController(animated: true)
            return
        }
        let alert = UIAlertController(
            title: "Сбросить изменения?",
            message: "Новая позиция ещё не применена. Выйти без сохранения?",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Продолжить", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сбросить и выйти", style: .destructive) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }
}
