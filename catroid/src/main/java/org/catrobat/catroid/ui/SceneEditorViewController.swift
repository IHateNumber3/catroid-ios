import UIKit

/// Список фона и объектов сцены по Android view_holder_background_sprite и view_holder_sprite_group_item.
public final class SceneEditorViewController: UIViewController {
    private let scene: Scene
    private let tableView = UITableView(frame: .zero, style: .plain)

    public init(scene: Scene) { self.scene = scene; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        title = scene.name
        // Keep the selected scene in sync even when this screen is opened from
        // a restoration/deep-link path rather than ProjectViewController.
        ProjectManager.shared.currentlyEditedScene = scene
        CatroidMaterial3.apply(to: self, title: scene.name)
        let playButton = UIBarButtonItem(image: UIImage(systemName: "play.fill"), style: .plain, target: self, action: #selector(playSceneTapped))
        let addButton = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addSpriteTapped))
        navigationItem.rightBarButtonItems = [playButton, addButton]

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView)
        tableView.backgroundColor = .clear
        // Android sprite rows have a 90dp minimum height plus element_spacing margins above and below.
        tableView.rowHeight = 106
        tableView.separatorStyle = .none
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func playSceneTapped() {
        ProjectManager.shared.currentlyEditedScene = scene
        StageViewController.launchProject(from: self, currentScene: scene)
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
    private let ripple = UIImageView(image: PocketCodeAndroidAssets.spriteRipplesIcon())
    private let previewFrame = UIView()
    private let preview = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var previewLeadingConstraint: NSLayoutConstraint!

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        ripple.translatesAutoresizingMaskIntoConstraints = false
        ripple.contentMode = .scaleAspectFit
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
        contentView.addSubview(ripple)
        contentView.addSubview(previewFrame)
        contentView.addSubview(labels)
        previewLeadingConstraint = previewFrame.leadingAnchor.constraint(equalTo: ripple.trailingAnchor, constant: 12)
        NSLayoutConstraint.activate([
            ripple.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 40),
            ripple.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            ripple.widthAnchor.constraint(equalToConstant: 20),
            ripple.heightAnchor.constraint(equalToConstant: 26),
            previewLeadingConstraint,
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
        ripple.isHidden = isBackground
        previewLeadingConstraint.isActive = false
        previewLeadingConstraint = previewFrame.leadingAnchor.constraint(
            equalTo: isBackground ? contentView.leadingAnchor : ripple.trailingAnchor,
            constant: isBackground ? 16 : 12
        )
        previewLeadingConstraint.isActive = true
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
        nil
    }

    public func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        section == 0 ? 0.01 : 66
    }

    public func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section == 1 else { return nil }
        let container = UIView()
        container.backgroundColor = .clear
        let icon = UIImageView(image: UIImage(systemName: "chevron.down"))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = CatroidMaterial3.onSurfaceVariant
        icon.contentMode = .scaleAspectFit
        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.text = "Актеры и объекты"
        title.textColor = CatroidMaterial3.onSurface
        title.font = .systemFont(ofSize: 16, weight: .medium)
        container.addSubview(icon)
        container.addSubview(title)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: container.centerYAnchor, constant: 8),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            title.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            title.centerYAnchor.constraint(equalTo: icon.centerYAnchor)
        ])
        return container
    }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let sprite = indexPath.section == 0 ? scene.spriteList[indexPath.row] : scene.spriteList[indexPath.row + 1]
        let cell = SceneObjectPreviewCell(style: .default, reuseIdentifier: "SceneObjectPreview")
        let image = sprite.lookList.first.flatMap { UIImage(contentsOfFile: $0.file.path) }
        cell.configure(name: sprite.name, subtitle: "Блоков: \(sprite.numberOfScripts + sprite.numberOfBricks), образов: \(sprite.lookList.count), звуков: \(sprite.soundList.count)", image: image, isBackground: indexPath.section == 0)
        CatroidMaterial3.styleCell(cell)
        if indexPath.section == 1 {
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
        } else {
            cell.accessoryView = nil
        }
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
