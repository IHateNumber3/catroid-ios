import UIKit
import AVFoundation
import UniformTypeIdentifiers

/// Экран объекта в стиле Pocket Code: три независимые рабочие области.
public final class SpriteViewController: UIViewController, UIDocumentPickerDelegate {
    private let sprite: Sprite
    private let tabs = UIStackView()
    private var tabButtons: [UIButton] = []
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var selectedTab = 0
    private var audioPlayer: AVAudioPlayer?
    private lazy var reorderButton = UIBarButtonItem(title: "Порядок", style: .plain, target: self, action: #selector(toggleScriptReordering))

    public init(sprite: Sprite) { self.sprite = sprite; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: sprite.name)
        let addButton = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addTapped))
        // Keep the navigation controller's native Back button on the left.
        // Reordering belongs on the right, next to Add, never in its place.
        navigationItem.leftBarButtonItem = nil
        let playButton = UIBarButtonItem(image: UIImage(systemName: "play.fill"), style: .plain, target: self, action: #selector(playFromSpriteTapped))
        navigationItem.rightBarButtonItems = [playButton, addButton, reorderButton]
        configureAndroidTabs()
        tabs.translatesAutoresizingMaskIntoConstraints = false
        tableView.translatesAutoresizingMaskIntoConstraints = false
        CatroidMaterial3.style(tableView, grouped: false)
        tableView.backgroundColor = CatroidMaterial3.background
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 84
        tabs.backgroundColor = CatroidMaterial3.surfaceContainer
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tabs)
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            tabs.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabs.heightAnchor.constraint(equalToConstant: 56),
            tableView.topAnchor.constraint(equalTo: tabs.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        refreshTitle()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // A block editor can change formulas, text literals or variable bindings.
        // Rebuild the previews whenever returning to this always-expanded list.
        tableView.reloadData()
        refreshTitle()
    }

    private func refreshTitle() {
        let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
        let counts = [sprite.scriptList.count, sprite.lookList.count, sprite.soundList.count,
                      sprite.userLists.count + projectLists.filter { global in !sprite.userLists.contains(where: { $0.name == global.name }) }.count]
        let count = counts[selectedTab]
        navigationItem.prompt = "\(count)"
    }

    private func configureAndroidTabs() {
        tabs.axis = .horizontal
        tabs.alignment = .fill
        tabs.distribution = .fillEqually
        tabs.spacing = 0
        for (index, item) in [("scripts", "Скрипты"), ("looks", "Образы"), ("sounds", "Звуки"), ("lists", "Списки")].enumerated() {
            let button = UIButton(type: .system)
            button.tag = index
            button.accessibilityLabel = item.1
            button.accessibilityHint = "Открыть вкладку " + item.1.lowercased()
            button.imageView?.contentMode = .scaleAspectFit
            button.addTarget(self, action: #selector(tabChanged(_:)), for: .touchUpInside)
            let indicator = UIView()
            indicator.tag = 9001
            indicator.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(indicator)
            NSLayoutConstraint.activate([
                indicator.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                indicator.trailingAnchor.constraint(equalTo: button.trailingAnchor),
                indicator.bottomAnchor.constraint(equalTo: button.bottomAnchor),
                indicator.heightAnchor.constraint(equalToConstant: 2)
            ])
            tabs.addArrangedSubview(button)
            tabButtons.append(button)
        }
        updateAndroidTabSelection()
    }

    private func updateAndroidTabSelection() {
        let names = ["scripts", "looks", "sounds", "lists"]
        for (index, button) in tabButtons.enumerated() {
            let selected = index == selectedTab
            let tint = selected ? CatroidMaterial3.primary : CatroidMaterial3.onSurfaceVariant
            button.setImage(PocketCodeAndroidAssets.spriteTabIcon(named: names[index], tint: tint), for: .normal)
            button.tintColor = tint
            button.backgroundColor = .clear
            button.accessibilityTraits = selected ? [.button, .selected] : [.button]
            if let indicator = button.viewWithTag(9001) {
                indicator.backgroundColor = selected ? CatroidMaterial3.primary : .clear
            }
        }
    }

    @objc private func playFromSpriteTapped() {
        guard let scene = ProjectManager.shared.currentProject?.sceneList.first(where: {
            $0.spriteList.contains(where: { $0 === sprite })
        }) else {
            showInfo("Сцена не найдена", message: "Не удалось определить сцену этого объекта.")
            return
        }
        ProjectManager.shared.currentlyEditedScene = scene
        ProjectManager.shared.currentSprite = sprite
        StageViewController.launchProject(from: self, currentScene: scene)
    }

    @objc private func tabChanged(_ sender: UIButton) {
        selectedTab = sender.tag
        navigationItem.rightBarButtonItem?.isEnabled = true
        reorderButton.isEnabled = selectedTab == 0
        if selectedTab != 0, tableView.isEditing { tableView.setEditing(false, animated: false) }
        reorderButton.title = "Порядок"
        updateAndroidTabSelection()
        refreshTitle()
        tableView.reloadData()
    }

    @objc private func toggleScriptReordering() {
        guard selectedTab == 0 else { return }
        tableView.setEditing(!tableView.isEditing, animated: true)
        reorderButton.title = tableView.isEditing ? "Готово" : "Порядок"
    }

    @objc private func addTapped() {
        switch selectedTab {
        case 0: addScript()
        case 1:
            let sheet = UIAlertController(title: "Добавить образ", message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Импортировать изображение", style: .default) { [weak self] _ in self?.presentMediaPicker(contentType: .image) })
            sheet.addAction(UIAlertAction(title: "Нарисовать", style: .default) { [weak self] _ in self?.openDrawingEditor() })
            sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItem }
            present(sheet, animated: true)
        case 2: presentMediaPicker(contentType: .audio)
        default: addUserList()
        }
    }

    private func addUserList() {
        guard let project = ProjectManager.shared.currentProject else { showInfo("Нет активного проекта", message: "Сначала открой проект."); return }
        let alert = UIAlertController(title: "Создать список", message: "Выбери область действия списка.", preferredStyle: .alert)
        alert.addTextField { field in field.placeholder = "Имя списка"; field.text = "Список \(self.sprite.userLists.count + project.userLists.count + 1)" }
        alert.addAction(UIAlertAction(title: "Для объекта", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            guard !self.sprite.userLists.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { self.showInfo("Имя уже занято", message: "У объекта уже есть такой список."); return }
            self.sprite.addUserList(UserList(name: name)); self.save()
        })
        alert.addAction(UIAlertAction(title: "Для всего проекта", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            guard !project.userLists.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { self.showInfo("Имя уже занято", message: "В проекте уже есть такой список."); return }
            project.addUserList(UserList(name: name)); self.save()
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel)); present(alert, animated: true)
    }

    private func visibleUserLists() -> [(list: UserList, scope: String, isGlobal: Bool)] {
        let globals = ProjectManager.shared.currentProject?.userLists ?? []
        var result: [(UserList, String, Bool)] = sprite.userLists.map { ($0, "Только этот объект", false) }
        for list in globals where !result.contains(where: { $0.0.name == list.name }) { result.append((list, "Весь проект", true)) }
        return result.map { (list: $0.0, scope: $0.1, isGlobal: $0.2) }
    }

    @objc private func editLookButtonTapped(_ sender: UIButton) {
        guard sprite.lookList.indices.contains(sender.tag) else { return }
        editLook(sprite.lookList[sender.tag])
    }

    private func openDrawingEditor() {
        let editor = SpriteDrawingViewController { [weak self] image in
            guard let self, let scene = ProjectManager.shared.currentlyEditedScene else { return }
            let directory = scene.directory.appendingPathComponent(Constants.imageDirectoryName, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent("Drawing-\(UUID().uuidString).png")
                guard let data = image.pngData() else {
                    throw NSError(domain: "CatroidDrawing", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось подготовить PNG"])
                }
                try data.write(to: destination, options: .atomic)
                let baseName = "Рисунок"
                var lookName = baseName
                var suffix = 2
                while self.sprite.lookList.contains(where: { $0.name.caseInsensitiveCompare(lookName) == .orderedSame }) {
                    lookName = "\(baseName) \(suffix)"
                    suffix += 1
                }
                self.sprite.setLookList(self.sprite.lookList + [LookData(name: lookName, file: destination)])
                self.save()
            } catch {
                self.showInfo("Не удалось сохранить рисунок", message: error.localizedDescription)
            }
        }
        navigationController?.pushViewController(editor, animated: true)
    }

    private func editLook(_ look: LookData) {
        guard let image = UIImage(contentsOfFile: look.file.path),
              let scene = ProjectManager.shared.currentlyEditedScene else {
            showInfo("Образ недоступен", message: "Файл изображения не удалось открыть.")
            return
        }
        let oldFile = look.file
        let editor = SpriteDrawingViewController(initialImage: image) { [weak self] editedImage in
            guard let self else { return }
            let directory = scene.directory.appendingPathComponent(Constants.imageDirectoryName, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent("Edited-\(UUID().uuidString).png")
                guard let data = editedImage.pngData() else {
                    throw NSError(domain: "CatroidDrawing", code: 2, userInfo: [NSLocalizedDescriptionKey: "Не удалось подготовить PNG"])
                }
                try data.write(to: destination, options: .atomic)
                look.setFile(destination)
                look.invalidateThumbnailBitmap()
                look.clearCollisionInformation()
                look.collisionInformation.calculate()
                guard let project = ProjectManager.shared.currentProject else { return }
                if ProjectStore.save(project) {
                    try? FileManager.default.removeItem(at: oldFile)
                    self.tableView.reloadData()
                } else {
                    self.showInfo("Ошибка сохранения", message: "Изменённый образ находится в памяти, но проект не удалось сохранить.")
                }
            } catch {
                self.showInfo("Не удалось сохранить образ", message: error.localizedDescription)
            }
        }
        navigationController?.pushViewController(editor, animated: true)
    }

    private func addScript() {
        let sheet = UIAlertController(title: "Новое событие", message: "Выбери событие Pocket Code для этого объекта.", preferredStyle: .actionSheet)
        let events: [(String, () -> Script)] = [
            ("Когда программа запускается", { StartScript() }),
            ("Когда объект нажат", { WhenScript() }),
            ("Когда экран нажат", { WhenTouchDownScript() }),
            ("Когда объект создан как клон", { WhenClonedScript() }),
            ("Когда объект отскакивает", { WhenBounceOffScript(spriteToBounceOffName: nil) }),
            ("Когда меняется фон", { WhenBackgroundChangesScript() }),
            ("Когда получено сообщение", { BroadcastScript(receivedMessage: nil) }),
            ("Когда условие истинно", { WhenConditionScript(formula: Formula(0)) }),
            ("Когда нажата кнопка геймпада", { WhenGamepadButtonScript(action: "A") }),
            ("Когда обнаружена NFC-метка", { WhenNfcScript(nfcTag: nil) }),
            ("Когда изменился вывод Raspberry Pi", { RaspiInterruptScript(pin: "3", eventValue: "pressed") })
        ]
        for (title, factory) in events {
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                let script = factory()
                script.setParents()
                self.sprite.addScript(script)
                self.save()
            })
        }

        // User-defined bricks also have real receiver events. Offer one receiver
        // for each defined custom block, but don't create duplicate receivers.
        for brick in self.sprite.userDefinedBrickList.compactMap({ $0 as? UserDefinedBrick }) {
            guard self.sprite.getUserDefinedScript(brick.userDefinedBrickID) == nil else { continue }
            let label = brick.getUserDataListAsStrings(.label).first ?? "Пользовательский блок"
            sheet.addAction(UIAlertAction(title: "Когда вызван блок «\(label)»", style: .default) { [weak self] _ in
                guard let self else { return }
                let script = UserDefinedScript(userDefinedBrickID: brick.userDefinedBrickID)
                script.setParents()
                self.sprite.addScript(script)
                self.save()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItem }
        present(sheet, animated: true)
    }

    private func open(_ script: Script) {
        navigationController?.pushViewController(PocketCodeBlockEditorViewController(sprite: sprite, script: script), animated: true)
    }

    private func save() {
        guard let project = ProjectManager.shared.currentProject else { tableView.reloadData(); return }
        if !ProjectStore.save(project) { showInfo("Ошибка сохранения", message: "Изменения пока находятся в памяти и не удалось записать их в проект.") }
        tableView.reloadData()
        refreshTitle()
    }

    private func presentMediaPicker(contentType: UTType) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [contentType], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let source = urls.first,
              let scene = ProjectManager.shared.currentlyEditedScene,
              ProjectManager.shared.currentProject != nil else {
            showInfo("Нет активного проекта", message: "Сначала открой проект и сцену.")
            return
        }

        let isImage = selectedTab == 1
        let directory = scene.directory.appendingPathComponent(
            isImage ? Constants.imageDirectoryName : Constants.soundDirectoryName,
            isDirectory: true
        )
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = uniqueMediaDestination(for: source, in: directory)
            try FileManager.default.copyItem(at: source, to: destination)
            let baseName = destination.deletingPathExtension().lastPathComponent
            if isImage {
                let look = LookData(name: baseName, file: destination)
                sprite.setLookList(sprite.lookList + [look])
            } else {
                let sound = SoundInfo(name: baseName, file: destination)
                sprite.setSoundList(sprite.soundList + [sound])
            }
            save()
        } catch {
            showInfo("Не удалось импортировать файл", message: error.localizedDescription)
        }
    }

    private func uniqueMediaDestination(for source: URL, in directory: URL) -> URL {
        let manager = FileManager.default
        let base = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension
        var candidate = directory.appendingPathComponent(source.lastPathComponent)
        var index = 2
        while manager.fileExists(atPath: candidate.path) {
            let suffix = "_\(index)"
            let filename = ext.isEmpty ? base + suffix : base + suffix + "." + ext
            candidate = directory.appendingPathComponent(filename)
            index += 1
        }
        return candidate
    }

    private func showInfo(_ title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        present(alert, animated: true)
    }
}

