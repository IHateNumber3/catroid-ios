import UIKit

public final class SpriteViewController: BaseViewController {
    public static let tag = "SpriteViewController"
    public static let fragmentScripts = 0
    public static let fragmentLooks = 1
    public static let fragmentSounds = 2
    private let sprite: Sprite
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    public init(sprite: Sprite) { self.sprite = sprite; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }
    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        title = sprite.name
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addScriptTapped))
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
    @objc private func addScriptTapped() {
        let alert = UIAlertController(title: "Добавить скрипт", message: "Создать событие запуска и первый блок движения", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "При запуске → двигаться 100 шагов", style: .default) { [weak self] _ in
            guard let self else { return }
            let script = StartScript()
            script.addBrick(MoveNStepsBrick(100))
            script.setParents()
            self.sprite.scriptList.append(script)
            self.save()
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = alert.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItem }
        present(alert, animated: true)
    }
    private func save() {
        if let project = ProjectManager.shared.currentProject, !ProjectStore.save(project) {
            let alert = UIAlertController(title: "Ошибка сохранения", message: "Скрипт создан, но сохранить проект не удалось.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default)); present(alert, animated: true)
        }
        tableView.reloadData()
    }
}
extension SpriteViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sprite.scriptList.count }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let script = sprite.scriptList[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "Script")
        var c = cell.defaultContentConfiguration()
        c.text = String(describing: type(of: script.scriptBrick))
        c.secondaryText = script.brickList.map { String(describing: type(of: $0)) }.joined(separator: " → ")
        cell.contentConfiguration = c
        return cell
    }
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let script = sprite.scriptList[indexPath.row]
        let alert = UIAlertController(title: "Блоки скрипта", message: script.brickList.map { String(describing: type(of: $0)) }.joined(separator: "\n"), preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Добавить движение на 100 шагов", style: .default) { [weak self] _ in
            guard let self else { return }
            script.addBrick(MoveNStepsBrick(100)); script.setParents(); self.save()
        })
        alert.addAction(UIAlertAction(title: "Повернуть на 90°", style: .default) { [weak self] _ in
            guard let self else { return }
            script.addBrick(TurnLeftBrick(90)); script.setParents(); self.save()
        })
        alert.addAction(UIAlertAction(title: "Готово", style: .cancel))
        if let pop = alert.popoverPresentationController { pop.sourceView = tableView; pop.sourceRect = tableView.rectForRow(at: indexPath) }
        present(alert, animated: true)
    }
}
