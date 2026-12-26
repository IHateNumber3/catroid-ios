import UIKit

public final class SceneEditorViewController: UIViewController {
    private let scene: Scene
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    public init(scene: Scene) { self.scene = scene; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }
    public override func viewDidLoad() {
        super.viewDidLoad()
        title = scene.name
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addSpriteTapped))
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self; tableView.delegate = self
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    @objc private func addSpriteTapped() {
        let alert = UIAlertController(title: "Новый объект", message: "Создать объект в этой сцене", preferredStyle: .alert)
        alert.addTextField { [weak self] field in field.placeholder = "Имя объекта"; field.text = "Объект \(self?.scene.spriteList.count ?? 0)" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty, !self.scene.spriteList.contains(where: { $0.name == name }) else { return }
            let sprite = Sprite(name: name)
            self.scene.addSprite(sprite)
            self.save()
        })
        present(alert, animated: true)
    }
    private func save() {
        if let project = scene.project, !ProjectStore.save(project) {
            let alert = UIAlertController(title: "Ошибка сохранения", message: "Объект добавлен в редактор, но сохранение не удалось.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default)); present(alert, animated: true)
        }
        tableView.reloadData()
    }
}
extension SceneEditorViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { scene.spriteList.count }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let sprite = scene.spriteList[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "Object")
        var c = cell.defaultContentConfiguration(); c.text = sprite.name
        c.secondaryText = "\(sprite.scriptList.count) скриптов · \(sprite.lookList.count) образов"
        c.image = UIImage(systemName: "person.crop.square"); cell.contentConfiguration = c
        cell.accessoryType = .disclosureIndicator; return cell
    }
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let sprite = scene.spriteList[indexPath.row]
        ProjectManager.shared.currentSprite = sprite
        navigationController?.pushViewController(SpriteViewController(sprite: sprite), animated: true)
    }
}
