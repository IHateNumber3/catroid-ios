import UIKit

/// Экран объекта в стиле Pocket Code: три независимые рабочие области.
public final class SpriteViewController: UIViewController {
    private let sprite: Sprite
    private let tabs = UISegmentedControl(items: ["Скрипты", "Образы", "Звуки"])
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var selectedTab = 0

    public init(sprite: Sprite) { self.sprite = sprite; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        title = sprite.name
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addTapped))
        tabs.selectedSegmentIndex = 0
        tabs.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        tabs.translatesAutoresizingMaskIntoConstraints = false
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tabs)
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            tabs.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            tableView.topAnchor.constraint(equalTo: tabs.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        refreshTitle()
    }

    private func refreshTitle() {
        let count = selectedTab == 0 ? sprite.scriptList.count : (selectedTab == 1 ? sprite.lookList.count : sprite.soundList.count)
        navigationItem.prompt = "\(count)"
    }

    @objc private func tabChanged() {
        selectedTab = tabs.selectedSegmentIndex
        navigationItem.rightBarButtonItem?.isEnabled = selectedTab == 0
        refreshTitle()
        tableView.reloadData()
    }

    @objc private func addTapped() {
        switch selectedTab {
        case 0: addScript()
        case 1: showInfo("Образы", message: "Добавление образов подключим к системному выбору изображений. Существующие образы уже доступны здесь.")
        default: showInfo("Звуки", message: "Звуковые файлы проекта отображаются здесь. Импорт звука будет добавлен отдельным действием.")
        }
    }

    private func addScript() {
        let sheet = UIAlertController(title: "Новый скрипт", message: "Выбери событие запуска.", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Когда программа запускается", style: .default) { [weak self] _ in
            guard let self else { return }
            let script = StartScript()
            script.setParents()
            self.sprite.addScript(script)
            self.save()
            self.open(script)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItem }
        present(sheet, animated: true)
    }

    private func open(_ script: Script) {
        navigationController?.pushViewController(ScriptEditorViewController(sprite: sprite, script: script), animated: true)
    }

    private func save() {
        guard let project = ProjectManager.shared.currentProject else { tableView.reloadData(); return }
        if !ProjectStore.save(project) { showInfo("Ошибка сохранения", message: "Изменения пока находятся в памяти и не удалось записать их в проект.") }
        tableView.reloadData()
        refreshTitle()
    }

    private func showInfo(_ title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        present(alert, animated: true)
    }
}

extension SpriteViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch selectedTab {
        case 0: return sprite.scriptList.count
        case 1: return sprite.lookList.count
        default: return sprite.soundList.count
        }
    }

    public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return ["Скрипты", "Образы объекта", "Звуки объекта"][selectedTab]
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "SpriteAsset")
        var c = cell.defaultContentConfiguration()
        switch selectedTab {
        case 0:
            let script = sprite.scriptList[indexPath.row]
            c.text = eventName(script)
            c.secondaryText = script.brickList.isEmpty ? "Пустой скрипт · нажми, чтобы добавить блоки" : script.brickList.map(blockName).joined(separator: "  ›  ")
            c.image = UIImage(systemName: "play.fill")
            cell.accessoryType = .disclosureIndicator
        case 1:
            let look = sprite.lookList[indexPath.row]
            c.text = look.name
            c.secondaryText = look.file.lastPathComponent
            c.image = UIImage(systemName: "photo")
            if let image = UIImage(contentsOfFile: look.file.path) { c.image = image }
            cell.accessoryType = .none
        default:
            let sound = sprite.soundList[indexPath.row]
            c.text = sound.name
            c.secondaryText = sound.file.lastPathComponent
            c.image = UIImage(systemName: "waveform")
            cell.accessoryType = .none
        }
        cell.contentConfiguration = c
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard selectedTab == 0 else { return }
        open(sprite.scriptList[indexPath.row])
    }

    private func eventName(_ script: Script) -> String {
        if script is StartScript { return "Когда программа запускается" }
        if script is WhenTouchDownScript { return "Когда объект нажат" }
        if script is WhenClonedScript { return "Когда объект создан как клон" }
        if script is WhenBackgroundChangesScript { return "Когда фон меняется" }
        return String(describing: type(of: script)).replacingOccurrences(of: "Script", with: "")
    }

    private func blockName(_ brick: Brick) -> String {
        let name = String(describing: type(of: brick)).replacingOccurrences(of: "Brick", with: "")
        let names = ["MoveNSteps": "Двигаться", "TurnLeft": "Повернуть влево", "TurnRight": "Повернуть вправо",
                     "Wait": "Ждать", "SetX": "Установить X", "SetY": "Установить Y",
                     "ChangeXByN": "Изменить X", "ChangeYByN": "Изменить Y",
                     "Show": "Показать", "Hide": "Скрыть", "Forever": "Всегда"]
        return names[name] ?? name
    }
}