extension SpriteViewController: UITableViewDataSource, UITableViewDelegate {
    public func numberOfSections(in tableView: UITableView) -> Int {
        selectedTab == 0 ? max(1, sprite.scriptList.count) : 1
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch selectedTab {
        case 0:
            guard section < sprite.scriptList.count else { return 1 }
            return max(1, sprite.scriptList[section].brickList.count)
        case 1: return sprite.lookList.count
        case 2: return sprite.soundList.count
        default: return visibleUserLists().count
        }
    }

    public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        selectedTab == 0 ? nil : ["", "Образы объекта", "Звуки объекта", "Списки объекта и проекта"][selectedTab]
    }

    public func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard selectedTab == 0, section < sprite.scriptList.count else { return nil }
        let header = UIView()
        header.backgroundColor = .clear
        let background = UIImageView(image: PocketCodeAndroidAssets.eventHeaderBackground(height: 1))
        background.contentMode = .scaleToFill
        background.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(background)
        let title = UILabel()
        title.text = eventName(sprite.scriptList[section])
        title.textColor = .white
        title.font = .systemFont(ofSize: 16, weight: .bold)
        title.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(title)
        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 8),
            background.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -8),
            background.topAnchor.constraint(equalTo: header.topAnchor, constant: 4),
            background.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -2),
            title.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 24),
            title.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -20),
            title.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        return header
    }

    public func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        selectedTab == 0 ? 52 : UITableView.automaticDimension
    }

    public func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard selectedTab == 0, section < sprite.scriptList.count else { return nil }
        let footer = UIView()
        let button = UIButton(type: .system)
        button.setTitle("＋  Добавить блок в этот стек", for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        button.setTitleColor(CatroidMaterial3.primary, for: .normal)
        button.backgroundColor = CatroidMaterial3.surfaceContainer
        button.layer.cornerRadius = 10
        button.tag = section
        button.addTarget(self, action: #selector(addBlockToEvent(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 8),
            button.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -8),
            button.topAnchor.constraint(equalTo: footer.topAnchor, constant: 5),
            button.bottomAnchor.constraint(equalTo: footer.bottomAnchor, constant: -5),
            button.heightAnchor.constraint(equalToConstant: 42)
        ])
        return footer
    }

    public func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        selectedTab == 0 && section < sprite.scriptList.count ? 52 : 0
    }

    @objc private func addBlockToEvent(_ sender: UIButton) {
        let index = sender.tag
        guard index >= 0, index < sprite.scriptList.count else { return }
        let targetScript = sprite.scriptList[index]
        let picker = CatrobatBlockPickerViewController { [weak self, weak targetScript] brick in
            guard let self, let targetScript else { return }
            if brick is ScriptBrick, let eventScript = brick.script {
                eventScript.setParents()
                self.sprite.addScript(eventScript)
                self.save()
                return
            }
            var bricks = targetScript.brickList
            bricks.append(brick)
            targetScript.replaceBrickList(bricks)
            targetScript.setParents()
            self.save()
        }
        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "SpriteAsset")
        cell.backgroundColor = .clear
        cell.contentView.backgroundColor = .clear
        cell.selectionStyle = .none
        var c = cell.defaultContentConfiguration()
        switch selectedTab {
        case 0:
            guard indexPath.section < sprite.scriptList.count else {
                c.text = "Нет скриптов"
                c.secondaryText = "Нажми ＋, чтобы добавить событие"
                c.image = PocketCodeAndroidAssets.spriteTabIcon(named: "scripts", tint: CatroidMaterial3.primary)
                cell.contentConfiguration = c
                return cell
            }
            let script = sprite.scriptList[indexPath.section]
            guard !script.brickList.isEmpty, script.brickList.indices.contains(indexPath.row) else {
                c.text = "Пока нет блоков"
                c.secondaryText = "Добавь первый блок кнопкой под событием"
                c.textProperties.color = CatroidMaterial3.onSurfaceVariant
                cell.contentConfiguration = c
                cell.selectionStyle = .none
                return cell
            }
            let brick = script.brickList[indexPath.row]
            let renderer = PocketCodeBlockEditorViewController(sprite: sprite, script: script)
            let preview = renderer.makeInlineBrickPreview(brick) { [weak self] in
                guard let self,
                      self.sprite.scriptList.indices.contains(indexPath.section),
                      self.sprite.scriptList[indexPath.section].brickList.indices.contains(indexPath.row) else { return }
                let editor = PocketCodeBlockEditorViewController(
                    sprite: self.sprite,
                    script: self.sprite.scriptList[indexPath.section],
                    editingBrickAt: indexPath.row
                )
                self.navigationController?.pushViewController(editor, animated: true)
            }
            preview.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(preview)
            NSLayoutConstraint.activate([
                preview.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 12),
                preview.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12),
                preview.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 4),
                preview.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -4)
            ])
            return cell
        case 1:
            let look = sprite.lookList[indexPath.row]
            c.text = look.name
            c.secondaryText = look.file.lastPathComponent
            c.image = PocketCodeAndroidAssets.spriteTabIcon(named: "looks", tint: CatroidMaterial3.primary)
            if let image = UIImage(contentsOfFile: look.file.path) { c.image = image }
            let editButton = UIButton(type: .system)
            editButton.setImage(UIImage(systemName: "pencil"), for: .normal)
            editButton.accessibilityLabel = "Редактировать образ"
            editButton.tag = indexPath.row
            editButton.addTarget(self, action: #selector(editLookButtonTapped(_:)), for: .touchUpInside)
            cell.accessoryView = editButton
        case 2:
            let sound = sprite.soundList[indexPath.row]
            c.text = sound.name
            c.secondaryText = sound.file.lastPathComponent
            c.image = PocketCodeAndroidAssets.spriteTabIcon(named: "sounds", tint: CatroidMaterial3.primary)
            cell.accessoryType = .none
        default:
            let entry = visibleUserLists()[indexPath.row]
            c.text = entry.list.name
            c.secondaryText = "\(entry.scope) · элементов: \(entry.list.value.count)"
            c.image = PocketCodeAndroidAssets.spriteTabIcon(named: "lists", tint: CatroidMaterial3.primary)
            cell.accessoryType = .none
        }
        cell.contentConfiguration = c
        return cell
    }

    public func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        guard selectedTab == 0, indexPath.section < sprite.scriptList.count else { return false }
        return sprite.scriptList[indexPath.section].brickList.indices.contains(indexPath.row)
    }

    public func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
                          toProposedIndexPath proposedDestinationIndexPath: IndexPath) -> IndexPath {
        guard selectedTab == 0 else { return sourceIndexPath }
        let section = sourceIndexPath.section
        let count = section < sprite.scriptList.count ? sprite.scriptList[section].brickList.count : 0
        return IndexPath(row: min(max(0, proposedDestinationIndexPath.row), max(0, count - 1)), section: section)
    }

    public func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath,
                          to destinationIndexPath: IndexPath) {
        guard selectedTab == 0,
              sourceIndexPath.section == destinationIndexPath.section,
              sprite.scriptList.indices.contains(sourceIndexPath.section) else { return }
        let script = sprite.scriptList[sourceIndexPath.section]
        var bricks = script.brickList
        guard bricks.indices.contains(sourceIndexPath.row),
              destinationIndexPath.row >= 0,
              destinationIndexPath.row < bricks.count else { return }
        let brick = bricks.remove(at: sourceIndexPath.row)
        bricks.insert(brick, at: destinationIndexPath.row)
        script.replaceBrickList(bricks)
        script.setParents()
        if let project = ProjectManager.shared.currentProject { _ = ProjectStore.save(project) }
        refreshTitle()
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch selectedTab {
        case 0:
            guard indexPath.section < sprite.scriptList.count else { return }
            let script = sprite.scriptList[indexPath.section]
            guard script.brickList.indices.contains(indexPath.row) else { return }
            let editor = PocketCodeBlockEditorViewController(
                sprite: sprite, script: script, editingBrickAt: indexPath.row
            )
            navigationController?.pushViewController(editor, animated: true)
        case 1:
            let look = sprite.lookList[indexPath.row]
            guard let image = UIImage(contentsOfFile: look.file.path) else {
                showInfo("Образ недоступен", message: "Файл изображения не удалось открыть.")
                return
            }
            let preview = LookPreviewViewController(image: image, title: look.name)
            navigationController?.pushViewController(preview, animated: true)
        case 2:
            let sound = sprite.soundList[indexPath.row]
            do {
                audioPlayer = try AVAudioPlayer(contentsOf: sound.file)
                audioPlayer?.prepareToPlay()
                audioPlayer?.play()
            } catch {
                showInfo("Звук недоступен", message: error.localizedDescription)
            }
        default:
            let entry = visibleUserLists()[indexPath.row]
            showInfo(entry.list.name, message: "\(entry.scope) · элементов: \(entry.list.value.count)")
        }
    }

    public func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        if selectedTab != 0 { return true }
        guard indexPath.section < sprite.scriptList.count else { return false }
        return sprite.scriptList[indexPath.section].brickList.indices.contains(indexPath.row)
    }

    public func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        switch selectedTab {
        case 0:
            guard indexPath.section < sprite.scriptList.count else { return }
            let script = sprite.scriptList[indexPath.section]
            guard !script.brickList.isEmpty, indexPath.row < script.brickList.count else { return }
            var bricks = script.brickList
            bricks.remove(at: indexPath.row)
            script.replaceBrickList(bricks)
            script.setParents()
        case 1:
            let look = sprite.lookList[indexPath.row]
            var looks = sprite.lookList
            looks.remove(at: indexPath.row)
            sprite.setLookList(looks)
            try? FileManager.default.removeItem(at: look.file)
        case 2:
            let sound = sprite.soundList[indexPath.row]
            var sounds = sprite.soundList
            sounds.remove(at: indexPath.row)
            sprite.setSoundList(sounds)
            try? FileManager.default.removeItem(at: sound.file)
        default:
            let entry = visibleUserLists()[indexPath.row]
            if entry.isGlobal { _ = ProjectManager.shared.currentProject?.removeUserList(entry.list.name) }
            else { sprite.userLists.removeAll { $0 === entry.list } }
        }
        save()
    }

    private func eventName(_ script: Script) -> String {
        if script is StartScript { return "Когда программа запускается" }
        if script is WhenScript { return "Когда объект нажат" }
        if script is WhenTouchDownScript { return "Когда экран нажат" }
        if script is WhenClonedScript { return "Когда объект создан как клон" }
        if let bounce = script as? WhenBounceOffScript {
            return "Когда объект отскакивает от " + (bounce.spriteToBounceOffName ?? "любого объекта")
        }
        if let background = script as? WhenBackgroundChangesScript {
            return "Когда меняется фон" + (background.look.map { ": " + $0.name } ?? "")
        }
        if let broadcast = script as? BroadcastScript {
            let message = broadcast.broadcastMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return message.isEmpty ? "Когда получено сообщение" : "Когда получено сообщение: " + message
        }
        if let condition = script as? WhenConditionScript,
           let brick = condition.scriptBrick as? WhenConditionBrick {
            let value = brick.conditionFormula.root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
            return "Когда условие истинно: " + value
        }
        if let gamepad = script as? WhenGamepadButtonScript {
            return "Когда нажата кнопка геймпада: " + (gamepad.action ?? "не выбрана")
        }
        if let nfc = script as? WhenNfcScript {
            return nfc.matchAll ? "Когда обнаружена любая NFC-метка" :
                "Когда обнаружена NFC-метка: " + (nfc.nfcTag?.name ?? "не выбрана")
        }
        if let raspi = script as? RaspiInterruptScript {
            let value: String
            switch raspi.eventValue {
            case "pressed": value = "высокий уровень"
            case "released": value = "низкий уровень"
            default: value = "состояние не выбрано"
            }
            return "Когда Raspberry Pi: GPIO " + (raspi.pin ?? "не выбран") + " → " + value
        }
        return String(describing: type(of: script)).replacingOccurrences(of: "Script", with: "")
    }

    private func blockName(_ brick: Brick) -> String {
        let name = String(describing: type(of: brick)).replacingOccurrences(of: "Brick", with: "")
        let names = ["MoveNSteps": "Двигаться", "TurnLeft": "Повернуть влево", "TurnRight": "Повернуть вправо",
                     "Wait": "Ждать", "SetX": "Установить X", "SetY": "Установить Y",
                     "ChangeXByN": "Изменить X", "ChangeYByN": "Изменить Y",
                     "Show": "Показать", "Hide": "Скрыть", "Forever": "Всегда",
                     "Repeat": "Повторить", "RepeatUntil": "Повторять до",
                     "IfThenLogicBegin": "Если", "IfLogicBegin": "Если / иначе",
                     "SetSizeTo": "Размер", "ChangeSizeByN": "Изменить размер",
                     "SetTransparency": "Прозрачность", "PenDown": "Перо вниз",
                     "PenUp": "Перо вверх", "SetPenSize": "Размер пера",
                     "Speak": "Сказать", "SpeakAndWait": "Сказать и ждать"]
        return names[name] ?? name
    }
}

