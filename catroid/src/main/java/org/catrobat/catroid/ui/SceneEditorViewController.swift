import UIKit

/// Экран сцены: предпросмотр сцены сверху, затем отдельные группы Background и Actors.
public final class SceneEditorViewController: UIViewController {
    private let scene: Scene
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let stagePreview = UIView()
    private let stageImage = UIImageView()
    private let stageCaption = UILabel()

    public init(scene: Scene) { self.scene = scene; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        title = scene.name
        // Keep the selected scene in sync even when this screen is opened from
        // a restoration/deep-link path rather than ProjectViewController.
        ProjectManager.shared.currentlyEditedScene = scene
        CatroidMaterial3.apply(to: self, title: scene.name)
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addSpriteTapped))

        configureStagePreview()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView)
        tableView.backgroundColor = .clear
        tableView.rowHeight = 90
        tableView.separatorStyle = .none
        view.addSubview(stagePreview)
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            stagePreview.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stagePreview.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stagePreview.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stagePreview.heightAnchor.constraint(equalToConstant: 190),
            tableView.topAnchor.constraint(equalTo: stagePreview.bottomAnchor, constant: 4),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        refreshPreview()
    }

    private func configureStagePreview() {
        stagePreview.translatesAutoresizingMaskIntoConstraints = false
        stagePreview.backgroundColor = CatroidMaterial3.surfaceContainer
        stagePreview.layer.cornerRadius = 20
        stagePreview.layer.cornerCurve = .continuous
        stagePreview.layer.borderWidth = 1
        stagePreview.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.5).cgColor
        stagePreview.clipsToBounds = true
        stageImage.translatesAutoresizingMaskIntoConstraints = false
        stageImage.contentMode = .scaleAspectFit
        stageCaption.translatesAutoresizingMaskIntoConstraints = false
        stageCaption.textColor = CatroidMaterial3.onSurface
        stageCaption.font = .systemFont(ofSize: 12, weight: .medium)
        stageCaption.textAlignment = .center
        stageCaption.text = "ПОЛЕ СЦЕНЫ"
        stagePreview.addSubview(stageImage)
        stagePreview.addSubview(stageCaption)
        NSLayoutConstraint.activate([
            stageImage.topAnchor.constraint(equalTo: stagePreview.topAnchor, constant: 8),
            stageImage.bottomAnchor.constraint(equalTo: stageCaption.topAnchor, constant: -4),
            stageImage.leadingAnchor.constraint(equalTo: stagePreview.leadingAnchor, constant: 8),
            stageImage.trailingAnchor.constraint(equalTo: stagePreview.trailingAnchor, constant: -8),
            stageCaption.leadingAnchor.constraint(equalTo: stagePreview.leadingAnchor, constant: 8),
            stageCaption.trailingAnchor.constraint(equalTo: stagePreview.trailingAnchor, constant: -8),
            stageCaption.bottomAnchor.constraint(equalTo: stagePreview.bottomAnchor, constant: -6),
            stageCaption.heightAnchor.constraint(equalToConstant: 16)
        ])
    }

    private func refreshPreview() {
        if let background = scene.backgroundSprite, let look = background.lookList.first {
            stageImage.image = UIImage(contentsOfFile: look.file.path)
            stageCaption.text = background.name
        } else {
            stageImage.image = nil
            stageCaption.text = scene.backgroundSprite?.name ?? "Фон сцены"
        }
    }

    @objc private func addSpriteTapped() {
        let alert = UIAlertController(title: "Новый объект", message: "Добавить объект в сцену", preferredStyle: .alert)
        alert.addTextField { [weak self] field in
            field.placeholder = "Имя объекта"
            field.text = "Объект \((self?.scene.spriteList.count ?? 0))"
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty, !self.scene.spriteList.contains(where: { $0.name == name }) else { return }
            self.scene.addSprite(Sprite(name: name))
            self.save()
        })
        present(alert, animated: true)
    }

    private func save() {
        if let project = scene.project, !ProjectStore.save(project) {
            let alert = UIAlertController(title: "Ошибка сохранения", message: "Объект добавлен, но сохранить проект не удалось.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default))
            present(alert, animated: true)
        }
        tableView.reloadData()
        refreshPreview()
    }

    private func open(_ sprite: Sprite) {
        ProjectManager.shared.currentlyEditedScene = scene
        ProjectManager.shared.currentSprite = sprite
        let editor = SpriteViewController(sprite: sprite)
        if let navigationController {
            navigationController.pushViewController(editor, animated: true)
        } else {
            // A scene can also be presented outside the project navigation stack.
            // In that case a push silently does nothing; provide a working editor
            // navigation stack instead of leaving object rows apparently inert.
            let navigation = UINavigationController(rootViewController: editor)
            navigation.modalPresentationStyle = .fullScreen
            present(navigation, animated: true)
        }
    }
}