/// Вертикальный стек настоящих Catrobat-блоков. Блоки остаются объектами модели Script/Brick.
public final class ScriptEditorViewController: UIViewController {
    private let sprite: Sprite
    private let script: Script
    private let tableView = UITableView(frame: .zero, style: .plain)

    public init(sprite: Sprite, script: Script) {
        self.sprite = sprite
        self.script = script
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        title = "Скрипт"
        view.backgroundColor = UIColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 1)
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addBlock)),
            UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done))
        ]
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Порядок", style: .plain, target: self, action: #selector(toggleReorder))
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 76
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func done() { persist(); navigationController?.popViewController(animated: true) }

    @objc private func toggleReorder() {
        tableView.setEditing(!tableView.isEditing, animated: true)
        navigationItem.leftBarButtonItem?.title = tableView.isEditing ? "Готово" : "Порядок"
    }

    @objc private func addBlock() {
        let sheet = UIAlertController(title: "Блоки", message: "Выбери категорию и команду.", preferredStyle: .actionSheet)
        let groups: [(String, [(String, () -> Brick)])] = [
            ("Движение", [
                ("Двигаться на 10 шагов", { MoveNStepsBrick(10) }),
                ("Повернуть влево на 15°", { TurnLeftBrick(15) }),
                ("Повернуть вправо на 15°", { TurnRightBrick(15) }),
                ("Установить X в 0", { SetXBrick(0) }),
                ("Установить Y в 0", { SetYBrick(0) }),
                ("Изменить X на 10", { ChangeXByNBrick(10) }),
                ("Изменить Y на 10", { ChangeYByNBrick(10) })
            ]),
            ("Управление", [
                ("Ждать 1 секунду", { WaitBrick(1000) }),
                ("Всегда", { ForeverBrick() })
            ]),
            ("Внешний вид", [
                ("Показать", { ShowBrick() }),
                ("Скрыть", { HideBrick() })
            ])
        ]
        for (group, blocks) in groups {
            for (label, factory) in blocks {
                sheet.addAction(UIAlertAction(title: "\(group) · \(label)", style: .default) { [weak self] _ in
                    guard let self else { return }
                    self.script.addBrick(factory())
                    self.script.setParents()
                    self.persist()
                })
            }
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItems?.first }
        present(sheet, animated: true)
    }

    private func persist() {
        script.setParents()
        if let project = ProjectManager.shared.currentProject { _ = ProjectStore.save(project) }
        tableView.reloadData()
    }

    private func editFormula(for brick: Brick) {
        guard let formulaBrick = brick as? FormulaBrick else { return }
        let field = formulaBrick.defaultBrickField
        let currentValue = formulaBrick.formulaWithBrickField(field)?.root?.getValue() ?? "0"
        let alert = UIAlertController(title: blockTitle(brick), message: "Новое числовое значение", preferredStyle: .alert)
        alert.addTextField { fieldView in
            fieldView.keyboardType = .decimalPad
            fieldView.placeholder = "Число"
            fieldView.text = currentValue
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let text = alert?.textFields?.first?.text?.replacingOccurrences(of: ",", with: "."),
                  let value = Double(text) else { return }
            formulaBrick.setFormulaWithBrickField(field, Formula(value))
            self.persist()
        })
        present(alert, animated: true)
    }

    private func blockTitle(_ brick: Brick) -> String {
        if brick is MoveNStepsBrick { return "Двигаться на … шагов" }
        if brick is TurnLeftBrick { return "Повернуть влево на …°" }
        if brick is TurnRightBrick { return "Повернуть вправо на …°" }
        if brick is WaitBrick { return "Ждать … секунд" }
        if brick is SetXBrick { return "Установить X в …" }
        if brick is SetYBrick { return "Установить Y в …" }
        if brick is ChangeXByNBrick { return "Изменить X на …" }
        if brick is ChangeYByNBrick { return "Изменить Y на …" }
        if brick is ShowBrick { return "Показать" }
        if brick is HideBrick { return "Скрыть" }
        if brick is ForeverBrick { return "Всегда" }
        return String(describing: type(of: brick)).replacingOccurrences(of: "Brick", with: "")
    }

    private func blockColor(_ brick: Brick) -> UIColor {
        if brick is MoveNStepsBrick || brick is TurnLeftBrick || brick is TurnRightBrick ||
            brick is SetXBrick || brick is SetYBrick || brick is ChangeXByNBrick || brick is ChangeYByNBrick {
            return UIColor(red: 0.25, green: 0.48, blue: 0.82, alpha: 1)
        }
        if brick is WaitBrick || brick is ForeverBrick { return UIColor(red: 0.94, green: 0.62, blue: 0.16, alpha: 1) }
        if brick is ShowBrick || brick is HideBrick { return UIColor(red: 0.58, green: 0.38, blue: 0.78, alpha: 1) }
        return .secondaryLabel
    }
}