/// Просмотр образа объекта в масштабе, с сохранением пропорций исходного файла.
private final class LookPreviewViewController: UIViewController {
    private let image: UIImage
    init(image: UIImage, title: String) {
        self.image = image
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let imageView = UIImageView(image: image)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        view.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            imageView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12)
        ])
    }
}

/// Вертикальный стек настоящих Catrobat-блоков. Блоки остаются объектами модели Script/Brick.
func presentAndroidScenePicker(for brick: AndroidCompatibleBrick,
                                           sprite: Sprite,
                                           from controller: UIViewController,
                                           onChange: @escaping () -> Void) {
    guard let project = ProjectManager.shared.currentProject else { return }
    let isTransition = brick.androidTypeName == "SceneTransitionBrick"
    let currentScene = project.sceneList.first { scene in
        scene.spriteList.contains { $0 === sprite }
    } ?? ProjectManager.shared.currentlyEditedScene
    let scenes = project.sceneList.filter { scene in
        !isTransition || scene !== currentScene
    }

    let selectedKey = isTransition ? "sceneForTransition" : "sceneToStart"
    let selected = brick.catrobatXMLArchive?[child: selectedKey]?.text ?? ""
    let title = isTransition ? "Переключить сцену" : "Запустить сцену"
    let message = scenes.isEmpty
        ? "Других сцен пока нет. Создай новую сцену или отмени выбор."
        : "Выбери сцену проекта."
    let sheet = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
    for scene in scenes {
        let actionTitle = scene.name == selected ? "✓  \(scene.name)" : scene.name
        sheet.addAction(UIAlertAction(title: actionTitle, style: .default) { _ in
            brick.setTargetSceneName(scene.name)
            onChange()
        })
    }
    sheet.addAction(UIAlertAction(title: "Создать новую сцену…", style: .default) { _ in
        let namePrompt = UIAlertController(title: "Новая сцена",
                                           message: "Введи уникальное имя сцены.",
                                           preferredStyle: .alert)
        namePrompt.addTextField { field in
            field.placeholder = "Имя сцены"
            field.autocapitalizationType = .sentences
        }
        namePrompt.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        namePrompt.addAction(UIAlertAction(title: "Создать", style: .default) { _ in
            let name = namePrompt.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty,
                  !project.sceneList.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
                let error = UIAlertController(title: "Невозможно создать сцену",
                                              message: name.isEmpty ? "Имя сцены не может быть пустым." : "Сцена с таким именем уже существует.",
                                              preferredStyle: .alert)
                error.addAction(UIAlertAction(title: "ОК", style: .default))
                controller.present(error, animated: true)
                return
            }
            let newScene = Scene(name: name, project: project)
            let background = Sprite(name: NSLocalizedString("background", value: "Background", comment: ""))
            background.look.zIndex = Constants.zIndexBackground
            newScene.addSprite(background)
            project.addScene(newScene)
            brick.setTargetSceneName(newScene.name)
            onChange()
        })
        controller.present(namePrompt, animated: true)
    })
    sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
    if let popover = sheet.popoverPresentationController {
        popover.sourceView = controller.view
        popover.sourceRect = CGRect(x: controller.view.bounds.midX,
                                    y: controller.view.bounds.midY,
                                    width: 1, height: 1)
    }
    controller.present(sheet, animated: true)
}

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
        CatroidMaterial3.apply(to: self, title: "Скрипт")
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addBlock)),
            UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done))
        ]
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Порядок", style: .plain, target: self, action: #selector(toggleReorder))
        tableView.translatesAutoresizingMaskIntoConstraints = false
        CatroidMaterial3.style(tableView, grouped: false)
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
        let picker = CatrobatBlockPickerViewController { [weak self] brick in
            guard let self else { return }
            self.script.addBrick(brick)
            self.script.setParents()
            self.persist()
        }
        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    private func persist() {
        script.setParents()
        if let project = ProjectManager.shared.currentProject { _ = ProjectStore.save(project) }
        tableView.reloadData()
    }

    private func editFormula(for brick: Brick) {
        guard let formulaBrick = brick as? FormulaBrick else { return }
        if let androidBrick = brick as? AndroidCompatibleBrick,
           ["ShowTextBrick", "ShowTextColorSizeAlignmentBrick"].contains(androidBrick.androidTypeName) {
            editVariableBrick(androidBrick, formulaBrick: formulaBrick)
            return
        }
        let isSpeech = brick is SpeakBrick || brick is SpeakAndWaitBrick
        var fields: [(BrickField, String)] = [(formulaBrick.defaultBrickField, isSpeech ? "Текст" : "Число")]
        if brick is GlideToBrick {
            fields = [(.xDestination, "X"), (.yDestination, "Y"), (.durationInSeconds, "Секунды")]
        } else if brick is PlaceAtBrick {
            fields = [(.xPosition, "X"), (.yPosition, "Y")]
        }
        let alert = UIAlertController(title: blockTitle(brick), message: isSpeech ? "Текст для озвучивания" : "Параметры блока", preferredStyle: .alert)
        for (field, placeholder) in fields {
            alert.addTextField { fieldView in
                fieldView.keyboardType = isSpeech ? .default : .decimalPad
                fieldView.placeholder = placeholder
                fieldView.text = formulaBrick.formulaWithBrickField(field)?.root?.getValue() ?? "0"
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let textFields = alert?.textFields, textFields.count == fields.count else { return }
            for (index, field) in fields.enumerated() {
                let raw = textFields[index].text ?? ""
                if isSpeech {
                    formulaBrick.setFormulaWithBrickField(field.0, Formula(raw))
                } else {
                    guard let value = Double(raw.replacingOccurrences(of: ",", with: ".")) else { return }
                    formulaBrick.setFormulaWithBrickField(field.0, Formula(value))
                }
            }
            self.persist()
        })
        present(alert, animated: true)
    }

    private func editVariableBrick(_ brick: AndroidCompatibleBrick, formulaBrick: FormulaBrick) {
        let showTextColor = brick.androidTypeName == "ShowTextColorSizeAlignmentBrick"
        let current = brick.selectedUserVariable
        let alert = UIAlertController(title: "Переменная для текста", message: "Выбери переменную, значение которой будет показано.", preferredStyle: .actionSheet)
        let projectVariables = ProjectManager.shared.currentProject?.userVariables ?? []
        var availableVariables = sprite.userVariables
        for variable in projectVariables where !availableVariables.contains(where: { $0.name == variable.name }) {
            availableVariables.append(variable)
        }
        for variable in availableVariables {
            alert.addAction(UIAlertAction(title: variable.name, style: .default) { [weak self] _ in
                brick.selectedUserVariable = variable
                self?.persist()
                self?.editVariableBrickFields(brick, formulaBrick: formulaBrick, showTextColor: showTextColor)
            })
        }
        alert.addAction(UIAlertAction(title: "＋ Создать переменную…", style: .default) { [weak self] _ in
            self?.createVariableForShowText(brick, formulaBrick: formulaBrick, showTextColor: showTextColor)
        })
        if let current, !availableVariables.contains(where: { $0 === current }) {
            alert.addAction(UIAlertAction(title: "Использовать текущую: " + current.name, style: .default) { [weak self] _ in
                brick.selectedUserVariable = current
                self?.persist()
                self?.editVariableBrickFields(brick, formulaBrick: formulaBrick, showTextColor: showTextColor)
            })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(alert, animated: true)
    }

    private func createVariableForShowText(_ brick: AndroidCompatibleBrick, formulaBrick: FormulaBrick, showTextColor: Bool) {
        let alert = UIAlertController(title: "Новая переменная", message: "Создай переменную для отображаемого текста.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Имя переменной" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            let variable = UserVariable(name: name)
            self.sprite.addUserVariable(variable)
            brick.selectedUserVariable = variable
            self.persist()
            self.editVariableBrickFields(brick, formulaBrick: formulaBrick, showTextColor: showTextColor)
        })
        present(alert, animated: true)
    }

    private func editVariableBrickFields(_ brick: AndroidCompatibleBrick, formulaBrick: FormulaBrick, showTextColor: Bool) {
        let fields: [(BrickField, String)] = showTextColor
            ? [(.xPosition, "X"), (.yPosition, "Y"), (.size, "Размер")]
            : [(.xPosition, "X"), (.yPosition, "Y")]
        let alert = UIAlertController(title: brick.displayTitle, message: "Показывать значение выбранной переменной.", preferredStyle: .alert)
        for (field, placeholder) in fields {
            alert.addTextField { text in
                text.keyboardType = .decimalPad
                text.placeholder = placeholder
                text.text = formulaBrick.formulaWithBrickField(field)?.root?.getValue() ?? "0"
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if showTextColor {
            alert.addAction(UIAlertAction(title: "Настроить цвет", style: .default) { [weak self, weak alert] _ in
                guard let self, let textFields = alert?.textFields else { return }
                for (index, field) in fields.enumerated() {
                    guard let value = Double((textFields[index].text ?? "").replacingOccurrences(of: ",", with: ".")) else { return }
                    formulaBrick.setFormulaWithBrickField(field.0, Formula(value))
                }
                self.persist()
                DispatchQueue.main.async { [weak self] in self?.openColorFormulaEditor(brick) }
            })
        }
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let textFields = alert?.textFields else { return }
            for (index, field) in fields.enumerated() {
                guard let value = Double((textFields[index].text ?? "").replacingOccurrences(of: ",", with: ".")) else { return }
                formulaBrick.setFormulaWithBrickField(field.0, Formula(value))
            }
            self.persist()
        })
        present(alert, animated: true)
    }

    private func openColorFormulaEditor(_ brick: AndroidCompatibleBrick) {
        let current = brick.formulaWithBrickField(.color)?.root?.getValue() ?? "#FFFFFF"
        let editor = FormulaExpressionEditorViewController(value: current, variables: sprite.userVariables.map(\.name), showsColorPicker: true) { [weak self] value in
            brick.setFormulaWithBrickField(.color, Formula(value))
            self?.persist()
        }
        navigationController?.pushViewController(editor, animated: true)
    }

    private func blockTitle(_ brick: Brick) -> String {
        if brick is GlideToBrick { return "Плавно скользить к координатам" }
        if brick is PlaceAtBrick { return "Перейти к координатам" }
        if brick is MoveNStepsBrick { return "Двигаться на … шагов" }
        if brick is TurnLeftBrick { return "Повернуть влево на …°" }
        if brick is TurnRightBrick { return "Повернуть вправо на …°" }
        if brick is WaitBrick { return "Ждать … секунд" }
        if brick is SetXBrick { return "Установить X в …" }
        if brick is SetYBrick { return "Установить Y в …" }
        if brick is SetRotationStyleBrick { return "Задать стиль вращения" }
        if brick is SetPhysicsObjectTypeBrick { return "Задать тип физики" }
        if brick is SetVariableBrick { return "Задать переменную" }
        if brick is ChangeVariableBrick { return "Изменить переменную" }
        if brick is ReadVariableFromDeviceBrick { return "Считать переменную с устройства" }
        if brick is AddItemToUserListBrick { return "Добавить элемент в список" }
        if brick is DeleteItemOfUserListBrick { return "Удалить элемент списка" }
        if brick is ClearUserListBrick { return "Очистить список" }
        if brick is InsertItemIntoUserListBrick { return "Вставить элемент в список" }
        if brick is ReplaceItemInUserListBrick { return "Заменить элемент списка" }
        if brick is ReadListFromDeviceBrick { return "Считать список с устройства" }
        if brick is WriteListOnDeviceBrick { return "Записать список на устройство" }
        if brick is WriteVariableOnDeviceBrick { return "Записать переменную на устройство" }
        if brick is ChangeXByNBrick { return "Изменить X на …" }
        if brick is ChangeYByNBrick { return "Изменить Y на …" }
        if brick is RepeatBrick { return "Повторить … раз" }
        if brick is RepeatUntilBrick { return "Повторять до условия" }
        if brick is IfLogicBeginBrick { return "Если / иначе" }
        if brick is IfThenLogicBeginBrick { return "Если условие" }
        if brick is ShowBrick { return "Показать" }
        if brick is HideBrick { return "Скрыть" }
        if brick is SetSizeToBrick { return "Установить размер" }
        if brick is ChangeSizeByNBrick { return "Изменить размер" }
        if brick is SetTransparencyBrick { return "Установить прозрачность" }
        if brick is PenDownBrick { return "Опустить перо" }
        if brick is PenUpBrick { return "Поднять перо" }
        if brick is SetPenSizeBrick { return "Размер пера" }
        if brick is PlaySoundBrick { return "Воспроизвести звук" }
        if brick is StopAllSoundsBrick { return "Остановить все звуки" }
        if brick is PlaySoundBrick { return "Воспроизвести звук" }
        if brick is StopAllSoundsBrick { return "Остановить все звуки" }
        if brick is SpeakBrick { return "Сказать" }
        if brick is SpeakAndWaitBrick { return "Сказать и ждать" }
        if brick is ForeverBrick { return "Всегда" }
        return String(describing: type(of: brick)).replacingOccurrences(of: "Brick", with: "")
    }

    private func blockColor(_ brick: Brick) -> UIColor {
        if brick is MoveNStepsBrick || brick is TurnLeftBrick || brick is TurnRightBrick ||
            brick is SetXBrick || brick is SetYBrick || brick is ChangeXByNBrick || brick is ChangeYByNBrick {
            return UIColor(red: 0.25, green: 0.48, blue: 0.82, alpha: 1)
        }
        if brick is WaitBrick || brick is ForeverBrick || brick is RepeatBrick || brick is RepeatUntilBrick {
            return UIColor(red: 0.94, green: 0.62, blue: 0.16, alpha: 1)
        }
        if brick is IfLogicBeginBrick || brick is IfThenLogicBeginBrick {
            return UIColor(red: 0.22, green: 0.62, blue: 0.42, alpha: 1)
        }
        if brick is ShowBrick || brick is HideBrick || brick is SetSizeToBrick || brick is ChangeSizeByNBrick || brick is SetTransparencyBrick {
            return UIColor(red: 0.58, green: 0.38, blue: 0.78, alpha: 1)
        }
        if brick is PenDownBrick || brick is PenUpBrick || brick is SetPenSizeBrick {
            return UIColor(red: 0.08, green: 0.58, blue: 0.58, alpha: 1)
        }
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
            c.text = script is StartScript ? "Когда программа запускается" : "Событие"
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
        if let composite = brick as? CompositeBrick {
            let count = composite.nestedBricks.count + (composite.hasSecondaryList ? composite.secondaryNestedBricks.count : 0)
            c.secondaryText = composite.hasSecondaryList ? "Ветви if / else · \(count) блоков" : "Внутри: \(count) блоков · нажми, чтобы открыть"
            c.secondaryTextProperties.color = UIColor.white.withAlphaComponent(0.82)
        }
        c.textProperties.color = .white
        c.textProperties.font = .systemFont(ofSize: 16, weight: .medium)
        c.image = UIImage(systemName: "circle.grid.2x2.fill")
        c.imageProperties.tintColor = .white
        cell.contentConfiguration = c
        cell.backgroundColor = blockColor(brick)
        cell.layer.cornerRadius = 12
        cell.clipsToBounds = true
        let isSceneSelectionBrick = (brick as? AndroidCompatibleBrick).map {
            ["SceneStartBrick", "SceneTransitionBrick"].contains($0.androidTypeName)
        } ?? false
        cell.accessoryType = brick is FormulaBrick && !isSceneSelectionBrick ? .detailButton : .none
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row > 0 else { return }
        let brick = script.brickList[indexPath.row - 1]
        if let composite = brick as? CompositeBrick {
            openComposite(composite, brick: brick)
        } else if let sceneBrick = brick as? AndroidCompatibleBrick,
                  ["SceneStartBrick", "SceneTransitionBrick"].contains(sceneBrick.androidTypeName) {
            presentAndroidScenePicker(for: sceneBrick, sprite: sprite, from: self) { [weak self] in
                self?.persist()
            }
        } else if let soundBrick = brick as? PlaySoundBrick {
            presentSoundPicker(from: self, sprite: sprite, brick: soundBrick) { [weak self] in self?.persist() }
        } else {
            editFormula(for: brick)
        }
    }

    private func openComposite(_ composite: CompositeBrick, brick: Brick) {
        if let conditional = brick as? IfLogicBeginBrick {
            let sheet = UIAlertController(title: "Условие", message: "Какую ветку редактировать?", preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Если условие истинно", style: .default) { [weak self] _ in
                guard let self else { return }
                self.openNested(title: "Если", get: { conditional.ifBranchBricks },
                                set: { conditional.ifBranchBricks = $0 })
            })
            sheet.addAction(UIAlertAction(title: "Иначе", style: .default) { [weak self] _ in
                guard let self else { return }
                self.openNested(title: "Иначе", get: { conditional.elseBranchBricks },
                                set: { conditional.elseBranchBricks = $0 })
            })
            sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItems?.first }
            present(sheet, animated: true)
        } else {
            openNested(title: blockTitle(brick), get: { composite.nestedBricks },
                       set: { composite.nestedBricks = $0 })
        }
    }

    private func openNested(title: String, get: @escaping () -> [Brick], set: @escaping ([Brick]) -> Void) {
        let editor = NestedBrickStackViewController(title: title, sprite: sprite, getBricks: get, setBricks: set) { [weak self] in
            self?.persist()
        }
        navigationController?.pushViewController(editor, animated: true)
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

/// Общая палитра реальных моделей Catrobat. Фабрики создают полноценные Brick, не UI-заглушки.
enum CatrobatBlockPalette {
    private static let legacyGroups: [(String, [(String, () -> Brick)])] = [
        ("События", [
            // These are the original Pocket Code event-header bricks. The picker
            // routes ScriptBrick selections to Sprite.scriptList, never to brickList.
            ("Когда программа запускается", { WhenStartedBrick() }),
            ("Когда объект нажат", { WhenBrick() }),
            ("Когда экран нажат", { WhenTouchDownBrick() }),
            ("Когда получено сообщение", {
                let message = ProjectManager.shared.currentProject?.broadcastMessageContainer.getBroadcastMessages().first ?? "сообщение1"
                return BroadcastReceiverBrick(script: BroadcastScript(receivedMessage: message))
            }),
            ("Отправить сообщение", {
                let message = ProjectManager.shared.currentProject?.broadcastMessageContainer.getBroadcastMessages().first ?? "сообщение1"
                return BroadcastBrick(message)
            }),
            ("Отправить сообщение и ждать", {
                let message = ProjectManager.shared.currentProject?.broadcastMessageContainer.getBroadcastMessages().first ?? "сообщение1"
                return BroadcastWaitBrick(message)
            }),
            ("Когда условие истинно", { WhenConditionBrick() }),
            ("Когда объект отскакивает", { WhenBounceOffBrick() }),
            ("Когда меняется фон", { WhenBackgroundChangesBrick() }),
            ("Когда объект создан как клон", { WhenClonedBrick() }),
            ("Создать клон", { CloneBrick() }),
            ("Удалить этот клон", { DeleteThisCloneBrick() }),
            ("Когда обнаружена NFC-метка", { WhenNfcBrick() })
        ]),
        ("Движение", [
            ("Плавно скользить к X: 0, Y: 0 за 1 секунду", { GlideToBrick(Formula(0), Formula(0), Formula(1)) }),
            ("Перейти к X: 0, Y: 0", { PlaceAtBrick(Formula(0), Formula(0)) }),
            ("Двигаться на 10 шагов", { MoveNStepsBrick(10) }),
            ("Двигаться назад на 10 шагов", { GoNStepsBackBrick(10) }),
            ("Повернуть влево на 15°", { TurnLeftBrick(15) }),
            ("Повернуть вправо на 15°", { TurnRightBrick(15) }),
            ("Установить направление 90°", { PointInDirectionBrick(90) }),
            ("Перейти на передний план", { ComeToFrontBrick() }),
            ("Установить X в 0", { SetXBrick(0) }),
            ("Установить Y в 0", { SetYBrick(0) }),
            ("Изменить X на 10", { ChangeXByNBrick(10) }),
            ("Изменить Y на 10", { ChangeYByNBrick(10) }),
            ("Если на краю — оттолкнуться", { IfOnEdgeBounceBrick() }),
            ("Задать вращение: во все стороны", { SetRotationStyleBrick(Look.rotationStyleAllAround) }),
            ("Задать вращение: влево / вправо", { SetRotationStyleBrick(Look.rotationStyleLeftRightOnly) }),
            ("Задать вращение: без вращения", { SetRotationStyleBrick(Look.rotationStyleNone) }),
            ("Задать тип физики: динамический", { SetPhysicsObjectTypeBrick(.dynamic) }),
            ("Задать тип физики: неподвижный", { SetPhysicsObjectTypeBrick(.fixed) }),
            ("Задать тип физики: нет", { SetPhysicsObjectTypeBrick(.none) }),
            ("Поворот влево со скоростью", { TurnLeftSpeedBrick(90) }),
            ("Поворот вправо со скоростью", { TurnRightSpeedBrick(90) })
        ]),
        ("Внешний вид", [
            ("Показать", { ShowBrick() }),
            ("Скрыть", { HideBrick() }),
            ("Перейти на передний план", { ComeToFrontBrick() }),
            ("Установить образ №1", { SetLookByIndexBrick(1) }),
            ("Оставить отпечаток", { StampBrick() }),
            ("Очистить графические эффекты", { ClearGraphicEffectBrick() }),
            ("Установить яркость 0", { SetBrightnessBrick(0) }),
            ("Установить цвет 0", { SetColorBrick(0) }),
            ("Установить размер 100%", { SetSizeToBrick(100) }),
            ("Изменить размер на 10%", { ChangeSizeByNBrick(10) }),
            ("Установить прозрачность 0%", { SetTransparencyBrick(0) }),
            ("Изменить яркость на 10", { ChangeBrightnessByNBrick(10) }),
            ("Изменить цвет на 10", { ChangeColorByNBrick(10) }),
            ("Изменить прозрачность на 10", { ChangeTransparencyByNBrick(10) }),
            ("Подумать «Хмм…»", { ThinkBubbleBrick("Хмм…") }),
            ("Подумать 2 секунды", { ThinkForBubbleBrick("Хмм…", 2) })
        ]),
        ("Перо", [
            ("Опустить перо", { PenDownBrick() }),
            ("Поднять перо", { PenUpBrick() }),
            ("Установить размер пера 2", { SetPenSizeBrick(2) }),
            ("Очистить рисунок", { ClearBackgroundBrick() }),
            ("Проложить прямой стежок 5 мм", { RunningStitchBrick(Formula(5)) }),
            ("Закрепить стежок", { SewUpBrick() }),
            ("Остановить вышивание", { StopRunningStitchBrick() })
        ]),
        ("Данные", [
            ("Задать переменную", { SetVariableBrick(0) }),
            ("Изменить переменную на", { ChangeVariableBrick(1) }),
            ("Добавить элемент в список", { AddItemToUserListBrick("Элемент") }),
            ("Удалить элемент списка №", { DeleteItemOfUserListBrick(1) }),
            ("Очистить список", { ClearUserListBrick() }),
            ("Вставить элемент в список", { InsertItemIntoUserListBrick("Элемент", 1) }),
            ("Заменить элемент списка", { ReplaceItemInUserListBrick("Элемент", 1) })
        ]),
        ("Устройство", [
            ("Считать переменную с устройства", { ReadVariableFromDeviceBrick() }),
            ("Записать переменную на устройство", { WriteVariableOnDeviceBrick() }),
            ("Считать список с устройства", { ReadListFromDeviceBrick() }),
            ("Записать список на устройство", { WriteListOnDeviceBrick() }),
            ("Сбросить таймер", { ResetTimerBrick() }),
            ("Вибрировать", { VibrationBrick(1) })
        ]),
        ("Звук и речь", [
            ("Воспроизвести звук объекта", { PlaySoundBrick() }),
            ("Остановить все звуки", { StopAllSoundsBrick() }),
            ("Установить громкость 100%", { SetVolumeToBrick(100) }),
            ("Изменить громкость на 10%", { ChangeVolumeByNBrick(10) }),
            ("Установить темп 120", { SetTempoBrick(120) }),
            ("Изменить темп на 10", { ChangeTempoByNBrick(10) }),
            ("Пауза на 1 долю", { PauseForBeatsBrick(1) }),
            ("Подумать «Хмм…»", { ThinkBubbleBrick("Хмм…") }),
            ("Сказать «Привет!»", { SpeakBrick("Привет!") }),
            ("Сказать и ждать", { SpeakAndWaitBrick("Привет!") })
        ]),
        ("Управление", [
            ("Ждать 1 секунду", { WaitBrick(1000) }),
            ("Ждать завершения действий", { WaitTillIdleBrick() }),
            ("Повторить 5 раз", { RepeatBrick(Formula(5)) }),
            ("Повторять всегда", { ForeverBrick() }),
            ("Повторять до условия", { RepeatUntilBrick(Formula(0)) }),
            ("Ждать до условия", { WaitUntilBrick(Formula(1)) }),
            ("Выйти со сцены", { ExitStageBrick() }),
            ("Запустить сцену", { SceneStartBrick() }),
            ("Переключить сцену", { SceneTransitionBrick() }),
            ("Нота", { NoteBrick() }),
            ("Удалить этот клон", { DeleteThisCloneBrick() })
        ]),
        ("Физика", [
            ("Установить отскок 0.5", { SetBounceBrick(0.5) }),
            ("Установить массу 1", { SetMassBrick(1.0) }),
            ("Установить трение 0.5", { SetFrictionBrick(0.5) })
        ]),
        ("Условия", [
            ("Если условие", { IfThenLogicBeginBrick(Formula(1)) }),
            ("Если / иначе", { IfLogicBeginBrick(Formula(1)) })
        ]),

        ("Роботы и устройства", [
            ("Arduino: цифровой вывод", { ArduinoSendDigitalValueBrick() }),
            ("Raspberry Pi: PWM", { RaspiPwmBrick() }),
            ("Raspberry Pi: цифровой вывод", { RaspiSendDigitalValueBrick() }),
            ("LEGO EV3: повернуть мотор на угол", { LegoEv3MotorTurnAngleBrick() }),
            ("LEGO EV3: воспроизвести тон", { LegoEv3PlayToneBrick() }),
            ("LEGO NXT: воспроизвести тон", { LegoNxtPlayToneBrick() }),
            ("Условие Phiro", { PhiroIfLogicBeginBrick() }),
            ("Условие Raspberry Pi", { RaspiIfLogicBeginBrick() }),
            ("Дрон: аварийная остановка", { DroneEmergencyBrick() }),
            ("Дрон: переворот", { DroneFlipBrick() }),
            ("Дрон: движение назад", { DroneMoveBackwardBrick() }),
            ("Дрон: движение вниз", { DroneMoveDownBrick() }),
            ("Дрон: движение вперёд", { DroneMoveForwardBrick() }),
            ("Дрон: движение влево", { DroneMoveLeftBrick() }),
            ("Дрон: движение вправо", { DroneMoveRightBrick() }),
            ("Дрон: движение вверх", { DroneMoveUpBrick() }),
            ("Дрон: анимация LED", { DronePlayLedAnimationBrick() }),
            ("Дрон: переключить камеру", { DroneSwitchCameraBrick() }),
            ("Дрон: взлёт / посадка", { DroneTakeOffLandBrick() }),
            ("Дрон: поворот влево", { DroneTurnLeftBrick() }),
            ("Дрон: поворот вправо", { DroneTurnRightBrick() }),
            ("Jumping Sumo: анимация", { JumpingSumoAnimationsBrick() }),
            ("Jumping Sumo: звук", { JumpingSumoSoundBrick() }),
            ("Jumping Sumo: высокий прыжок", { JumpingSumoJumpHighBrick() }),
            ("Jumping Sumo: длинный прыжок", { JumpingSumoJumpLongBrick() }),
            ("Jumping Sumo: движение назад", { JumpingSumoMoveBackwardBrick() }),
            ("Jumping Sumo: движение вперёд", { JumpingSumoMoveForwardBrick() }),
            ("Jumping Sumo: без звука", { JumpingSumoNoSoundBrick() }),
            ("Jumping Sumo: поворот влево", { JumpingSumoRotateLeftBrick() }),
            ("Jumping Sumo: поворот вправо", { JumpingSumoRotateRightBrick() }),
            ("Jumping Sumo: снимок", { JumpingSumoTakingPictureBrick() }),
            ("Jumping Sumo: повернуть", { JumpingSumoTurnBrick() })
        ]),
        ("Вышивка", [
            ("Стежок", { StitchBrick() }),
            ("Тройной стежок", { TripleStitchBrick() }),
            ("Зигзагообразный стежок", { ZigZagStitchBrick() })
        ]),
        ("Данные и пользовательские блоки", [
            ("Отчёт", { ReportBrick() })
            // User-defined blocks are supplied dynamically from the current sprite,
            // matching Android's setupUserBricksCategoryList().
        ]),
        ("Тестирование", [
            ("Проверить равенство", { AssertEqualsBrick() }),
            ("Проверить списки", { AssertUserListsBrick() }),
            ("Выбрать список", { ParameterizedBrick() }),
            ("Завершить тесты", { FinishStageBrick() })
        ]),
        ("Камера и сенсоры", [
            ("Камера", { CameraBrick() }),
            ("Выбрать камеру", { ChooseCameraBrick() }),
            ("Вспышка", { FlashBrick() }),
            ("Точка фокусировки камеры", { SetCameraFocusPointBrick() }),
            ("Начать распознавание речи", { StartListeningBrick() }),
            ("Язык распознавания", { SetListeningLanguageBrick() }),
            ("Записать NFC-тег", { SetNfcTagBrick() })
        ]),
        ("Внешний вид и сцены", [
            ("Загрузить фон", { BackgroundRequestBrick() }),
            ("Установить фон", { SetBackgroundBrick() }),
            ("Установить фон и ждать", { SetBackgroundAndWaitBrick() }),
            ("Установить фон по номеру", { SetBackgroundByIndexBrick() }),
            ("Установить фон по номеру и ждать", { SetBackgroundByIndexAndWaitBrick() }),
            ("Установить образ", { SetLookBrick() }),
            ("Следующий образ", { NextLookBrick() }),
            ("Предыдущий образ", { PreviousLookBrick() }),
            ("Запросить образ", { LookRequestBrick() }),
            ("Копировать образ", { CopyLookBrick() }),
            ("Изменить образ", { EditLookBrick() }),
            ("Удалить образ", { DeleteLookBrick() }),
            ("Нарисовать новый образ", { PaintNewLookBrick() }),
            ("Создать клон", { CloneBrick() }),
            ("Перейти к объекту", { GoToBrick() }),
            ("Пройти сквозь", { GoThroughBrick() }),
            ("Указать на объект", { PointToBrick() })
        ]),
        ("Движение и физика", [
            ("Дуга", { ArcBrick() }),
            ("Установить гравитацию", { SetGravityBrick() }),
            ("Установить скорость", { SetVelocityBrick() }),
            ("Нажать в точке", { TapAtBrick() }),
            ("Нажимать заданное время", { TapForBrick() }),
            ("Коснуться и провести", { TouchAndSlideBrick() }),
            ("Цикл по диапазону", { ForVariableFromToBrick() }),
            ("Цикл по элементам списка", { ForItemInUserListBrick() })
        ]),
        ("Текст и речь", [
            ("Спросить", { AskBrick() }),
            ("Спросить голосом", { AskSpeechBrick() }),
            ("Показать речевое облако", { SayBubbleBrick() }),
            ("Показать облако на время", { SayForBubbleBrick() }),
            ("Показать текст", { ShowTextBrick() }),
            ("Текст: цвет, размер и выравнивание", { ShowTextColorSizeAlignmentBrick() }),
            ("Скрыть текст", { HideTextBrick() })
        ]),
        ("Звук и музыка", [
            ("Играть ударные", { PlayDrumForBeatsBrick() }),
            ("Играть ноту", { PlayNoteForBeatsBrick() }),
            ("Воспроизвести звук и ждать", { PlaySoundAndWaitBrick() }),
            ("Воспроизвести звук с задержкой", { PlaySoundAtBrick() }),
            ("Остановить звук", { StopSoundBrick() }),
            ("Выбрать инструмент", { SetInstrumentBrick() })
        ]),
        ("Данные и файлы", [
            ("Импортировать CSV в список", { StoreCSVIntoUserListBrick() }),
            ("Прочитать переменную из файла", { ReadVariableFromFileBrick() }),
            ("Записать переменную в файл", { WriteVariableToFileBrick() }),
            ("Веб-запрос", { WebRequestBrick() }),
            ("Открыть ссылку", { OpenUrlBrick() }),
            ("Параметризованный блок", { ParameterizedBrick() })
        ]),
        ("Эффекты и частицы", [
            ("Затухание частиц", { FadeParticleEffectBrick() }),
            ("Аддитивность частиц", { ParticleEffectAdditivityBrick() }),
            ("Цвет частиц", { SetParticleColorBrick() })
        ]),
        ("Роботы, плоттеры и вышивка", [
            ("Arduino: PWM", { ArduinoSendPWMValueBrick() }),
            ("LEGO EV3: движение мотора", { LegoEv3MotorMoveBrick() }),
            ("LEGO EV3: остановить мотор", { LegoEv3MotorStopBrick() }),
            ("LEGO EV3: светодиод", { LegoEv3SetLedBrick() }),
            ("LEGO NXT: движение мотора", { LegoNxtMotorMoveBrick() }),
            ("LEGO NXT: остановить мотор", { LegoNxtMotorStopBrick() }),
            ("LEGO NXT: повернуть мотор", { LegoNxtMotorTurnAngleBrick() }),
            ("Phiro: назад", { PhiroMotorMoveBackwardBrick() }),
            ("Phiro: вперёд", { PhiroMotorMoveForwardBrick() }),
            ("Phiro: остановить мотор", { PhiroMotorStopBrick() }),
            ("Phiro: звук", { PhiroPlayToneBrick() }),
            ("Phiro: RGB-подсветка", { PhiroRGBLightBrick() }),
            ("Начать резку", { StartCutBrick() }),
            ("Остановить резку", { StopCutBrick() }),
            ("Начать гравировку", { StartEngraveBrick() }),
            ("Остановить гравировку", { StopEngraveBrick() }),
            ("Начать построение", { StartPlotBrick() }),
            ("Остановить построение", { StopPlotBrick() }),
            ("Сохранить построение", { SavePlotBrick() }),
            ("Поделиться построением", { SharePlotBrick() }),
            ("Сохранить лазерный проект", { SaveLaserBrick() }),
            ("Поделиться лазерным проектом", { ShareLaserBrick() }),
            ("Сохранить вышивку", { WriteEmbroideryToFileBrick() }),
            ("Цвет пера", { SetPenColorBrick() }),
            ("Цвет нити", { SetThreadColorBrick() }),

        ]),
        ("Управление скриптами", [
            ("Остановить скрипт", { StopScriptBrick() })
        ])
    ]

    static var groups: [(String, [(String, () -> Brick)])] { buildAndroidGroups() }

    private static func buildAndroidGroups() -> [(String, [(String, () -> Brick)])] {
        let order = [
            "Управление", "Данные", "События", "Движение", "Звук", "Образы", "Устройство", "Перо",
            "Плоттер", "Лазерный резак", "AR.Drone 2.0", "Jumping Sumo", "LEGO NXT", "LEGO EV3",
            "Вышивка", "Phiro", "Arduino", "Chromecast", "Raspberry Pi", "Тестирование", "Ваши блоки"
        ]
        var grouped: [String: [(String, () -> Brick)]] = [:]
        for category in order { grouped[category] = [] }
        var seenTypes = Set<String>()

        for (legacyGroup, items) in legacyGroups {
            for item in items {
                let sample = item.1()
                let typeName = String(describing: type(of: sample))
                guard seenTypes.insert(typeName).inserted else { continue }
                let category = androidCategory(for: sample, legacyGroup: legacyGroup)
                guard !category.isEmpty else { continue }
                grouped[category, default: []].append(item)
            }
        }

        if let sprite = ProjectManager.shared.currentSprite {
            for userBrick in sprite.userDefinedBrickList.compactMap({ $0 as? UserDefinedBrick }) {
                let label = userBrick.getUserDataListAsStrings(.label)
                    .joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let title = label.isEmpty ? "Пользовательский блок" : label
                grouped["Ваши блоки", default: []].append((title, {
                    let callingBrick = UserDefinedBrick(copying: userBrick)
                    callingBrick.setCallingBrick(true)
                    return callingBrick
                }))
            }
        }

        return order.compactMap { category in
            guard let items = grouped[category], !items.isEmpty else { return nil }
            return (category, items)
        }
    }

    static func androidCategory(for brick: Brick, legacyGroup: String) -> String {
        let typeName = (brick as? AndroidCompatibleBrick)?.androidTypeName
            ?? String(describing: type(of: brick))

        // Keep the same category precedence as Android's CategoryBricksFactory:
        // Control is checked before Event, Motion, Sound, Looks, Pen, Data and extensions.
        let controlTypes: Set<String> = [
            "WaitBrick", "NoteBrick", "ForeverBrick", "IfLogicBeginBrick", "IfThenLogicBeginBrick",
            "WaitUntilBrick", "RepeatBrick", "RepeatUntilBrick", "ForVariableFromToBrick",
            "ForItemInUserListBrick", "SceneTransitionBrick", "SceneStartBrick", "PhiroIfLogicBeginBrick",
            "ExitStageBrick", "StopScriptBrick", "WaitTillIdleBrick", "WhenClonedBrick", "CloneBrick",
            "DeleteThisCloneBrick", "SetNfcTagBrick", "BroadcastReceiverBrick", "BroadcastBrick",
            "BroadcastWaitBrick", "TapAtBrick", "TapForBrick", "TouchAndSlideBrick", "OpenUrlBrick"
        ]
        if controlTypes.contains(typeName) { return "Управление" }

        if typeName == "WhenGamepadButtonBrick" { return "Chromecast" }
        if typeName == "WhenRaspiPinChangedBrick" || typeName.hasPrefix("Raspi") { return "Raspberry Pi" }

        let eventTypes: Set<String> = [
            "WhenStartedBrick", "WhenBrick", "WhenTouchDownBrick", "WhenConditionBrick",
            "WhenBounceOffBrick", "WhenBackgroundChangesBrick", "WhenNfcBrick"
        ]
        if eventTypes.contains(typeName) { return "События" }

        let motionTypes: Set<String> = [
            "PlaceAtBrick", "SetXBrick", "SetYBrick", "ChangeXByNBrick", "ChangeYByNBrick",
            "GoToBrick", "IfOnEdgeBounceBrick", "MoveNStepsBrick", "TurnLeftBrick", "TurnRightBrick",
            "PointInDirectionBrick", "PointToBrick", "ArcBrick", "GoThroughBrick", "SetRotationStyleBrick",
            "GlideToBrick", "GoNStepsBackBrick", "ComeToFrontBrick", "SetCameraFocusPointBrick",
            "VibrationBrick", "SetPhysicsObjectTypeBrick", "SetVelocityBrick", "TurnLeftSpeedBrick",
            "TurnRightSpeedBrick", "SetGravityBrick", "SetMassBrick", "SetBounceBrick", "SetFrictionBrick",
            "PhiroMotorMoveForwardBrick", "PhiroMotorMoveBackwardBrick", "PhiroMotorStopBrick",
            "FadeParticleEffectBrick"
        ]
        if motionTypes.contains(typeName) { return "Движение" }

        let soundTypes: Set<String> = [
            "PlaySoundBrick", "PlaySoundAndWaitBrick", "PlaySoundAtBrick", "StopSoundBrick",
            "StopAllSoundsBrick", "SetVolumeToBrick", "ChangeVolumeByNBrick", "SpeakBrick",
            "SpeakAndWaitBrick", "PhiroPlayToneBrick", "AskSpeechBrick", "StartListeningBrick",
            "SetListeningLanguageBrick", "SetInstrumentBrick", "PlayNoteForBeatsBrick",
            "PlayDrumForBeatsBrick", "SetTempoBrick", "ChangeTempoByNBrick", "PauseForBeatsBrick"
        ]
        if soundTypes.contains(typeName) { return "Звук" }

        let looksTypes: Set<String> = [
            "SetLookBrick", "SetLookByIndexBrick", "NextLookBrick", "PreviousLookBrick",
            "SetSizeToBrick", "ChangeSizeByNBrick", "HideBrick", "ShowBrick", "AskBrick",
            "SayBubbleBrick", "SayForBubbleBrick", "ThinkBubbleBrick", "ThinkForBubbleBrick",
            "ShowTextBrick", "ShowTextColorSizeAlignmentBrick", "SetTransparencyBrick",
            "ChangeTransparencyByNBrick", "SetBrightnessBrick", "ChangeBrightnessByNBrick",
            "SetColorBrick", "ChangeColorByNBrick", "ParticleEffectAdditivityBrick", "SetParticleColorBrick",
            "ClearGraphicEffectBrick", "SetBackgroundBrick", "SetBackgroundByIndexBrick",
            "SetBackgroundAndWaitBrick", "SetBackgroundByIndexAndWaitBrick", "CameraBrick",
            "ChooseCameraBrick", "FlashBrick", "LookRequestBrick", "BackgroundRequestBrick",
            "PhiroRGBLightBrick", "PaintNewLookBrick", "EditLookBrick", "CopyLookBrick", "DeleteLookBrick"
        ]
        if looksTypes.contains(typeName) { return "Образы" }

        let penTypes: Set<String> = [
            "PenDownBrick", "PenUpBrick", "SetPenSizeBrick", "SetPenColorBrick", "StampBrick",
            "ClearBackgroundBrick"
        ]
        if penTypes.contains(typeName) { return "Перо" }

        let dataTypes: Set<String> = [
            "SetVariableBrick", "ChangeVariableBrick", "HideTextBrick", "WriteVariableOnDeviceBrick",
            "ReadVariableFromDeviceBrick", "WriteVariableToFileBrick", "ReadVariableFromFileBrick",
            "AddItemToUserListBrick", "DeleteItemOfUserListBrick", "ClearUserListBrick",
            "InsertItemIntoUserListBrick", "ReplaceItemInUserListBrick", "WriteListOnDeviceBrick",
            "ReadListFromDeviceBrick", "StoreCSVIntoUserListBrick", "WebRequestBrick"
        ]
        if dataTypes.contains(typeName) { return "Данные" }

        if typeName == "ResetTimerBrick" { return "Устройство" }

        if typeName.hasPrefix("LegoNxt") { return "LEGO NXT" }
        if typeName.hasPrefix("LegoEv3") { return "LEGO EV3" }
        if typeName.hasPrefix("Drone") { return "AR.Drone 2.0" }
        if typeName.hasPrefix("JumpingSumo") { return "Jumping Sumo" }
        if typeName.hasPrefix("Arduino") { return "Arduino" }
        if typeName.hasPrefix("Phiro") { return "Phiro" }

        if typeName.contains("Laser") || typeName.contains("Engrave") ||
            typeName.contains("StartCut") || typeName.contains("StopCut") { return "Лазерный резак" }
        if typeName.contains("Plot") { return "Плоттер" }
        if typeName.contains("Embroidery") || typeName.contains("Stitch") ||
            typeName.contains("SewUp") || typeName.contains("Thread") { return "Вышивка" }

        if typeName.contains("Assert") || typeName.contains("FinishStage") ||
            typeName.contains("Parameterized") { return "Тестирование" }
        if typeName.contains("UserDefined") || typeName.contains("ReportBrick") ||
            typeName.contains("SetTextBrick") { return "Ваши блоки" }

        // Keep imported/extension bricks visible in a real Pocket Code category.
        switch legacyGroup {
        case "События", "Дополнительные события": return "События"
        case "Движение", "Движение и физика", "Физика": return "Движение"
        case "Внешний вид", "Внешний вид и сцены", "Эффекты и частицы", "Текст и речь": return "Образы"
        case "Перо": return "Перо"
        case "Данные", "Данные и файлы", "Данные и пользовательские блоки": return "Данные"
        case "Устройство", "Камера и сенсоры": return "Устройство"
        case "Звук и речь", "Звук и музыка": return "Звук"
        case "Управление", "Условия", "Управление скриптами": return "Управление"
        case "Вышивка": return "Вышивка"
        case "Роботы и устройства", "Роботы, плоттеры и вышивка": return "Устройство"
        default: return "Устройство"
        }
    }}

/// Редактор вложенного стека. Изменяет тот же массив Brick, который исполняет runtime.
private final class NestedBrickStackViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let sprite: Sprite
    private let getBricks: () -> [Brick]
    private let setBricks: ([Brick]) -> Void
    private let onChange: () -> Void
    private let tableView = UITableView(frame: .zero, style: .plain)

    init(title: String, sprite: Sprite, getBricks: @escaping () -> [Brick],
         setBricks: @escaping ([Brick]) -> Void, onChange: @escaping () -> Void) {
        self.sprite = sprite
        self.getBricks = getBricks
        self.setBricks = setBricks
        self.onChange = onChange
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self)
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addBlock)),
            UIBarButtonItem(title: "Порядок", style: .plain, target: self, action: #selector(toggleReorder))
        ]
        tableView.translatesAutoresizingMaskIntoConstraints = false
        CatroidMaterial3.style(tableView, grouped: false)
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

    @objc private func toggleReorder() {
        tableView.setEditing(!tableView.isEditing, animated: true)
        navigationItem.rightBarButtonItems?.last?.title = tableView.isEditing ? "Готово" : "Порядок"
    }

    @objc private func addBlock() {
        let picker = CatrobatBlockPickerViewController { [weak self] brick in
            guard let self else { return }
            var list = self.getBricks()
            list.append(brick)
            self.setBricks(list)
            self.changed()
        }
        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    private func changed() {
        onChange()
        tableView.reloadData()
    }

    private func title(for brick: Brick) -> String {
        if brick is MoveNStepsBrick { return "Двигаться на … шагов" }
        if brick is TurnLeftBrick { return "Повернуть влево на …°" }
        if brick is TurnRightBrick { return "Повернуть вправо на …°" }
        if brick is WaitBrick { return "Ждать … секунд" }
        if brick is SetXBrick { return "Установить X в …" }
        if brick is SetYBrick { return "Установить Y в …" }
        if brick is ChangeXByNBrick { return "Изменить X на …" }
        if brick is ChangeYByNBrick { return "Изменить Y на …" }
        if brick is RepeatBrick { return "Повторить … раз" }
        if brick is RepeatUntilBrick { return "Повторять до условия" }
        if brick is ForeverBrick { return "Повторять всегда" }
        if brick is IfLogicBeginBrick { return "Если / иначе" }
        if brick is IfThenLogicBeginBrick { return "Если условие" }
        if brick is ShowBrick { return "Показать" }
        if brick is HideBrick { return "Скрыть" }
        if brick is SetSizeToBrick { return "Установить размер" }
        if brick is ChangeSizeByNBrick { return "Изменить размер" }
        if brick is SetTransparencyBrick { return "Установить прозрачность" }
        if brick is PenDownBrick { return "Опустить перо" }
        if brick is PenUpBrick { return "Поднять перо" }
        if brick is SetPenSizeBrick { return "Размер пера" }
        if brick is SpeakBrick { return "Сказать" }
        if brick is SpeakAndWaitBrick { return "Сказать и ждать" }
        if brick is ThinkForBubbleBrick { return "Подумать и ждать" }
        if brick is ThinkBubbleBrick { return "Подумать" }
        if brick is WhenBounceOffBrick { return "Когда объект отскакивает" }
        if brick is BroadcastWaitBrick { return "Отправить сообщение и ждать" }
        if brick is BroadcastBrick { return "Отправить сообщение" }
        if brick is RunningStitchBrick { return "Проложить прямой стежок" }
        if brick is SewUpBrick { return "Закрепить стежок" }
        if brick is StopRunningStitchBrick { return "Остановить вышивание" }
        if brick is PlaySoundBrick { return "Воспроизвести звук" }
        if brick is StopAllSoundsBrick { return "Остановить все звуки" }
        if brick is ResetTimerBrick { return "Сбросить таймер" }
        if brick is VibrationBrick { return "Вибрировать" }
        if brick is StampBrick { return "Оставить отпечаток" }
        if brick is ClearBackgroundBrick { return "Очистить рисунок" }
        return String(describing: type(of: brick)).replacingOccurrences(of: "Brick", with: "")
    }

    private func color(for brick: Brick) -> UIColor {
        if brick is MoveNStepsBrick || brick is TurnLeftBrick || brick is TurnRightBrick ||
            brick is SetXBrick || brick is SetYBrick || brick is ChangeXByNBrick || brick is ChangeYByNBrick {
            return UIColor(red: 0.25, green: 0.48, blue: 0.82, alpha: 1)
        }
        if brick is RepeatBrick || brick is RepeatUntilBrick || brick is ForeverBrick {
            return UIColor(red: 0.92, green: 0.57, blue: 0.16, alpha: 1)
        }
        if brick is IfLogicBeginBrick || brick is IfThenLogicBeginBrick {
            return UIColor(red: 0.22, green: 0.62, blue: 0.42, alpha: 1)
        }
        if brick is ShowBrick || brick is HideBrick || brick is SetSizeToBrick || brick is ChangeSizeByNBrick || brick is SetTransparencyBrick {
            return UIColor(red: 0.58, green: 0.38, blue: 0.78, alpha: 1)
        }
        if brick is PenDownBrick || brick is PenUpBrick || brick is SetPenSizeBrick {
            return UIColor(red: 0.08, green: 0.58, blue: 0.58, alpha: 1)
        }
        if brick is WaitBrick { return UIColor(red: 0.94, green: 0.62, blue: 0.16, alpha: 1) }
        return .secondaryLabel
    }

    private func editBroadcastMessage(_ brick: BroadcastBrick) {
        let alert = UIAlertController(title: title(for: brick), message: "Имя сообщения для других объектов", preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "Например: дверьОткрыта"
            field.text = brick.broadcastMessage
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let value = alert?.textFields?.first?.text, !value.isEmpty else { return }
            brick.broadcastMessage = value
            self.changed()
        })
        present(alert, animated: true)
    }

    private func editFormula(_ brick: FormulaBrick) {
        let field = brick.defaultBrickField
        let current = brick.formulaWithBrickField(field)?.root?.getValue() ?? "0"
        let isSpeech = brick is SpeakBrick || brick is SpeakAndWaitBrick || brick is ThinkForBubbleBrick
        let isTimedThought = brick is ThinkForBubbleBrick
        let alert = UIAlertController(title: title(for: brick), message: isSpeech ? "Текст для реплики" : "Значение формулы", preferredStyle: .alert)
        alert.addTextField { textField in
            textField.keyboardType = isSpeech ? .default : .decimalPad
            textField.placeholder = isSpeech ? "Текст" : "Значение"
            textField.text = current
        }
        if let thought = brick as? ThinkForBubbleBrick {
            alert.addTextField { textField in
                textField.keyboardType = .decimalPad
                textField.placeholder = "Длительность в секундах"
                textField.text = thought.formulaWithBrickField(.durationInSeconds)?.root?.getValue() ?? "2"
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let raw = alert?.textFields?.first?.text else { return }
            if isSpeech {
                brick.setFormulaWithBrickField(field, Formula(raw))
                if isTimedThought, let thought = brick as? ThinkForBubbleBrick,
                   let durationRaw = alert?.textFields?.dropFirst().first?.text,
                   let duration = Double(durationRaw.replacingOccurrences(of: ",", with: ".")) {
                    thought.setFormulaWithBrickField(.durationInSeconds, Formula(duration))
                }
            } else {
                guard let value = Double(raw.replacingOccurrences(of: ",", with: ".")) else { return }
                brick.setFormulaWithBrickField(field, Formula(value))
            }
            self.changed()
        })
        present(alert, animated: true)
    }

    private func openComposite(_ brick: Brick, composite: CompositeBrick) {
        if let conditional = brick as? IfLogicBeginBrick {
            let sheet = UIAlertController(title: "Условие", message: "Выбери ветку.", preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Если истинно", style: .default) { [weak self] _ in
                guard let self else { return }
                self.push(title: "Если", get: { conditional.ifBranchBricks }, set: { conditional.ifBranchBricks = $0 })
            })
            sheet.addAction(UIAlertAction(title: "Иначе", style: .default) { [weak self] _ in
                guard let self else { return }
                self.push(title: "Иначе", get: { conditional.elseBranchBricks }, set: { conditional.elseBranchBricks = $0 })
            })
            sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItems?.first }
            present(sheet, animated: true)
        } else {
            push(title: title(for: brick), get: { composite.nestedBricks }, set: { composite.nestedBricks = $0 })
        }
    }

    private func push(title: String, get: @escaping () -> [Brick], set: @escaping ([Brick]) -> Void) {
        navigationController?.pushViewController(
            NestedBrickStackViewController(title: title, sprite: sprite, getBricks: get, setBricks: set, onChange: onChange),
            animated: true
        )
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { getBricks().count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let brick = getBricks()[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "NestedCatrobatBlock")
        var content = cell.defaultContentConfiguration()
        content.text = title(for: brick)
        content.textProperties.color = .white
        content.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
        if let composite = brick as? CompositeBrick {
            let count = composite.nestedBricks.count + (composite.hasSecondaryList ? composite.secondaryNestedBricks.count : 0)
            content.secondaryText = "Вложено блоков: \(count) · открыть"
            content.secondaryTextProperties.color = UIColor.white.withAlphaComponent(0.82)
        }
        cell.contentConfiguration = content
        cell.backgroundColor = color(for: brick)
        cell.layer.cornerRadius = 12
        cell.clipsToBounds = true
        let isSceneSelectionBrick = (brick as? AndroidCompatibleBrick).map {
            ["SceneStartBrick", "SceneTransitionBrick"].contains($0.androidTypeName)
        } ?? false
        cell.accessoryType = brick is FormulaBrick && !isSceneSelectionBrick
            ? .detailButton
            : (brick is CompositeBrick ? .disclosureIndicator : .none)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let brick = getBricks()[indexPath.row]
        if let composite = brick as? CompositeBrick {
            openComposite(brick, composite: composite)
        } else if let sceneBrick = brick as? AndroidCompatibleBrick,
                  ["SceneStartBrick", "SceneTransitionBrick"].contains(sceneBrick.androidTypeName) {
            presentAndroidScenePicker(for: sceneBrick, sprite: sprite, from: self) { [weak self] in
                self?.changed()
            }
        } else if let soundBrick = brick as? PlaySoundBrick {
            presentSoundPicker(from: self, brick: soundBrick) { [weak self] in self?.changed() }
        } else if let broadcast = brick as? BroadcastBrick {
            editBroadcastMessage(broadcast)
        } else if let formula = brick as? FormulaBrick {
            editFormula(formula)
        }
    }

    func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
        let bricks = getBricks()
        guard indexPath.row < bricks.count, let brick = bricks[indexPath.row] as? FormulaBrick else { return }
        editFormula(brick)
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        var list = getBricks()
        list.remove(at: indexPath.row)
        setBricks(list)
        changed()
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        var list = getBricks()
        let brick = list.remove(at: sourceIndexPath.row)
        list.insert(brick, at: min(destinationIndexPath.row, list.count))
        setBricks(list)
        changed()
    }
}