private final class SceneObjectPreviewCell: UITableViewCell {
    private let previewFrame = UIView()
    private let preview = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        previewFrame.translatesAutoresizingMaskIntoConstraints = false
        previewFrame.layer.cornerRadius = 10
        previewFrame.layer.shadowColor = UIColor.black.cgColor
        previewFrame.layer.shadowOpacity = 0.22
        previewFrame.layer.shadowRadius = 5
        previewFrame.layer.shadowOffset = CGSize(width: 0, height: 3)
        previewFrame.layer.borderWidth = 1
        previewFrame.layer.borderColor = UIColor.black.cgColor
        previewFrame.clipsToBounds = false

        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.contentMode = .scaleAspectFit
        preview.backgroundColor = .white
        preview.layer.cornerRadius = 9
        preview.clipsToBounds = true
        previewFrame.addSubview(preview)
        NSLayoutConstraint.activate([
            preview.leadingAnchor.constraint(equalTo: previewFrame.leadingAnchor, constant: 1),
            preview.trailingAnchor.constraint(equalTo: previewFrame.trailingAnchor, constant: -1),
            preview.topAnchor.constraint(equalTo: previewFrame.topAnchor, constant: 1),
            preview.bottomAnchor.constraint(equalTo: previewFrame.bottomAnchor, constant: -1)
        ])

        nameLabel.font = .systemFont(ofSize: 17, weight: .regular)
        nameLabel.textColor = CatroidMaterial3.onSurface
        subtitleLabel.font = .systemFont(ofSize: 13, weight: .regular)
        subtitleLabel.textColor = CatroidMaterial3.onSurfaceVariant
        subtitleLabel.numberOfLines = 2

        let labels = UIStackView(arrangedSubviews: [nameLabel, subtitleLabel])
        labels.axis = .vertical
        labels.alignment = .leading
        labels.spacing = 3
        labels.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(previewFrame)
        contentView.addSubview(labels)
        NSLayoutConstraint.activate([
            previewFrame.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 40),
            previewFrame.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            previewFrame.widthAnchor.constraint(equalToConstant: 72),
            previewFrame.heightAnchor.constraint(equalToConstant: 65),
            labels.leadingAnchor.constraint(equalTo: previewFrame.trailingAnchor, constant: 12),
            labels.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -44),
            labels.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: labels.widthAnchor)
        ])
        backgroundColor = .clear
        contentView.backgroundColor = .clear
    }

    required init?(coder: NSCoder) { nil }

    func configure(name: String, subtitle: String, image: UIImage?, isBackground: Bool) {
        nameLabel.text = name
        subtitleLabel.text = subtitle
        preview.image = image
        preview.contentMode = .scaleAspectFill
        accessibilityLabel = "\(isBackground ? "Фон" : "Объект"), \(name), \(subtitle)"
    }
}

extension SceneEditorViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 2 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return min(1, scene.spriteList.count) }
        return max(0, scene.spriteList.count - 1)
    }
    public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return section == 0 ? "Background" : "Actors and Objects"
    }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let sprite = indexPath.section == 0 ? scene.spriteList[indexPath.row] : scene.spriteList[indexPath.row + 1]
        let cell = SceneObjectPreviewCell(style: .default, reuseIdentifier: "SceneObjectPreview")
        let image = sprite.lookList.first.flatMap { UIImage(contentsOfFile: $0.file.path) }
        cell.configure(name: sprite.name, subtitle: "\(sprite.scriptList.count) скриптов  ·  \(sprite.lookList.count) образов  ·  \(sprite.soundList.count) звуков", image: image, isBackground: indexPath.section == 0)
        CatroidMaterial3.styleCell(cell)
        let overflow = UIButton(type: .system)
        overflow.setImage(PocketCodeAndroidAssets.overflowIcon(tint: CatroidMaterial3.onSurfaceVariant), for: .normal)
        overflow.frame = CGRect(x: 0, y: 0, width: 40, height: 48)
        overflow.menu = UIMenu(children: [
            UIAction(title: "Открыть") { [weak self] _ in self?.open(sprite) },
            UIAction(title: "Удалить объект", attributes: .destructive) { [weak self] _ in
                guard let self,
                      let index = self.scene.spriteList.firstIndex(where: { $0 === sprite }),
                      index > 0 else { return }
                _ = self.scene.removeSprite(sprite)
                self.save()
            }
        ])
        overflow.showsMenuAsPrimaryAction = true
        cell.accessoryView = overflow
        cell.selectionStyle = .default
        return cell
    }
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let sprite = indexPath.section == 0 ? scene.spriteList[indexPath.row] : scene.spriteList[indexPath.row + 1]
        open(sprite)
    }
    public func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { indexPath.section == 1 }
    public func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 1 else { return }
        let sprite = scene.spriteList[indexPath.row + 1]
        _ = scene.removeSprite(sprite)
        save()
    }
}