extension ScriptEditorViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { script.brickList.count + 1 }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: "CatrobatBlock")
        cell.selectionStyle = .default
        cell.backgroundColor = .clear
        if indexPath.row == 0 {
            var c = cell.defaultContentConfiguration()
            c.text = "⏱  \(script is StartScript ? "Когда программа запускается" : "Событие")"
            c.textProperties.color = .white
            c.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
            cell.contentConfiguration = c
            cell.backgroundColor = UIColor(red: 0.22, green: 0.65, blue: 0.35, alpha: 1)
            cell.layer.cornerRadius = 12
            cell.clipsToBounds = true
            cell.accessoryType = .none
            return cell
        }
        let brick = script.brickList[indexPath.row - 1]
        var c = cell.defaultContentConfiguration()
        c.text = blockTitle(brick)
        c.textProperties.color = .white
        c.textProperties.font = .systemFont(ofSize: 16, weight: .medium)
        c.image = UIImage(systemName: "circle.grid.2x2.fill")
        c.imageProperties.tintColor = .white
        cell.contentConfiguration = c
        cell.backgroundColor = blockColor(brick)
        cell.layer.cornerRadius = 12
        cell.clipsToBounds = true
        cell.accessoryType = brick is FormulaBrick ? .detailButton : .none
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row > 0 else { return }
        editFormula(for: script.brickList[indexPath.row - 1])
    }

    public func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
        guard indexPath.row > 0 else { return }
        editFormula(for: script.brickList[indexPath.row - 1])
    }

    public func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { indexPath.row > 0 }
    public func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row > 0 else { return }
        let brick = script.brickList[indexPath.row - 1]
        _ = script.removeBrick(brick)
        persist()
    }

    public func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { indexPath.row > 0 }
    public func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        guard sourceIndexPath.row > 0, destinationIndexPath.row > 0 else { return }
        var bricks = script.brickList
        let moved = bricks.remove(at: sourceIndexPath.row - 1)
        bricks.insert(moved, at: min(destinationIndexPath.row - 1, bricks.count))
        script.replaceBrickList(bricks)
        persist()
    }
}