private final class SpriteDrawingViewController: UIViewController {
    private let onSave: (UIImage) -> Void
    private let canvas = DrawingCanvasView()
    private let sizeSlider = UISlider()
    private let sizeLabel = UILabel()
    private let controls = UIStackView()

    init(onSave: @escaping (UIImage) -> Void) {
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
        title = "Рисовалка"
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Рисовалка")
        canvas.translatesAutoresizingMaskIntoConstraints = false
        canvas.backgroundColor = .white
        canvas.layer.cornerRadius = 12
        canvas.clipsToBounds = true
        canvas.isMultipleTouchEnabled = false
        view.addSubview(canvas)

        let colors: [(String, UIColor)] = [
            ("Чёрный", .black), ("Белый", .white), ("Красный", .systemRed),
            ("Оранжевый", .systemOrange), ("Жёлтый", .systemYellow),
            ("Зелёный", .systemGreen), ("Голубой", .systemTeal),
            ("Синий", .systemBlue), ("Фиолетовый", .systemPurple),
            ("Розовый", .systemPink), ("Коричневый", .brown)
        ]
        let colorMenu = UIMenu(title: "Цвет кисти", children: colors.map { item in
            UIAction(title: item.0, image: UIImage(systemName: "circle.fill")) { [weak self] _ in
                self?.canvas.strokeColor = item.1
                self?.canvas.isEraser = false
                self?.canvas.isFillMode = false
            }
        })

        let colorButton = makeButton("Цвет", action: nil)
        colorButton.menu = colorMenu
        colorButton.showsMenuAsPrimaryAction = true
        let eraserButton = makeButton("Ластик") { [weak self] in
            self?.canvas.isEraser = true
            self?.canvas.isFillMode = false
        }
        let fillButton = makeButton("Заливка") { [weak self] in
            guard let self else { return }
            self.canvas.isFillMode.toggle()
            self.canvas.isEraser = false
        }
        let undoButton = makeButton("Отменить") { [weak self] in self?.canvas.undo() }
        let redoButton = makeButton("Вернуть") { [weak self] in self?.canvas.redo() }
        let clearButton = makeButton("Очистить") { [weak self] in self?.confirmClear() }

        controls.axis = .horizontal
        controls.alignment = .center
        controls.distribution = .fillEqually
        controls.spacing = 6
        controls.translatesAutoresizingMaskIntoConstraints = false
        [colorButton, eraserButton, fillButton, undoButton, redoButton, clearButton].forEach { controls.addArrangedSubview($0) }
        view.addSubview(controls)

        sizeSlider.minimumValue = 1
        sizeSlider.maximumValue = 40
        sizeSlider.value = 7
        sizeSlider.addTarget(self, action: #selector(sizeChanged), for: .valueChanged)
        sizeSlider.translatesAutoresizingMaskIntoConstraints = false
        sizeLabel.text = "Кисть: 7"
        sizeLabel.textColor = .white
        sizeLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        sizeLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sizeSlider)
        view.addSubview(sizeLabel)

        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Сохранить", style: .done,
                                                            target: self, action: #selector(saveDrawing))
        NSLayoutConstraint.activate([
            controls.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            controls.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            controls.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            controls.heightAnchor.constraint(equalToConstant: 42),
            sizeLabel.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 10),
            sizeLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            sizeLabel.widthAnchor.constraint(equalToConstant: 78),
            sizeSlider.centerYAnchor.constraint(equalTo: sizeLabel.centerYAnchor),
            sizeSlider.leadingAnchor.constraint(equalTo: sizeLabel.trailingAnchor, constant: 8),
            sizeSlider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            canvas.topAnchor.constraint(equalTo: sizeSlider.bottomAnchor, constant: 12),
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            canvas.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10)
        ])
    }

    private func makeButton(_ title: String, action: (() -> Void)?) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        button.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        button.layer.cornerRadius = 9
        if let action { button.addAction(UIAction { _ in action() }, for: .touchUpInside) }
        return button
    }

    @objc private func sizeChanged() {
        canvas.lineWidth = CGFloat(sizeSlider.value)
        sizeLabel.text = "Кисть: \(Int(sizeSlider.value))"
    }

    private func confirmClear() {
        let alert = UIAlertController(title: "Очистить холст?", message: "Все штрихи будут удалены.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Очистить", style: .destructive) { [weak self] _ in self?.canvas.clear() })
        present(alert, animated: true)
    }

    @objc private func saveDrawing() {
        guard canvas.bounds.width > 1, canvas.bounds.height > 1 else { return }
        let renderer = UIGraphicsImageRenderer(bounds: canvas.bounds)
        let image = renderer.image { context in
            canvas.layer.render(in: context.cgContext)
        }
        onSave(image)
        navigationController?.popViewController(animated: true)
    }
}

