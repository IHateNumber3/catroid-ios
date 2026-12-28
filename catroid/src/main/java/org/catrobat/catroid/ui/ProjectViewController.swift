import UIKit

public final class ProjectViewController: UIViewController {
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let addButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private var project: Project? { ProjectManager.shared.currentProject }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: project?.name ?? "Проект")
        title = project?.name ?? "Проект"
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(backTapped))
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView)
        tableView.backgroundColor = .clear
        view.addSubview(tableView)
        let bar = UIStackView(arrangedSubviews: [addButton, playButton])
        bar.axis = .horizontal; bar.distribution = .fillEqually; bar.spacing = 12
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        addButton.setTitle("Добавить сцену", for: .normal)
        CatroidMaterial3.styleTonalButton(addButton)
        addButton.setImage(UIImage(systemName: "plus"), for: .normal)
        addButton.addTarget(self, action: #selector(addSceneTapped), for: .touchUpInside)
        playButton.setTitle("Запустить", for: .normal)
        CatroidMaterial3.stylePrimaryButton(playButton)
        playButton.setImage(UIImage(systemName: "play.fill"), for: .normal)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor), tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -8),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16), bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8), bar.heightAnchor.constraint(equalToConstant: 48)
        ])
    }
    @objc private func backTapped() { navigationController?.popViewController(animated: true) }
    @objc private func addSceneTapped() {
        let alert = UIAlertController(title: "Добавить сцену", message: nil, preferredStyle: .alert)
        alert.addTextField { [weak self] field in field.placeholder = "Сцена"; field.text = "Сцена \((self?.project?.sceneList.count ?? 0) + 1)" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Добавить", style: .default) { [weak self, weak alert] _ in
            guard let self, let project = self.project,
                  let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return }
            guard !project.sceneList.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
                let duplicate = UIAlertController(title: "Имя уже занято", message: "У проекта уже есть сцена с таким именем.", preferredStyle: .alert)
                duplicate.addAction(UIAlertAction(title: "ОК", style: .default))
                self.present(duplicate, animated: true)
                return
            }
            let scene = Scene(name: name, project: project)
            scene.addSprite(Sprite(name: NSLocalizedString("background", value: "Background", comment: "")))
            project.addScene(scene)
            self.persistAndRefresh()
        })
        present(alert, animated: true)
    }
    private func persistAndRefresh() {
        guard let project else { return }
        if !ProjectStore.save(project) {
            let alert = UIAlertController(title: "Ошибка сохранения", message: "Не удалось сохранить проект.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default)); present(alert, animated: true)
        }
        tableView.reloadData()
    }

    private func confirmDeleteScene(_ scene: Scene) {
        guard let project else { return }
        guard project.sceneList.count > 1 else {
            let alert = UIAlertController(title: "Нельзя удалить сцену", message: "В проекте должна остаться хотя бы одна сцена.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default))
            present(alert, animated: true)
            return
        }

        let alert = UIAlertController(
            title: "Удалить сцену «\(scene.name)»?",
            message: "Сцена и её объекты будут удалены из проекта.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Удалить", style: .destructive) { [weak self] _ in
            self?.deleteScene(scene)
        })
        present(alert, animated: true)
    }

    private func deleteScene(_ scene: Scene) {
        guard let project,
              project.sceneList.count > 1,
              project.sceneList.contains(where: { $0 === scene }) else { return }

        let manager = ProjectManager.shared
        guard let replacement = project.sceneList.first(where: { $0 !== scene }) else { return }
        let sceneDirectory = scene.directory

        // No manager pointer may keep a deleted scene alive as the current/start scene.
        if manager.startScene === scene { manager.startScene = replacement }
        if manager.currentlyEditedScene === scene {
            manager.currentlyEditedScene = replacement
            manager.currentSprite = nil
        }
        if manager.currentlyPlayingScene === scene {
            manager.currentlyPlayingScene = replacement
        }

        project.removeScene(scene)
        let saved = ProjectStore.save(project)
        if saved {
            // Scene assets live in their own scene directory. Remove them only after
            // the updated project archive has been written successfully.
            try? FileManager.default.removeItem(at: sceneDirectory)
        } else {
            let alert = UIAlertController(title: "Ошибка сохранения", message: "Сцена удалена из текущего проекта, но сохранить изменения не удалось.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default))
            present(alert, animated: true)
        }
        tableView.reloadData()
    }
    @objc private func playTapped() {
        guard let project, !project.sceneList.isEmpty else { return }
        ProjectManager.shared.currentlyPlayingScene = ProjectManager.shared.startScene
        navigationController?.pushViewController(StageViewController(), animated: true)
    }
}
extension ProjectViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { project?.sceneList.count ?? 0 }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "SceneCell")
        let scene = project?.sceneList[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = scene?.name ?? "Сцена"
        content.secondaryText = "\(scene?.spriteList.count ?? 0) объектов"
        content.image = UIImage(systemName: "rectangle.on.rectangle")
        cell.contentConfiguration = content
        CatroidMaterial3.styleCell(cell)
        let overflow = UIButton(type: .system)
        overflow.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        overflow.tintColor = CatroidMaterial3.onSurfaceVariant
        overflow.menu = UIMenu(children: [
            UIAction(title: "Открыть") { [weak self] _ in
                guard let self, let scene else { return }
                ProjectManager.shared.currentlyEditedScene = scene
                self.navigationController?.pushViewController(SceneEditorViewController(scene: scene), animated: true)
            },
            UIAction(title: "Удалить сцену", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                guard let self, let scene else { return }
                self.confirmDeleteScene(scene)
            }
        ])
        overflow.showsMenuAsPrimaryAction = true
        cell.accessoryView = overflow
        return cell
    }
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let scene = project?.sceneList[indexPath.row] else { return }
        ProjectManager.shared.currentlyEditedScene = scene
        navigationController?.pushViewController(SceneEditorViewController(scene: scene), animated: true)
    }

    public func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return (project?.sceneList.count ?? 0) > 1
    }

    public func tableView(_ tableView: UITableView,
                          trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let scene = project?.sceneList[indexPath.row] else { return nil }
        let delete = UIContextualAction(style: .destructive, title: "Удалить") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            self.confirmDeleteScene(scene)
            completion(true)
        }
        delete.image = UIImage(systemName: "trash")
        return UISwipeActionsConfiguration(actions: [delete])
    }
}