private final class DrawingCanvasView: UIView {
    var strokeColor: UIColor = .black
    var lineWidth: CGFloat = 7
    var isEraser = false
    var isFillMode = false

    private var image: UIImage?
    private var undoImages: [UIImage?] = []
    private var redoImages: [UIImage?] = []
    private var currentPath: UIBezierPath?
    private var currentStrokeColor: UIColor = .black
    private var currentStrokeIsEraser = false

    override func draw(_ rect: CGRect) {
        UIColor.white.setFill()
        UIRectFill(rect)
        image?.draw(in: bounds)
        if let currentPath {
            (currentStrokeIsEraser ? UIColor.white : currentStrokeColor).setStroke()
            currentPath.stroke()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let point = touches.first?.location(in: self) else { return }
        if isFillMode {
            floodFill(at: point)
            return
        }
        let path = UIBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: point)
        currentPath = path
        currentStrokeColor = strokeColor
        currentStrokeIsEraser = isEraser
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let path = currentPath else { return }
        let points = event?.coalescedTouches(for: touch) ?? [touch]
        for sample in points { path.addLine(to: sample.location(in: self)) }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finishStroke() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finishStroke() }

    private func finishStroke() {
        guard let path = currentPath else { return }
        let renderer = UIGraphicsImageRenderer(bounds: bounds)
        let next = renderer.image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            image?.draw(in: bounds)
            (currentStrokeIsEraser ? UIColor.white : currentStrokeColor).setStroke()
            path.stroke()
        }
        pushUndo()
        image = next
        currentPath = nil
        setNeedsDisplay()
    }

    private func pushUndo() {
        undoImages.append(image)
        if undoImages.count > 60 { undoImages.removeFirst() }
        redoImages.removeAll()
    }

    private func floodFill(at point: CGPoint) {
        guard bounds.width > 1, bounds.height > 1,
              let source = renderedImage().cgImage else { return }
        let width = source.width
        let height = source.height
        guard width > 0, height > 0,
              let data = source.dataProvider?.data,
              let input = CFDataGetBytePtr(data) else { return }

        let bytesPerPixel = 4
        let bytesPerRow = source.bytesPerRow
        let totalBytes = height * bytesPerRow
        var pixels = [UInt8](repeating: 0, count: totalBytes)
        for i in 0..<totalBytes { pixels[i] = input[i] }

        let sx = min(width - 1, max(0, Int(point.x / bounds.width * CGFloat(width))))
        let sy = min(height - 1, max(0, Int(point.y / bounds.height * CGFloat(height))))
        let start = sy * bytesPerRow + sx * bytesPerPixel
        let target = (pixels[start], pixels[start + 1], pixels[start + 2], pixels[start + 3])

        let fill = isEraser ? UIColor.white : strokeColor
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        fill.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let replacement: (UInt8, UInt8, UInt8, UInt8) = (
            UInt8(max(0, min(255, Int(red * alpha * 255)))),
            UInt8(max(0, min(255, Int(green * alpha * 255)))),
            UInt8(max(0, min(255, Int(blue * alpha * 255)))),
            UInt8(max(0, min(255, Int(alpha * 255))))
        )
        if target.0 == replacement.0 && target.1 == replacement.1 &&
            target.2 == replacement.2 && target.3 == replacement.3 { return }

        let tolerance = 28
        func matches(_ offset: Int) -> Bool {
            abs(Int(pixels[offset]) - Int(target.0)) <= tolerance &&
            abs(Int(pixels[offset + 1]) - Int(target.1)) <= tolerance &&
            abs(Int(pixels[offset + 2]) - Int(target.2)) <= tolerance &&
            abs(Int(pixels[offset + 3]) - Int(target.3)) <= tolerance
        }

        var queue: [Int] = [sy * width + sx]
        var cursor = 0
        var visited = Set<Int>()
        while cursor < queue.count {
            let index = queue[cursor]
            cursor += 1
            if !visited.insert(index).inserted { continue }
            let x = index % width
            let y = index / width
            let offset = y * bytesPerRow + x * bytesPerPixel
            guard matches(offset) else { continue }
            pixels[offset] = replacement.0
            pixels[offset + 1] = replacement.1
            pixels[offset + 2] = replacement.2
            pixels[offset + 3] = replacement.3
            if x > 0 { queue.append(index - 1) }
            if x + 1 < width { queue.append(index + 1) }
            if y > 0 { queue.append(index - width) }
            if y + 1 < height { queue.append(index + width) }
        }

        guard let colorSpace = source.colorSpace else { return }
        let result: CGImage? = pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(data: baseAddress, width: width, height: height,
                                          bitsPerComponent: source.bitsPerComponent,
                                          bytesPerRow: bytesPerRow, space: colorSpace,
                                          bitmapInfo: source.bitmapInfo.rawValue) else { return nil }
            return context.makeImage()
        }
        guard let result else { return }
        pushUndo()
        image = UIImage(cgImage: result, scale: renderedImage().scale, orientation: .up)
        setNeedsDisplay()
    }

    private func renderedImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(bounds: bounds)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            image?.draw(in: bounds)
            if let currentPath {
                (currentStrokeIsEraser ? UIColor.white : currentStrokeColor).setStroke()
                currentPath.stroke()
            }
        }
    }

    func undo() {
        guard !undoImages.isEmpty else { return }
        redoImages.append(image)
        image = undoImages.removeLast()
        setNeedsDisplay()
    }

    func redo() {
        guard !redoImages.isEmpty else { return }
        undoImages.append(image)
        image = redoImages.removeLast()
        setNeedsDisplay()
    }

    func clear() {
        pushUndo()
        image = nil
        currentPath = nil
        setNeedsDisplay()
    }
}

func presentSoundPicker(from controller: UIViewController, sprite explicitSprite: Sprite? = nil, brick: PlaySoundBrick, onChange: @escaping () -> Void) {
    guard let sprite = explicitSprite ?? ProjectManager.shared.currentSprite else {
        let alert = UIAlertController(title: "Нет объекта", message: "Открой редактор объекта, чтобы выбрать его звук.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        controller.present(alert, animated: true)
        return
    }
    guard !sprite.soundList.isEmpty else {
        let alert = UIAlertController(title: "Нет звуков", message: "Сначала импортируй аудиофайл во вкладке «Звуки».", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        controller.present(alert, animated: true)
        return
    }
    let sheet = UIAlertController(title: "Выбрать звук", message: nil, preferredStyle: .actionSheet)
    sheet.addAction(UIAlertAction(title: "Без звука", style: .destructive) { _ in
        brick.sound = nil
        brick.catrobatXMLArchive?.removeChildren(named: "sound")
        onChange()
    })
    for sound in sprite.soundList {
        sheet.addAction(UIAlertAction(title: sound.name, style: .default) { _ in
            brick.sound = sound
            if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
            let soundNode = brick.catrobatXMLArchive?[child: "sound"]?.deepCopy()
                ?? CatrobatXMLNode(name: "sound")
            CatrobatScriptArchiveCodec.updateArchivedSoundReference(soundNode, selectedSound: sound, in: sprite)
            brick.catrobatXMLArchive?.setChild(soundNode)
            onChange()
        })
    }
    sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
    if let pop = sheet.popoverPresentationController {
        pop.sourceView = controller.view
        pop.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1)
    }
    controller.present(sheet, animated: true)
}
