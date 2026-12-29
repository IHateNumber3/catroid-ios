import UIKit

/// Native iOS implementation of the Android Pocket Code brick-stack editor.
/// The visual language is intentionally puzzle-like: category colors, connected
/// vertical stacks, nested control-flow trays, and large touch targets.
public final class PocketCodeBlockEditorViewController: UIViewController {
    private let sprite: Sprite
    private let script: Script
    private let getBricks: () -> [Brick]
    private let setBricks: ([Brick]) -> Void
    private let isRoot: Bool
    private let singleBrickMode: Bool
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let addButton = UIButton(type: .system)

    public init(sprite: Sprite, script: Script) {
        self.sprite = sprite
        self.script = script
        self.getBricks = { script.brickList }
        self.setBricks = { script.replaceBrickList($0) }
        self.isRoot = true
        self.singleBrickMode = false
        super.init(nibName: nil, bundle: nil)
        self.title = "Скрипт"
    }

    /// Opens settings for one block without collapsing or navigating into its event stack.
    public init(sprite: Sprite, script: Script, editingBrickAt index: Int) {
        self.sprite = sprite
        self.script = script
        self.getBricks = {
            guard script.brickList.indices.contains(index) else { return [] }
            return [script.brickList[index]]
        }
        self.setBricks = { updated in
            var list = script.brickList
            guard list.indices.contains(index) else { return }
            if let brick = updated.first { list[index] = brick }
            else { list.remove(at: index) }
            script.replaceBrickList(list)
        }
        self.isRoot = false
        self.singleBrickMode = true
        super.init(nibName: nil, bundle: nil)
        self.title = "Настройки блока"
    }

    private init(sprite: Sprite, script: Script, title: String,
                 get: @escaping () -> [Brick], set: @escaping ([Brick]) -> Void) {
        self.sprite = sprite
        self.script = script
        self.getBricks = get
        self.setBricks = set
        self.isRoot = false
        self.singleBrickMode = false
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Скрипт")
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done))
        if isRoot {
            navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Переменные", style: .plain, target: self, action: #selector(manageVariables))
        }
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        addButton.setTitle("Добавить блок", for: .normal)
        addButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .bold)
        CatroidMaterial3.stylePrimaryButton(addButton)
        addButton.contentEdgeInsets = UIEdgeInsets(top: 15, left: 20, bottom: 15, right: 20)
        addButton.addTarget(self, action: #selector(addBlock), for: .touchUpInside)
        addButton.isHidden = singleBrickMode
        addButton.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        view.addSubview(addButton)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            scrollView.bottomAnchor.constraint(equalTo: singleBrickMode ? view.safeAreaLayoutGuide.bottomAnchor : addButton.topAnchor, constant: singleBrickMode ? -8 : -10),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -12),
            addButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            addButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            addButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            addButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 54)
        ])
        rebuild()
    }

    @objc private func done() {
        if isRoot { script.setParents() }
        saveProject()
        navigationController?.popViewController(animated: true)
    }

    private enum VariableScope {
        case project
        case sprite
        case multiplayer

        var title: String {
            switch self {
            case .project: return "Для всех акторов, объектов и клонов во всех сценах"
            case .sprite: return "Только для этого актора, объекта или его клонов"
            case .multiplayer: return "Для всех акторов, объектов и клонов на подключённых устройствах (Bluetooth)"
            }
        }
    }

    @objc private func manageVariables() {
        let project = ProjectManager.shared.currentProject
        var variables: [(UserVariable, VariableScope)] = []
        variables.append(contentsOf: (project?.userVariables ?? []).map { ($0, .project) })
        variables.append(contentsOf: sprite.userVariables.map { ($0, .sprite) })
        variables.append(contentsOf: (project?.multiplayerVariables ?? []).map { ($0, .multiplayer) })

        let alert = UIAlertController(title: "Переменные", message: "Выбери область видимости или создай новую переменную.", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "＋ Создать переменную", style: .default) { [weak self] _ in
            self?.createVariable()
        })
        for (variable, scope) in variables {
            alert.addAction(UIAlertAction(title: "\(scope.title): \(variable.name)", style: .destructive) { [weak self] _ in
                guard let self else { return }
                self.removeVariable(variable, scope: scope)
                self.saveProject()
                self.manageVariables()
            })
        }
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        if let pop = alert.popoverPresentationController { pop.barButtonItem = navigationItem.leftBarButtonItem }
        present(alert, animated: true)
    }

    private func removeVariable(_ variable: UserVariable, scope: VariableScope) {
        switch scope {
        case .project:
            _ = ProjectManager.shared.currentProject?.removeUserVariable(variable.name)
        case .sprite:
            sprite.removeUserVariable(variable.name)
        case .multiplayer:
            _ = ProjectManager.shared.currentProject?.removeMultiplayerVariable(variable.name)
        }
    }

    private func createVariable() {
        let alert = UIAlertController(title: "Новая переменная", message: "Введи имя, затем выбери область видимости.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Например, Счёт" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Далее", style: .default) { [weak self, weak alert] _ in
            guard let self,
                  let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return }
            self.presentVariableScopePicker(name: name) { variable in
                self.saveProject()
                self.manageVariables()
            }
        })
        present(alert, animated: true)
    }

    private func presentVariableScopePicker(name: String,
                                            onCreated: ((UserVariable) -> Void)? = nil) {
        guard let project = ProjectManager.shared.currentProject else { return }
        let allNames = project.userVariables + project.multiplayerVariables + sprite.userVariables
        guard !allNames.contains(where: { $0.name == name }) else {
            showFormulaError("Переменная с таким именем уже существует.")
            return
        }

        let sheet = UIAlertController(title: "Где использовать переменную?", message: name, preferredStyle: .actionSheet)
        let choices: [(VariableScope, String)] = [
            (.project, VariableScope.project.title),
            (.sprite, VariableScope.sprite.title),
            (.multiplayer, VariableScope.multiplayer.title)
        ]
        for (scope, title) in choices {
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                let variable = UserVariable(name: name)
                switch scope {
                case .project: _ = project.addUserVariable(variable)
                case .sprite: _ = self.sprite.addUserVariable(variable)
                case .multiplayer: _ = project.addMultiplayerVariable(variable)
                }
                onCreated?(variable)
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func saveProject() {
        if let project = ProjectManager.shared.currentProject {
            _ = ProjectStore.save(project)
        }
    }

    @objc private func eventBrickTapped() {
        let eventBrick = script.scriptBrick
        if let receiver = eventBrick as? BroadcastReceiverBrick {
            editBroadcastReceiverMessage(receiver)
            return
        }
        if let condition = eventBrick as? WhenConditionBrick {
            editFormulaFields(condition)
            return
        }
        if let gamepad = eventBrick as? WhenGamepadButtonBrick {
            editGamepadEvent(gamepad.typedScript)
            return
        }
        if let nfc = eventBrick as? WhenNfcBrick {
            editNfcEvent(nfc.typedScript)
            return
        }
        if let raspi = eventBrick as? WhenRaspiPinChangedBrick {
            editRaspberryPiEvent(raspi.typedScript)
            return
        }
        if let bounce = eventBrick as? WhenBounceOffBrick {
            editBounceEvent(bounce.typedScript)
            return
        }
        if let background = eventBrick as? WhenBackgroundChangesBrick {
            editBackgroundEvent(background)
        }
    }

    private func saveEventSettings() {
        script.setParents()
        saveProject()
        rebuild()
    }

    private func editGamepadEvent(_ gamepad: WhenGamepadButtonScript) {
        let options = ["A", "B", "up", "down", "left", "right"]
        let sheet = UIAlertController(title: "Кнопка геймпада", message: "Выбери кнопку, которая запускает скрипт.", preferredStyle: .actionSheet)
        for option in options {
            sheet.addAction(UIAlertAction(title: option, style: .default) { [weak self] _ in
                guard let self else { return }
                gamepad.action = option
                self.saveEventSettings()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func editNfcEvent(_ nfc: WhenNfcScript) {
        let sheet = UIAlertController(title: "NFC-метка", message: "Выбери любую метку или конкретную метку объекта.", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Любая NFC-метка", style: .default) { [weak self] _ in
            guard let self else { return }
            nfc.matchAll = true
            nfc.nfcTag = nil
            self.saveEventSettings()
        })
        for tag in sprite.nfcTagList {
            sheet.addAction(UIAlertAction(title: tag.name.isEmpty ? tag.nfcTagUid : tag.name, style: .default) { [weak self] _ in
                guard let self else { return }
                nfc.nfcTag = tag
                nfc.matchAll = false
                self.saveEventSettings()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func editBounceEvent(_ bounce: WhenBounceOffScript) {
        let scene = ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
        let sheet = UIAlertController(title: "Столкновение", message: "Выбери объект или любое препятствие.", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Любой объект или край", style: .default) { [weak self] _ in
            guard let self else { return }
            bounce.spriteToBounceOffName = nil
            self.saveEventSettings()
        })
        for target in scene?.spriteList ?? [] {
            sheet.addAction(UIAlertAction(title: target.name, style: .default) { [weak self] _ in
                guard let self else { return }
                bounce.restoreSpriteToBounceOffName(target.name)
                if let scene { bounce.updateSpriteToCollideWith(scene: scene) }
                self.saveEventSettings()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func editBackgroundEvent(_ brick: WhenBackgroundChangesBrick) {
        let scene = ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
        let looks = scene?.backgroundSprite?.lookList ?? []
        let sheet = UIAlertController(title: "Изменение фона", message: "Выбери фон, который запускает скрипт.", preferredStyle: .actionSheet)
        if looks.isEmpty {
            sheet.message = "Сначала добавь образ объекту «Фон», затем выбери его здесь."
        }
        for look in looks {
            sheet.addAction(UIAlertAction(title: look.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.look = look
                self.saveEventSettings()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func editRaspberryPiEvent(_ raspi: RaspiInterruptScript) {
        // Match RaspberryPiService's legacy GPIO list when no board revision
        // has been configured in this iOS build; retain an imported pin if needed.
        var pins = [3, 5, 7, 8, 10, 11, 12, 13, 15, 16, 18, 19, 21, 22, 23, 24, 26]
        if let currentPin = Int(raspi.pin ?? ""), !pins.contains(currentPin) {
            pins.append(currentPin)
            pins.sort()
        }
        let pinSheet = UIAlertController(title: "Raspberry Pi GPIO", message: "Выбери контакт.", preferredStyle: .actionSheet)
        for pin in pins {
            pinSheet.addAction(UIAlertAction(title: String(pin), style: .default) { [weak self] _ in
                guard let self else { return }
                raspi.pin = String(pin)
                self.saveProject()
                self.editRaspberryPiEventValue(raspi)
            })
        }
        pinSheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = pinSheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(pinSheet, animated: true)
    }

    private func editRaspberryPiEventValue(_ raspi: RaspiInterruptScript) {
        let sheet = UIAlertController(title: "Состояние GPIO", message: "Выбери состояние контакта.", preferredStyle: .actionSheet)
        for (value, title) in [("pressed", "Высокий уровень"), ("released", "Низкий уровень")] {
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                raspi.eventValue = value
                self.saveEventSettings()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func editBroadcastReceiverMessage(_ receiver: BroadcastReceiverBrick) {
        let project = ProjectManager.shared.currentProject
        project?.broadcastMessageContainer.update()
        var messages = project?.broadcastMessageContainer.getBroadcastMessages() ?? []
        if let current = receiver.broadcastMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
           !current.isEmpty, !messages.contains(current) {
            messages.append(current)
        }

        let sheet = UIAlertController(
            title: "Получено сообщение",
            message: "Выбери сообщение, которое запускает этот скрипт.",
            preferredStyle: .actionSheet
        )
        for message in messages.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
            let selected = receiver.broadcastMessage == message
            sheet.addAction(UIAlertAction(title: (selected ? "✓ " : "") + message, style: .default) { [weak self] _ in
                self?.saveBroadcastReceiverMessage(message, for: receiver)
            })
        }
        sheet.addAction(UIAlertAction(title: "＋ Ввести другое сообщение…", style: .default) { [weak self] _ in
            self?.promptForBroadcastReceiverMessage(receiver)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func promptForBroadcastReceiverMessage(_ receiver: BroadcastReceiverBrick) {
        let alert = UIAlertController(title: "Новое сообщение", message: nil, preferredStyle: .alert)
        alert.addTextField {
            $0.placeholder = "Например, Старт"
            $0.text = receiver.broadcastMessage ?? ""
            $0.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let value = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !value.isEmpty else { return }
            self.saveBroadcastReceiverMessage(value, for: receiver)
        })
        present(alert, animated: true)
    }

    private func saveBroadcastReceiverMessage(_ message: String, for receiver: BroadcastReceiverBrick) {
        receiver.broadcastMessage = message
        if script.catrobatXMLArchive == nil {
            script.catrobatXMLArchive = CatrobatXMLNode(name: "script")
        }
        script.catrobatXMLArchive?.setText(message, forChild: "receivedMessage")
        script.setParents()
        saveProject()
        rebuild()
    }

    private func editBroadcastMessage(_ brick: BroadcastBrick) {
        let alert = UIAlertController(
            title: brick is BroadcastWaitBrick ? "Отправить сообщение и ждать" : "Отправить сообщение",
            message: "Выбери или введи имя сообщения. Получатели с таким же именем запустятся.",
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "Например, Старт"
            $0.text = brick.broadcastMessage
            $0.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let value = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            brick.broadcastMessage = value
            if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
            brick.catrobatXMLArchive?.setText(value, forChild: "broadcastMessage")
            self.script.setParents()
            self.saveProject()
            self.rebuild()
        })
        present(alert, animated: true)
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach { stack.removeArrangedSubview($0); $0.removeFromSuperview() }
        if isRoot {
            // Render the script trigger as a real Android-skinned event brick,
            // not as a rounded decorative label.
            let eventBrick = script.scriptBrick
            let eventDetail = eventDescription(for: eventBrick)
            let eventFormula = eventBrick as? FormulaBrick
            let eventFormulaFields = eventFormula.map { formulaFields(for: $0) } ?? []
            let eventFieldValues: [String] = {
                if let formula = eventFormula {
                    return eventFormulaFields.map {
                        formula.getFormulaWithBrickField($0).root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
                    }
                }
                if let receiver = eventBrick as? BroadcastReceiverBrick {
                    return [receiver.broadcastMessage ?? ""]
                }
                if let background = eventBrick as? WhenBackgroundChangesBrick {
                    return [background.look?.name ?? "Добавить фон…"]
                }
                if let bounce = eventBrick as? WhenBounceOffBrick {
                    return [bounce.typedScript.spriteToBounceOffName ?? "любой объект или край"]
                }
                if let gamepad = eventBrick as? WhenGamepadButtonBrick {
                    return [gamepad.typedScript.action ?? "A"]
                }
                if let nfc = eventBrick as? WhenNfcBrick {
                    return [nfc.typedScript.matchAll ? "all" : (nfc.typedScript.nfcTag?.name ?? "Выбрать метку")]
                }
                if let raspi = eventBrick as? WhenRaspiPinChangedBrick {
                    let level: String
                    switch raspi.typedScript.eventValue {
                    case "pressed": level = "high"
                    case "released": level = "low"
                    default: level = "Выбрать состояние"
                    }
                    return [raspi.typedScript.pin ?? "Выбрать контакт", level]
                }
                return []
            }()
            let eventFieldChanged: ((Int, String) -> Void)? = eventFormula.map { formula in
                { [weak self] index, value in
                    guard let self, eventFormulaFields.indices.contains(index) else { return }
                    do {
                        let parsed = try parseFormulaExpression(value)
                        formula.setFormulaWithBrickField(eventFormulaFields[index], parsed)
                        self.script.setParents()
                        self.saveProject()
                        self.rebuild()
                    } catch {
                        self.showFormulaError(error.localizedDescription)
                    }
                }
            }
            let eventLayout = androidLayoutName(for: eventBrick).flatMap {
                PocketCodeAndroidLayoutRenderer.makeView(layoutName: $0, title: "Как только",
                                                           detail: eventDetail, fieldValues: eventFieldValues,
                                                           category: "События", onFieldChanged: eventFieldChanged)
            }
            let event = PocketCodeBrickCard(
                title: "Как только",
                detail: eventDetail,
                color: PocketCodeAndroidAssets.brickTint(for: "События") ?? CatroidMaterial3.secondary,
                isControl: false,
                androidBackground: PocketCodeAndroidAssets.eventHeaderBackground(
                    height: androidHeight(for: eventBrick) > 72 ? 2 : 1
                ) ?? androidBackground(for: eventBrick),
                minimumHeight: androidHeight(for: eventBrick),
                layoutContent: eventLayout
            )
            event.isAccessibilityElement = true
            event.accessibilityLabel = "Как только, событие: \(eventDescription(for: eventBrick))"
            if eventBrick is BroadcastReceiverBrick || eventBrick is WhenConditionBrick ||
                eventBrick is WhenGamepadButtonBrick || eventBrick is WhenNfcBrick ||
                eventBrick is WhenRaspiPinChangedBrick || eventBrick is WhenBounceOffBrick ||
                eventBrick is WhenBackgroundChangesBrick {
                event.addTarget(self, action: #selector(eventBrickTapped), for: .touchUpInside)
            }
            stack.addArrangedSubview(event)
        }
        let bricks = getBricks()
        if bricks.isEmpty {
            let hint = UILabel()
            hint.text = "Добавь блоки снизу — они появятся здесь в виде соединённого стека."
            hint.textColor = UIColor.white.withAlphaComponent(0.65)
            hint.numberOfLines = 0
            hint.textAlignment = .center
            hint.font = .systemFont(ofSize: 15)
            hint.heightAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
            stack.addArrangedSubview(hint)
        }
        for (index, brick) in bricks.enumerated() {
            stack.addArrangedSubview(makeBrickRow(brick, index: index))
        }
        if isRoot {
            // Every event stack has an explicit visual terminator, matching
            // the Android script-stack presentation.
            let end = PocketCodeBrickCard(
                title: "Конец",
                detail: "",
                color: PocketCodeAndroidAssets.brickTint(for: "События") ?? CatroidMaterial3.secondary,
                isControl: false,
                androidBackground: PocketCodeAndroidAssets.brickBackground(for: "События"),
                minimumHeight: 38
            )
            end.isUserInteractionEnabled = false
            end.accessibilityLabel = "Конец события"
            stack.addArrangedSubview(end)
        }
    }

    private func eventDescription(for brick: Brick) -> String {
        if brick is WhenStartedBrick { return "программа запускается" }
        if let background = brick as? WhenBackgroundChangesBrick {
            return background.look.map { "фон меняется на: \($0.name)" } ?? "фон для события не выбран"
        }
        if brick is WhenClonedBrick { return "объект создан как клон" }
        if brick is WhenTouchDownBrick { return "нажата сцена" }
        if brick is WhenBounceOffBrick {
            let name = (brick as? WhenBounceOffBrick)?.typedScript.spriteToBounceOffName
            return name.map { "столкновение с объектом: \($0)" } ?? "столкновение с любым объектом или краем"
        }
        if let receiver = brick as? BroadcastReceiverBrick {
            let message = receiver.broadcastMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return message.isEmpty ? "получено сообщение · нажми, чтобы выбрать" : "получено сообщение: \(message)"
        }
        if let condition = brick as? WhenConditionBrick {
            let value = condition.conditionFormula.root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
            return "условие: \(value)"
        }
        if let gamepad = brick as? WhenGamepadButtonBrick {
            return "кнопка геймпада: \(gamepad.typedScript.action ?? "не выбрана")"
        }
        if let nfc = brick as? WhenNfcBrick {
            return nfc.typedScript.matchAll ? "любая NFC-метка" :
                "NFC-метка: \(nfc.typedScript.nfcTag?.name ?? "не выбрана")"
        }
        if let raspi = brick as? WhenRaspiPinChangedBrick {
            let value: String
            switch raspi.typedScript.eventValue {
            case "pressed": value = "высокий уровень"
            case "released": value = "низкий уровень"
            default: value = "состояние не выбрано"
            }
            return "GPIO \(raspi.typedScript.pin ?? "не выбран") → \(value)"
        }
        if brick is WhenBrick { return "объект нажат" }
        return title(for: brick)
    }

    private func makeBrickRow(_ brick: Brick, index: Int) -> UIView {
        let wrapper = UIStackView()
        wrapper.axis = .vertical
        wrapper.spacing = 2
        wrapper.isLayoutMarginsRelativeArrangement = true
        wrapper.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 5, right: 0)

        let brickTitle = title(for: brick)
        let brickDetail = detail(for: brick)
        let brickCategory = androidCategory(for: brick) ?? "Движение"
        let brickFieldValues: [String] = {
            if let formula = brick as? FormulaBrick {
                return formulaFields(for: formula).map { formula.getFormulaWithBrickField($0).root.map { FormulaExpressionParser.string(from: $0) } ?? "0" }
            }
            if let broadcast = brick as? BroadcastBrick { return [broadcast.broadcastMessage] }
            return []
        }()
        let brickFieldChanged: ((Int, String) -> Void)?
        if let formula = brick as? FormulaBrick {
            let keys = formulaFields(for: formula)
            brickFieldChanged = { [weak self] index, value in
                guard let self, keys.indices.contains(index) else { return }
                do {
                    let parsed = try self.parseFormulaExpression(value, for: formula)
                    formula.setFormulaWithBrickField(keys[index], parsed)
                    self.script.setParents()
                    self.saveProject()
                    self.rebuild()
                } catch {
                    self.showFormulaError(error.localizedDescription)
                }
            }
        } else {
            brickFieldChanged = nil
        }
        let androidLayout = androidLayoutName(for: brick)
        let layoutContent = androidLayout.flatMap {
            PocketCodeAndroidLayoutRenderer.makeView(layoutName: $0, title: brickTitle,
                                                       detail: brickDetail, fieldValues: brickFieldValues,
                                                       category: brickCategory, onFieldChanged: brickFieldChanged)
        }
        let card = PocketCodeBrickCard(title: brickTitle,
                                       detail: brickDetail,
                                       color: color(for: brick),
                                       isControl: brick is CompositeBrick,
                                       androidBackground: androidBackground(for: brick),
                                       minimumHeight: androidHeight(for: brick),
                                       layoutContent: layoutContent)
        card.tag = index
        card.isUserInteractionEnabled = true
        card.isAccessibilityElement = true
        card.addTarget(self, action: #selector(brickTapped(_:)), for: .touchUpInside)
        wrapper.addArrangedSubview(card)
        if let placementButton = visualPlacementButton(for: brick) {
            wrapper.addArrangedSubview(placementButton)
        }

        if let composite = brick as? CompositeBrick {
            let nested = makeNestedContainer(composite.nestedBricks, owner: brick, branchTitle: "Вложенные блоки")
            wrapper.addArrangedSubview(nested)
            if composite.hasSecondaryList {
                let secondary = makeNestedContainer(composite.secondaryNestedBricks, owner: brick, branchTitle: "Иначе")
                wrapper.addArrangedSubview(secondary)
            }
        }

        if !singleBrickMode {
            let reorder = UIStackView()
            reorder.axis = .horizontal
            reorder.distribution = .equalSpacing
            let up = reorderButton("↑", enabled: index > 0) { [weak self] in self?.moveBrick(from: index, by: -1) }
            let down = reorderButton("↓", enabled: index < getBricks().count - 1) { [weak self] in self?.moveBrick(from: index, by: 1) }
            let remove = reorderButton("Удалить", enabled: true) { [weak self] in self?.removeBrick(at: index) }
            reorder.addArrangedSubview(up)
            reorder.addArrangedSubview(down)
            reorder.addArrangedSubview(remove)
            wrapper.addArrangedSubview(reorder)
        }
        return wrapper
    }

    /// Builds nested stacks with the same full block renderer, recursively.
    private func makeNestedContainer(_ bricks: [Brick], owner: Brick, branchTitle: String) -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.spacing = 3
        container.isLayoutMarginsRelativeArrangement = true
        container.layoutMargins = UIEdgeInsets(top: 8, left: 22, bottom: 8, right: 8)
        container.backgroundColor = CatroidMaterial3.surface.withAlphaComponent(0.72)
        container.layer.cornerRadius = 12

        let heading = UILabel()
        heading.text = branchTitle
        heading.textColor = CatroidMaterial3.onSurface
        heading.font = .systemFont(ofSize: 12, weight: .semibold)
        container.addArrangedSubview(heading)

        for child in bricks {
            container.addArrangedSubview(makeNestedBrickRow(child))
        }

        let add = reorderButton("＋ Добавить блок", enabled: true) { [weak self, weak owner] in
            guard let self, let owner, let composite = owner as? CompositeBrick else { return }
            self.openNested(owner, composite: composite, secondary: branchTitle == "Иначе")
        }
        container.addArrangedSubview(add)

        let end = UILabel()
        end.text = "  ⤷  Конец вложенного блока"
        end.textColor = UIColor.white.withAlphaComponent(0.8)
        end.font = .systemFont(ofSize: 12, weight: .semibold)
        end.backgroundColor = color(for: owner).withAlphaComponent(0.75)
        end.layer.cornerRadius = 9
        end.clipsToBounds = true
        end.heightAnchor.constraint(equalToConstant: 28).isActive = true
        container.addArrangedSubview(end)
        return container
    }

    /// A nested brick uses the same title, formula fields, Android layout and settings dispatch as a root brick.
    private func makeNestedBrickRow(_ brick: Brick) -> UIView {
        let wrapper = UIStackView()
        wrapper.axis = .vertical
        wrapper.spacing = 2

        let values: [String] = {
            if let formula = brick as? FormulaBrick {
                return formulaFields(for: formula).map {
                    formula.getFormulaWithBrickField($0).root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
                }
            }
            if let broadcast = brick as? BroadcastBrick { return [broadcast.broadcastMessage] }
            return []
        }()
        let changed: ((Int, String) -> Void)?
        if let formula = brick as? FormulaBrick {
            let keys = formulaFields(for: formula)
            changed = { [weak self] index, value in
                guard let self, keys.indices.contains(index) else { return }
                do {
                    let parsed = try self.parseFormulaExpression(value, for: formula)
                    formula.setFormulaWithBrickField(keys[index], parsed)
                    self.script.setParents()
                    self.saveProject()
                    self.rebuild()
                } catch {
                    self.showFormulaError(error.localizedDescription)
                }
            }
        } else {
            changed = nil
        }
        let layout = androidLayoutName(for: brick).flatMap {
            PocketCodeAndroidLayoutRenderer.makeView(layoutName: $0, title: title(for: brick),
                detail: detail(for: brick), fieldValues: values,
                category: androidCategory(for: brick) ?? "Движение", onFieldChanged: changed)
        }
        let card = PocketCodeBrickCard(title: title(for: brick), detail: detail(for: brick),
            color: color(for: brick), isControl: brick is CompositeBrick,
            androidBackground: androidBackground(for: brick),
            minimumHeight: androidHeight(for: brick), layoutContent: layout)
        card.accessibilityHint = "Вложенный блок"
        card.accessibilityIdentifier = String(describing: brick.brickID)
        card.addAction(UIAction { [weak self] _ in self?.handleNestedBrickTap(brick) }, for: .touchUpInside)
        wrapper.addArrangedSubview(card)
        if let placementButton = visualPlacementButton(for: brick) {
            wrapper.addArrangedSubview(placementButton)
        }

        if let composite = brick as? CompositeBrick {
            wrapper.addArrangedSubview(makeNestedContainer(composite.nestedBricks, owner: brick, branchTitle: "Вложенные блоки"))
            if composite.hasSecondaryList {
                wrapper.addArrangedSubview(makeNestedContainer(composite.secondaryNestedBricks, owner: brick, branchTitle: "Иначе"))
            }
        }
        return wrapper
    }

    private func visualPlacementButton(for brick: Brick) -> UIButton? {
        guard let formula = brick as? FormulaBrick,
              let fields = visualPlacementFields(for: formula) else { return nil }
        return reorderButton("Разместить визуально", enabled: true) { [weak self] in
            self?.openVisualPlacement(for: formula, xField: fields.x, yField: fields.y)
        }
    }

    private func visualPlacementFields(for brick: FormulaBrick) -> (x: AnyHashable, y: AnyHashable)? {
        let fields = formulaFields(for: brick)
        func rawName(_ field: AnyHashable) -> String? {
            (field.base as? BrickField)?.rawValue
                ?? (field.base as? AndroidBrickFormulaField)?.rawValue
                ?? (field.base as? InputFormulaField)?.input
        }
        let xField = fields.first {
            let name = rawName($0)
            return name == "X_POSITION" || name == "X_DESTINATION"
        }
        let yField = fields.first {
            let name = rawName($0)
            return name == "Y_POSITION" || name == "Y_DESTINATION"
        }
        guard let xField, let yField,
              brick.getFormulaWithBrickField(xField).isNumber(),
              brick.getFormulaWithBrickField(yField).isNumber() else { return nil }
        return (xField, yField)
    }

    private func openVisualPlacement(for brick: FormulaBrick, xField: AnyHashable, yField: AnyHashable) {
        guard let scene = ProjectManager.shared.currentlyEditedScene else { return }
        let xText = brick.getFormulaWithBrickField(xField).root?.getValue() ?? "0"
        let yText = brick.getFormulaWithBrickField(yField).root?.getValue() ?? "0"
        let initialX = Int((Double(xText.replacingOccurrences(of: ",", with: ".")) ?? 0).rounded())
        let initialY = Int((Double(yText.replacingOccurrences(of: ",", with: ".")) ?? 0).rounded())

        let preview: VisualPlacementViewController.Preview
        if let compatible = brick as? AndroidCompatibleBrick,
           ["ShowTextBrick", "ShowTextColorSizeAlignmentBrick"].contains(compatible.androidTypeName) {
            let text = compatible.selectedUserVariable.map { String(describing: $0.value) } ?? "Текст"
            preview = .text(text)
        } else {
            preview = .sprite(sprite)
        }

        let editor = VisualPlacementViewController(
            scene: scene,
            sprite: sprite,
            initialX: initialX,
            initialY: initialY,
            preview: preview
        ) { [weak self] x, y in
            guard let self else { return }
            brick.setFormulaWithBrickField(xField, Formula(Double(x)))
            brick.setFormulaWithBrickField(yField, Formula(Double(y)))
            self.script.setParents()
            self.saveProject()
            self.rebuild()
        }
        navigationController?.pushViewController(editor, animated: true)
    }

    private func findNestedBrick(_ id: UUID, in bricks: [Brick]) -> Brick? {
        for brick in bricks {
            if brick.brickID == id { return brick }
            if let composite = brick as? CompositeBrick {
                if let found = findNestedBrick(id, in: composite.nestedBricks) { return found }
                if let found = findNestedBrick(id, in: composite.secondaryNestedBricks) { return found }
            }
        }
        return nil
    }

    private func handleNestedBrickTap(_ brick: Brick) {
        if let sceneBrick = brick as? AndroidCompatibleBrick,
           ["SceneStartBrick", "SceneTransitionBrick"].contains(sceneBrick.androidTypeName) {
            presentAndroidScenePicker(for: sceneBrick, sprite: sprite, from: self) { [weak self] in
                guard let self else { return }
                self.script.setParents(); self.saveProject(); self.rebuild()
            }
        } else if let parameterized = brick as? ParameterizedBrick {
            presentParameterizedOptions(parameterized)
        } else if let parameterizedEnd = brick as? ParameterizedEndBrick {
            chooseExpectedList(for: parameterizedEnd)
        } else if let variableBrick = brick as? SetVariableBrick {
            presentSetVariableSettings(variableBrick)
        } else if let broadcast = brick as? BroadcastBrick {
            editBroadcastMessage(broadcast)
        } else if let soundBrick = brick as? PlaySoundBrick {
            presentSoundPicker(from: self, sprite: sprite, brick: soundBrick) { [weak self] in
                guard let self else { return }
                self.script.setParents(); self.saveProject(); self.rebuild()
            }
        } else if let rotation = brick as? SetRotationStyleBrick {
            presentRotationStyleSettings(rotation)
        } else if let physics = brick as? SetPhysicsObjectTypeBrick {
            presentPhysicsTypeSettings(physics)
        } else if let compatible = brick as? AndroidCompatibleBrick,
                  ["PlaySoundAndWaitBrick", "PlaySoundAtBrick"].contains(compatible.androidTypeName) {
            presentAndroidSoundPicker(for: compatible)
        } else if let compatible = brick as? AndroidCompatibleBrick, compatible.requiresVariableSelection {
            presentAndroidBrickSettings(compatible)
        } else if let listBrick = brick as? UserListSelectableBrick {
            chooseUserList(for: listBrick)
        } else if let variableBrick = brick as? UserVariableSelectableBrick {
            chooseVariable(for: variableBrick)
        } else if let formula = brick as? FormulaBrick, formula.hasEditableFormulaField {
            editFormulaFields(formula)
        } else if let composite = brick as? CompositeBrick,
                  let variableBrick = brick as? UserVariableSelectableBrick {
            presentCompositeOptions(brick, composite: composite, variableBrick: variableBrick)
        } else if let composite = brick as? CompositeBrick {
            openNested(brick, composite: composite)
        } else if let compatible = brick as? AndroidCompatibleBrick {
            presentAndroidBrickSettings(compatible)
        }
    }

    private func reorderButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        button.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
        button.backgroundColor = CatroidMaterial3.surfaceElevated
        button.layer.cornerRadius = 8
        button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        button.isEnabled = enabled
        button.alpha = enabled ? 1 : 0.3
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    /// Shared Android-skinned block preview used by the always-expanded scripts list.
    public func makeInlineBrickPreview(_ brick: Brick, onTap: @escaping () -> Void) -> UIView {
        let previewTitle = title(for: brick)
        let previewDetail = detail(for: brick)
        let previewCategory = androidCategory(for: brick) ?? "Движение"
        let previewFieldValues = (brick as? FormulaBrick).map { formula in
            formulaFields(for: formula).map { formula.getFormulaWithBrickField($0).root.map { FormulaExpressionParser.string(from: $0) } ?? "0" }
        } ?? []
        let previewFieldChanged: ((Int, String) -> Void)?
        if let formula = brick as? FormulaBrick {
            let keys = formulaFields(for: formula)
            previewFieldChanged = { index, value in
                guard keys.indices.contains(index) else { return }
                do {
                    let parsed = try self.parseFormulaExpression(value, for: formula)
                    formula.setFormulaWithBrickField(keys[index], parsed)
                    self.script.setParents()
                    self.saveProject()
                    self.rebuild()
                } catch {
                    return
                }
            }
        } else {
            previewFieldChanged = nil
        }
        let previewLayout = androidLayoutName(for: brick).flatMap {
            PocketCodeAndroidLayoutRenderer.makeView(layoutName: $0, title: previewTitle,
                                                       detail: previewDetail, fieldValues: previewFieldValues,
                                                       category: previewCategory, onFieldChanged: previewFieldChanged)
        }
        let card = PocketCodeBrickCard(title: previewTitle,
                                       detail: previewDetail,
                                       color: color(for: brick),
                                       isControl: brick is CompositeBrick,
                                       androidBackground: androidBackground(for: brick),
                                       minimumHeight: androidHeight(for: brick),
                                       layoutContent: previewLayout)
        card.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        return card
    }

    @objc private func brickTapped(_ sender: PocketCodeBrickCard) {
        let bricks = getBricks()
        guard sender.tag >= 0, sender.tag < bricks.count else { return }
        let brick = bricks[sender.tag]
        if let sceneBrick = brick as? AndroidCompatibleBrick,
           ["SceneStartBrick", "SceneTransitionBrick"].contains(sceneBrick.androidTypeName) {
            presentAndroidScenePicker(for: sceneBrick, sprite: sprite, from: self) { [weak self] in
                guard let self else { return }
                self.script.setParents()
                self.saveProject()
                self.rebuild()
            }
        } else if let parameterized = brick as? ParameterizedBrick {
            presentParameterizedOptions(parameterized)
        } else if let parameterizedEnd = brick as? ParameterizedEndBrick {
            chooseExpectedList(for: parameterizedEnd)
        } else if let variableBrick = brick as? SetVariableBrick {
            presentSetVariableSettings(variableBrick)
        } else if let broadcast = brick as? BroadcastBrick {
            editBroadcastMessage(broadcast)
        } else if let variableBrick = brick as? SetVariableBrick {
            presentSetVariableSettings(variableBrick)
        } else if let soundBrick = brick as? PlaySoundBrick {
            presentSoundPicker(from: self, sprite: sprite, brick: soundBrick) { [weak self] in
                guard let self else { return }
                self.script.setParents()
                self.saveProject()
                self.rebuild()
            }
        } else if let rotation = brick as? SetRotationStyleBrick {
            presentRotationStyleSettings(rotation)
        } else if let physics = brick as? SetPhysicsObjectTypeBrick {
            presentPhysicsTypeSettings(physics)
        } else if let compatibleBrick = brick as? AndroidCompatibleBrick,
                  ["PlaySoundAndWaitBrick", "PlaySoundAtBrick"].contains(compatibleBrick.androidTypeName) {
            presentAndroidSoundPicker(for: compatibleBrick)
        } else if let compatibleBrick = brick as? AndroidCompatibleBrick,
                  compatibleBrick.requiresVariableSelection {
            presentAndroidBrickSettings(compatibleBrick)
        } else if let listBrick = brick as? UserListSelectableBrick {
            chooseUserList(for: listBrick)
        } else if let variableBrick = brick as? UserVariableSelectableBrick {
            chooseVariable(for: variableBrick)
        } else if let formula = brick as? FormulaBrick, formula.hasEditableFormulaField {
            // Formula-bearing control blocks (If / If-Else and similar) must open
            // their condition editor before the generic CompositeBrick navigation.
            editFormulaFields(formula)
        } else if let composite = brick as? CompositeBrick,
                  let variableBrick = brick as? UserVariableSelectableBrick {
            presentCompositeOptions(brick, composite: composite, variableBrick: variableBrick)
        } else if let composite = brick as? CompositeBrick {
            openNested(brick, composite: composite)
        } else if let compatibleBrick = brick as? AndroidCompatibleBrick {
            presentAndroidBrickSettings(compatibleBrick)
        }
    }

    @objc private func nestedBrickTapped(_ sender: PocketCodeBrickCard) {
        guard let identifier = sender.accessibilityIdentifier,
              let id = UUID(uuidString: identifier),
              let child = findNestedBrick(id, in: getBricks()) else { return }
        handleNestedBrickTap(child)
    }


    private func openNested(_ brick: Brick, composite: CompositeBrick, secondary: Bool = false) {
        let editor = PocketCodeBlockEditorViewController(sprite: sprite, script: script,
            title: secondary ? "Иначе" : title(for: brick),
            get: { secondary ? composite.secondaryNestedBricks : composite.nestedBricks },
            set: {
                if secondary { composite.secondaryNestedBricks = $0 }
                else { composite.nestedBricks = $0 }
                self.script.setParents()
                self.saveProject()
            })
        navigationController?.pushViewController(editor, animated: true)
    }

    private func presentParameterizedOptions(_ brick: ParameterizedBrick) {
        let selected = brick.userLists.map(\.name).joined(separator: ", ")
        let sheet = UIAlertController(
            title: title(for: brick),
            message: "Списки: \(selected.isEmpty ? "не выбраны" : selected)\nВложенных блоков: \(brick.nestedBricks.count)",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "Выбрать списки…", style: .default) { [weak self] _ in
            self?.chooseLists(for: brick)
        })
        sheet.addAction(UIAlertAction(title: "Открыть вложенные блоки…", style: .default) { [weak self] _ in
            self?.openNested(brick, composite: brick)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func chooseUserList(for brick: UserListSelectableBrick) {
        let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
        var available: [UserList] = []
        for list in sprite.userLists + projectLists where !available.contains(where: { $0.name == list.name }) {
            available.append(list)
        }
        let sheet = UIAlertController(title: "Выбрать список", message: available.isEmpty ? "Списков пока нет. Создай их во вкладке «Списки» объекта." : nil, preferredStyle: .actionSheet)
        for list in available {
            let selected = brick.selectedUserList === list || brick.selectedUserList?.name == list.name
            sheet.addAction(UIAlertAction(title: (selected ? "✓ " : "") + list.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.selectedUserList = list
                self.saveProject()
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func chooseLists(for brick: ParameterizedBrick) {
        let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
        var available: [UserList] = []
        for list in sprite.userLists + projectLists where !available.contains(where: { $0.name == list.name }) {
            available.append(list)
        }
        guard !available.isEmpty else {
            let alert = UIAlertController(title: "Нет списков", message: "Сначала создай хотя бы один список в разделе «Данные».", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Понятно", style: .default))
            present(alert, animated: true)
            return
        }
        let selectedNames = Set(brick.userLists.map(\.name))
        let sheet = UIAlertController(title: "Списки параметров", message: "Нажимай на списки, чтобы включать или исключать их.", preferredStyle: .actionSheet)
        for list in available {
            let checked = selectedNames.contains(list.name)
            sheet.addAction(UIAlertAction(title: (checked ? "✓ " : "") + list.name, style: .default) { [weak self] _ in
                guard let self else { return }
                var updated = brick.userLists
                if let index = updated.firstIndex(where: { $0.name == list.name }) {
                    updated.remove(at: index)
                } else {
                    updated.append(list)
                }
                brick.onUserListSelected(updated, sprite: self.sprite)
                self.saveProject()
                self.rebuild()
                self.chooseLists(for: brick)
            })
        }
        sheet.addAction(UIAlertAction(title: "Готово", style: .cancel) { [weak self] _ in
            self?.saveProject()
            self?.rebuild()
        })
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func chooseExpectedList(for brick: ParameterizedEndBrick) {
        let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
        var available: [UserList] = []
        for list in sprite.userLists + projectLists where !available.contains(where: { $0.name == list.name }) {
            available.append(list)
        }
        let sheet = UIAlertController(title: "Ожидаемый список", message: "Выбери список для проверки результата.", preferredStyle: .actionSheet)
        for list in available {
            sheet.addAction(UIAlertAction(title: list.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.userList = list
                self.saveProject()
                self.rebuild()
                if brick.hasEditableFormulaField { self.editFormulaFields(brick) }
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentCompositeOptions(_ brick: Brick,
                                         composite: CompositeBrick,
                                         variableBrick: UserVariableSelectableBrick) {
        let selected = variableBrick.userVariable?.name ?? "не выбрана"
        let sheet = UIAlertController(
            title: title(for: brick),
            message: "Переменная: \(selected)\nВложенных блоков: \(composite.nestedBricks.count)",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "Выбрать переменную…", style: .default) { [weak self] _ in
            self?.chooseVariable(for: variableBrick)
        })
        sheet.addAction(UIAlertAction(title: "Открыть вложенные блоки…", style: .default) { [weak self] _ in
            self?.openNested(brick, composite: composite)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    @objc private func addBlock() {
        let picker = CatrobatBlockPickerViewController { [weak self] brick in
            guard let self else { return }
            if brick is ScriptBrick, let eventScript = brick.script {
                eventScript.setParents()
                self.sprite.addScript(eventScript)
                self.saveProject()
                return
            }
            var list = self.getBricks()
            list.append(brick)
            self.setBricks(list)
            self.script.setParents()
            self.saveProject()
            self.rebuild()
        }
        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    private func presentSetVariableSettings(_ brick: SetVariableBrick) {
        let variableName = brick.userVariable?.name ?? "Не выбрана"
        let sheet = UIAlertController(
            title: "Установить переменную",
            message: "Переменная: \(variableName)\nЗначение: \(formulaSummary(brick))",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "Выбрать переменную…", style: .default) { [weak self] _ in
            self?.chooseVariable(for: brick, editFormulaAfterSelection: false)
        })
        sheet.addAction(UIAlertAction(title: "Изменить значение…", style: .default) { [weak self] _ in
            self?.editFormulaFields(brick)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func chooseVariable(for brick: UserVariableSelectableBrick,
                                editFormulaAfterSelection: Bool = true) {
        let project = ProjectManager.shared.currentProject
        var variables: [UserVariable] = []
        for variable in sprite.userVariables + (project?.userVariables ?? []) + (project?.multiplayerVariables ?? [])
        where !variables.contains(where: { $0.name == variable.name }) {
            variables.append(variable)
        }
        variables.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let sheet = UIAlertController(title: "Переменная блока", message: "Выбери, какую переменную изменять.", preferredStyle: .actionSheet)
        for variable in variables {
            sheet.addAction(UIAlertAction(title: variable.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.userVariable = variable
                self.saveProject()
                self.rebuild()
                if editFormulaAfterSelection,
                   !(brick is CompositeBrick),
                   let formulaBrick = brick as? FormulaBrick,
                   formulaBrick.hasEditableFormulaField {
                    self.editFormulaFields(formulaBrick)
                }
            })
        }
        sheet.addAction(UIAlertAction(title: "＋ Создать переменную…", style: .default) { [weak self] _ in
            self?.createVariable(for: brick, editFormulaAfterCreation: editFormulaAfterSelection)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func createVariable(for brick: UserVariableSelectableBrick,
                                editFormulaAfterCreation: Bool = true) {
        let alert = UIAlertController(title: "Новая переменная", message: "Введи имя, затем выбери область видимости.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Например, Счёт" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
            guard let self,
                  let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return }
            self.presentVariableScopePicker(name: name) { variable in
                brick.userVariable = variable
                self.saveProject()
                self.rebuild()
                if editFormulaAfterCreation,
                   !(brick is CompositeBrick),
                   let formulaBrick = brick as? FormulaBrick,
                   formulaBrick.hasEditableFormulaField {
                    self.editFormula(formulaBrick)
                }
            }
        })
        present(alert, animated: true)
    }

    private func chooseVariable(for brick: AndroidCompatibleBrick) {
        let project = ProjectManager.shared.currentProject
        let variables = sprite.userVariables + (project?.userVariables ?? []) + (project?.multiplayerVariables ?? [])
        let sheet = UIAlertController(title: "Переменная блока", message: "Выбери переменную для этого блока.", preferredStyle: .actionSheet)
        for variable in variables {
            sheet.addAction(UIAlertAction(title: variable.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.selectedUserVariable = variable
                self.saveProject()
                self.rebuild()
                self.editFormulaFields(brick)
            })
        }
        sheet.addAction(UIAlertAction(title: "＋ Создать переменную…", style: .default) { [weak self] _ in
            self?.createVariable(for: brick)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 24, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func createVariable(for brick: AndroidCompatibleBrick) {
        let alert = UIAlertController(title: "Новая переменная", message: "Она будет создана для текущего объекта.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Например, Счёт" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
            guard let self,
                  let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return }
            self.presentVariableScopePicker(name: name) { variable in
                brick.selectedUserVariable = variable
                self.saveProject()
                self.rebuild()
                self.editFormula(brick)
            }
        })
        present(alert, animated: true)
    }

    private func formulaFieldTitle(_ field: AnyHashable, index: Int) -> String {
        if let value = field.base as? BrickField { return value.rawValue.replacingOccurrences(of: "_", with: " ").lowercased().capitalized }
        if let value = field.base as? AndroidBrickFormulaField { return value.rawValue.replacingOccurrences(of: "_", with: " ").lowercased().capitalized }
        if let value = field.base as? InputFormulaField { return value.input.replacingOccurrences(of: "_", with: " ").capitalized }
        return "Параметр \(index + 1)"
    }

    private func presentRotationStyleSettings(_ brick: SetRotationStyleBrick) {
        let labels: [(Int, String)] = [
            (Look.rotationStyleLeftRightOnly, "Влево / вправо"),
            (Look.rotationStyleAllAround, "Во все стороны"),
            (Look.rotationStyleNone, "Не вращать")
        ]
        let row = AndroidBrickSettingRow(
            title: "Стиль вращения",
            value: {
                labels.first(where: { $0.0 == brick.rotationStyle })?.1 ?? "Во все стороны"
            },
            action: { [weak self] presenter in
                let sheet = UIAlertController(title: "Стиль вращения", message: nil, preferredStyle: .actionSheet)
                for (value, label) in labels {
                    sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                        guard let self else { return }
                        brick.rotationStyle = value
                        self.saveProject()
                        self.rebuild()
                    })
                }
                sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                if let pop = sheet.popoverPresentationController {
                    pop.sourceView = presenter.view
                    pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
                }
                presenter.present(sheet, animated: true)
            }
        )
        let editor = AndroidBrickSettingsViewController(blockTitle: title(for: brick), rows: [row])
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .fullScreen
        present(navigation, animated: true)
    }

    private func presentPhysicsTypeSettings(_ brick: SetPhysicsObjectTypeBrick) {
        let choices: [(PhysicsObject.PhysicsType, String)] = [
            (.dynamic, "Динамический"), (.fixed, "Фиксированный"), (.none, "Без физики")
        ]
        let row = AndroidBrickSettingRow(
            title: "Тип физики",
            value: {
                choices.first(where: { $0.0 == brick.physicsType })?.1 ?? "Без физики"
            },
            action: { [weak self] presenter in
                let sheet = UIAlertController(title: "Тип физики", message: nil, preferredStyle: .actionSheet)
                for (value, label) in choices {
                    sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                        guard let self else { return }
                        brick.physicsType = value
                        self.saveProject()
                        self.rebuild()
                    })
                }
                sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                if let pop = sheet.popoverPresentationController {
                    pop.sourceView = presenter.view
                    pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
                }
                presenter.present(sheet, animated: true)
            }
        )
        let editor = AndroidBrickSettingsViewController(blockTitle: title(for: brick), rows: [row])
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    private static func isRestrictedHardwareBrick(_ type: String) -> Bool {
        AndroidCompatibleBrick.isRestrictedHardwareType(type)
    }

    private func presentAndroidSoundPicker(for brick: AndroidCompatibleBrick) {
        let sheet = UIAlertController(title: "Выбрать звук", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Без звука", style: .destructive) { [weak self] _ in
            guard let self else { return }
            if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
            brick.catrobatXMLArchive?.removeChildren(named: "sound")
            self.saveProject()
            self.rebuild()
        })
        for sound in sprite.soundList {
            sheet.addAction(UIAlertAction(title: sound.name, style: .default) { [weak self] _ in
                guard let self else { return }
                if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
                let node = brick.catrobatXMLArchive?[child: "sound"]?.deepCopy()
                    ?? CatrobatXMLNode(name: "sound")
                CatrobatScriptArchiveCodec.updateArchivedSoundReference(node, selectedSound: sound, in: self.sprite)
                brick.catrobatXMLArchive?.setChild(node)
                self.saveProject()
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentAndroidBrickSettings(_ brick: AndroidCompatibleBrick) {
        guard !Self.isRestrictedHardwareBrick(brick.androidTypeName) else { return }
        var rows: [AndroidBrickSettingRow] = []

        if brick.requiresVariableSelection {
            rows.append(AndroidBrickSettingRow(
                title: "Переменная",
                value: { brick.selectedUserVariable?.name ?? "Не выбрана" },
                action: { [weak self] presenter in self?.presentAndroidVariablePicker(for: brick, from: presenter) }
            ))
        }

        if let formulaBrick = brick as? FormulaBrick {
            let fields = formulaFields(for: formulaBrick)
            for (index, field) in fields.enumerated() {
                rows.append(AndroidBrickSettingRow(
                    title: formulaFieldTitle(field, index: index),
                    value: { formulaBrick.getFormulaWithBrickField(field).root.map { FormulaExpressionParser.string(from: $0) } ?? "0" },
                    action: { [weak self] presenter in
                        self?.editFormula(formulaBrick, field: field, presentingFrom: presenter)
                    }
                ))
            }
        }

        let type = brick.androidTypeName
        switch type {
        case "CameraBrick", "ChooseCameraBrick":
            addArchiveChoiceRow(brick, key: "camera", title: "Камера", defaultValue: "back",
                                choices: [("back", "Задняя камера"), ("front", "Передняя камера")], to: &rows)
        case "CloneBrick":
            if let cloneBrick = brick as? CloneBrick {
                rows.append(AndroidBrickSettingRow(
                    title: "Объект для клонирования",
                    value: {
                        cloneBrick.objectToClone?.name
                            ?? cloneBrick.catrobatXMLArchive?[child: "iosCloneTargetName"]?.text
                            ?? "Этот объект"
                    },
                    action: { [weak self] presenter in
                        self?.presentCloneTargetPicker(cloneBrick, from: presenter)
                    }
                ))
            }
        case "GoToBrick":
            addArchiveChoiceRow(brick, key: "spinnerSelection", title: "Куда перейти", defaultValue: "82",
                                choices: [("80", "К месту касания"), ("81", "В случайное место"), ("82", "К другому объекту")], to: &rows)
        case "SceneStartBrick", "SceneTransitionBrick":
            addSceneChoiceRow(brick, to: &rows)
        case "ShowTextColorSizeAlignmentBrick":
            addArchiveChoiceRow(brick, key: "alignment", title: "Выравнивание", defaultValue: "0",
                                choices: [("0", "Слева"), ("1", "По центру"), ("2", "Справа")], to: &rows)
        case "LegoEv3MotorMoveBrick", "LegoEv3MotorStopBrick", "LegoEv3MotorTurnAngleBrick",
             "LegoNxtMotorMoveBrick", "LegoNxtMotorStopBrick", "LegoNxtMotorTurnAngleBrick":
            var motors = [("MOTOR_A", "A"), ("MOTOR_B", "B"), ("MOTOR_C", "C"), ("MOTOR_B_C", "B+C")]
            if type.hasPrefix("LegoEv3") { motors.insert(("MOTOR_D", "D"), at: 3) }
            if type == "LegoEv3MotorStopBrick" || type == "LegoNxtMotorStopBrick" {
                motors.append(("ALL_MOTORS", "Все"))
            }
            addArchiveChoiceRow(brick, key: "motor", title: "Мотор", defaultValue: "MOTOR_A", choices: motors, to: &rows)
        case "LegoEv3SetLedBrick":
            addArchiveChoiceRow(brick, key: "ledStatus", title: "Светодиод", defaultValue: "GREEN",
                                choices: [("OFF", "Выкл."), ("GREEN", "Зеленый"), ("RED", "Красный"),
                                          ("ORANGE", "Оранжевый"), ("GREEN_FLASHING", "Мигающий зеленый"),
                                          ("RED_FLASHING", "Мигающий красный"), ("ORANGE_FLASHING", "Мигающий оранжевый"),
                                          ("GREEN_PULSE", "Пульсирующий зеленый"), ("RED_PULSE", "Пульсирующий красный"),
                                          ("ORANGE_PULSE", "Пульсирующий оранжевый")], to: &rows)
        case "PhiroMotorMoveBackwardBrick", "PhiroMotorMoveForwardBrick", "PhiroMotorStopBrick":
            addArchiveChoiceRow(brick, key: "motor", title: "Мотор", defaultValue: "MOTOR_BOTH",
                                choices: [("MOTOR_LEFT", "Левый"), ("MOTOR_RIGHT", "Правый"), ("MOTOR_BOTH", "Оба")], to: &rows)
        case "PhiroPlayToneBrick":
            addArchiveChoiceRow(brick, key: "tone", title: "Тон", defaultValue: "TONE_1",
                                choices: [("TONE_1", "До"), ("TONE_2", "Ре"), ("TONE_3", "Ми"),
                                          ("TONE_4", "Фа"), ("TONE_5", "Соль"), ("TONE_6", "Ля"), ("TONE_7", "Си")], to: &rows)
        case "PhiroRGBLightBrick":
            addArchiveChoiceRow(brick, key: "eye", title: "Свет", defaultValue: "BOTH",
                                choices: [("LEFT", "Левый"), ("RIGHT", "Правый"), ("BOTH", "Оба")], to: &rows)
        default:
            break
        }

        guard !rows.isEmpty else { return }
        let editor = AndroidBrickSettingsViewController(blockTitle: title(for: brick), rows: rows)
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    private func addSceneChoiceRow(_ brick: AndroidCompatibleBrick,
                                    to rows: inout [AndroidBrickSettingRow]) {
        rows.append(AndroidBrickSettingRow(
            title: "Сцена",
            value: {
                let key = brick.androidTypeName == "SceneStartBrick" ? "sceneToStart" : "sceneForTransition"
                let name = brick.catrobatXMLArchive?[child: key]?.text ?? ""
                return name.isEmpty ? "Выбрать сцену" : name
            },
            action: { [weak self] presenter in
                self?.presentSceneChoice(for: brick, from: presenter)
            }
        ))
    }

    private func presentSceneChoice(for brick: AndroidCompatibleBrick,
                                    from presenter: UIViewController) {
        guard let project = ProjectManager.shared.currentProject else { return }
        let currentScene = project.sceneList.first { scene in
            scene.spriteList.contains { $0 === sprite }
        } ?? ProjectManager.shared.currentlyEditedScene
        let isTransition = brick.androidTypeName == "SceneTransitionBrick"
        let archiveKey = isTransition ? "sceneForTransition" : "sceneToStart"
        let availableScenes = project.sceneList.filter { scene in
            !isTransition || scene !== currentScene
        }
        let sheet = UIAlertController(title: "Выбрать сцену", message: nil, preferredStyle: .actionSheet)

        for scene in availableScenes {
            sheet.addAction(UIAlertAction(title: scene.name, style: .default) { [weak self] _ in
                guard let self else { return }
                if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
                brick.catrobatXMLArchive?.setText(scene.name, forChild: archiveKey)
                self.saveProject()
                self.rebuild()
            })
        }

        sheet.addAction(UIAlertAction(title: "Другое", style: .default) { [weak self] _ in
            guard let self else { return }
            let alert = UIAlertController(title: "Новая сцена", message: nil, preferredStyle: .alert)
            alert.addTextField { $0.placeholder = "Название сцены" }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
                guard let self,
                      let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty,
                      !project.sceneList.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { return }
                let scene = Scene(name: name, project: project)
                scene.addSprite(Sprite(name: NSLocalizedString("background", value: "Background", comment: "")))
                project.addScene(scene)
                if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
                brick.catrobatXMLArchive?.setText(scene.name, forChild: archiveKey)
                self.saveProject()
                self.rebuild()
            })
            presenter.present(alert, animated: true)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = presenter.view
            pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }

    private func presentCloneTargetPicker(_ brick: CloneBrick, from presenter: UIViewController) {
        let scene = ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
        let backgroundSprite = scene?.backgroundSprite
        let sceneSprites = scene?.spriteList.filter {
            $0 !== sprite && $0 !== backgroundSprite
        } ?? []
        let sheet = UIAlertController(title: "Объект для клонирования", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Этот объект", style: .default) { [weak self] _ in
            guard let self else { return }
            brick.objectToClone = nil
            if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
            brick.catrobatXMLArchive?.removeChildren(named: "objectToClone")
            brick.catrobatXMLArchive?.setText("", forChild: "iosCloneTargetName")
            self.saveProject()
            self.rebuild()
        })
        for target in sceneSprites where target !== sprite {
            sheet.addAction(UIAlertAction(title: target.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.objectToClone = target
                if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
                brick.catrobatXMLArchive?.removeChildren(named: "objectToClone")
                brick.catrobatXMLArchive?.setText(target.name, forChild: "iosCloneTargetName")
                self.saveProject()
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = presenter.view
            pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }

    private func addArchiveChoiceRow(_ brick: AndroidCompatibleBrick,
                                     key: String,
                                     title: String,
                                     defaultValue: String,
                                     choices: [(String, String)],
                                     to rows: inout [AndroidBrickSettingRow]) {
        rows.append(AndroidBrickSettingRow(
            title: title,
            value: {
                let stored = brick.catrobatXMLArchive?[child: key]?.text ?? defaultValue
                return choices.first(where: { $0.0 == stored })?.1 ?? stored
            },
            action: { [weak self] presenter in
                self?.presentAndroidArchiveChoice(brick, key: key, title: title,
                                                  defaultValue: defaultValue, choices: choices, from: presenter)
            }
        ))
    }

    private func presentAndroidArchiveChoice(_ brick: AndroidCompatibleBrick,
                                             key: String,
                                             title: String,
                                             defaultValue: String,
                                             choices: [(String, String)],
                                             from presenter: UIViewController) {
        let sheet = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for (value, label) in choices {
            sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                guard let self else { return }
                if brick.catrobatXMLArchive == nil { brick.catrobatXMLArchive = CatrobatXMLNode(name: "brick") }
                brick.catrobatXMLArchive?.setText(value, forChild: key)
                self.saveProject()
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = presenter.view
            pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }

    private func presentAndroidVariablePicker(for brick: AndroidCompatibleBrick, from presenter: UIViewController) {
        let project = ProjectManager.shared.currentProject
        var variables: [UserVariable] = []
        for variable in sprite.userVariables + (project?.userVariables ?? []) + (project?.multiplayerVariables ?? [])
        where !variables.contains(where: { $0.name == variable.name }) {
            variables.append(variable)
        }
        let sheet = UIAlertController(title: "Переменная", message: nil, preferredStyle: .actionSheet)
        for variable in variables {
            sheet.addAction(UIAlertAction(title: variable.name, style: .default) { [weak self] _ in
                guard let self else { return }
                brick.selectedUserVariable = variable
                self.saveProject()
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "＋ Создать переменную…", style: .default) { [weak self] _ in
            guard let self else { return }
            let alert = UIAlertController(title: "Новая переменная", message: nil, preferredStyle: .alert)
            alert.addTextField { $0.placeholder = "Имя переменной" }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self, weak alert] _ in
                guard let self,
                      let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty,
                      !self.sprite.userVariables.contains(where: { $0.name == name }) else { return }
                let variable = UserVariable(name: name)
                self.sprite.addUserVariable(variable)
                brick.selectedUserVariable = variable
                self.saveProject()
                self.rebuild()
            })
            presenter.present(alert, animated: true)
        })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = presenter.view
            pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }


    private func editFormulaFields(_ brick: FormulaBrick) {
        let fields = formulaFields(for: brick)
        guard !fields.isEmpty else { return }
        guard fields.count > 1 else {
            editFormula(brick, field: fields[0])
            return
        }
        let editor = AndroidFormulaFieldsViewController(
            blockTitle: title(for: brick),
            fields: fields,
            fieldTitle: { [weak self] field, index in self?.formulaFieldTitle(field, index: index) ?? "Параметр \(index + 1)" },
            fieldValue: { brick.getFormulaWithBrickField($0).root.map { FormulaExpressionParser.string(from: $0) } ?? "0" }
        ) { [weak self] field, presenter in
            self?.editFormula(brick, field: field, presentingFrom: presenter)
        }
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .formSheet
        present(navigation, animated: true)
    }

    private func parseFormulaExpression(_ value: String,
                                        for brick: FormulaBrick? = nil) throws -> Formula {
        let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
        let names = Set((sprite.userLists + projectLists).map { $0.name })
        let inputNames = Set((brick as? UserDefinedBrick)?.getUserDefinedBrickInputs()
            .map { $0.inputName.input } ?? [])
        return try FormulaExpressionParser.parse(value, userListNames: names,
                                                 userDefinedBrickInputNames: inputNames)
    }

    private func editFormula(_ brick: FormulaBrick, field selectedField: AnyHashable? = nil, presentingFrom presenter: UIViewController? = nil) {
        let field: AnyHashable = selectedField
            ?? (brick as? AndroidCompatibleBrick)?.defaultAndroidFormulaField
            ?? AnyHashable(brick.defaultBrickField)
        let current = brick.getFormulaWithBrickField(field).root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
        let rawField = (field.base as? BrickField)?.rawValue
            ?? (field.base as? AndroidBrickFormulaField)?.rawValue
            ?? (field.base as? InputFormulaField)?.input
        let isTextFormula = (rawField.flatMap { BrickField(rawValue: $0) }
            .map { BrickField.isExpectingStringValue($0) } ?? false)
            || brick.getFormulaWithBrickField(field).root?.elementType == .string
            || brick is SpeakBrick || brick is SpeakAndWaitBrick || brick is ThinkBubbleBrick
        let project = ProjectManager.shared.currentProject
        var availableVariables = sprite.userVariables + (project?.userVariables ?? []) + (project?.multiplayerVariables ?? [])
        let variableNames = Array(Set(availableVariables.map { $0.name })).sorted()
        let availableLists = sprite.userLists + (project?.userLists ?? [])
        let listNames = Set(availableLists.map { $0.name })
        let editor = FormulaExpressionEditorViewController(
            value: current,
            variables: variableNames,
            lists: Array(listNames).sorted(),
            onCreateVariable: { [weak self] name in
                guard let self else { return }
                guard !availableVariables.contains(where: { $0.name == name }) else { return }
                let variable = UserVariable(name: name)
                self.sprite.addUserVariable(variable)
                availableVariables.append(variable)
                self.saveProject()
            },
            showsColorPicker: true
        ) { [weak self] value in
            guard let self else { return }
            do {
                // Text blocks and speech/thought fields are formulas too: a value
                // such as FLATTEN(List) must be parsed and evaluated, not stored as
                // a literal string. Plain unquoted prose remains supported.
                let formula = try parseFormulaExpression(value, for: brick)
                var unknown: [String] = []
                func collect(_ node: FormulaElement?) {
                    guard let node else { return }
                    if node.elementType == .userVariable, let name = node.rawValue,
                       !availableVariables.contains(where: { $0.name == name }) {
                        unknown.append(name)
                    }
                    collect(node.leftChild); collect(node.rightChild)
                    node.additionalChildren.forEach { collect($0) }
                }
                collect(formula.root)

                if isTextFormula,
                   formula.root?.elementType == .userVariable,
                   !unknown.isEmpty,
                   !value.contains("("),
                   !value.contains(")"),
                   !value.contains("+"),
                   !value.contains("-"),
                   !value.contains("*"),
                   !value.contains("/") {
                    // An ordinary word/sentence is text, not an unknown variable.
                    brick.setFormulaWithBrickField(field, Formula(value))
                } else {
                    guard unknown.isEmpty else {
                        self.showFormulaError("Переменная не найдена: " + unknown.joined(separator: ", "))
                        return
                    }
                    brick.setFormulaWithBrickField(field, formula)
                }
            } catch {
                if isTextFormula {
                    // Keep free-form text usable even when it is not a formula.
                    brick.setFormulaWithBrickField(field, Formula(value))
                } else {
                    self.showFormulaError("Не удалось разобрать формулу. Проверь операторы, функции и скобки.")
                    return
                }
            }
            self.script.setParents()
            self.saveProject()
            self.rebuild()
        }
        let nav = UINavigationController(rootViewController: editor)
        nav.modalPresentationStyle = UIModalPresentationStyle.fullScreen
        (presenter ?? self).present(nav, animated: true)
    }

    private func showFormulaError(_ message: String) {
        let alert = UIAlertController(title: "Ошибка формулы", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Понятно", style: .default))
        present(alert, animated: true)
    }
    private func moveBrick(from index: Int, by offset: Int) {
        var list = getBricks()
        let target = index + offset
        guard list.indices.contains(index), list.indices.contains(target) else { return }
        let item = list.remove(at: index)
        list.insert(item, at: target)
        setBricks(list)
        script.setParents()
        saveProject()
        rebuild()
    }

    private func removeBrick(at index: Int) {
        var list = getBricks()
        guard list.indices.contains(index) else { return }
        list.remove(at: index)
        setBricks(list)
        script.setParents()
        saveProject()
        rebuild()
    }

    private func title(for brick: Brick) -> String {
        if let rotation = brick as? SetRotationStyleBrick {
            switch rotation.rotationStyle {
            case Look.rotationStyleLeftRightOnly: return "Влево / вправо"
            case Look.rotationStyleNone: return "Не вращать"
            default: return "Во все стороны"
            }
        }
        if let physics = brick as? SetPhysicsObjectTypeBrick {
            switch physics.physicsType {
            case .dynamic: return "Динамический"
            case .fixed: return "Фиксированный"
            case .none: return "Без физики"
            }
        }
        if let compatible = brick as? AndroidCompatibleBrick { return compatible.displayTitle }
        if brick is ParameterizedBrick { return "Для каждого элемента списка" }
        if brick is ParameterizedEndBrick { return "Проверить результат" }
        if brick is BroadcastWaitBrick { return "Отправить сообщение и ждать" }
        if brick is BroadcastBrick { return "Отправить сообщение" }
        if brick is GlideToBrick { return "Плавно скользить к X / Y" }
        if brick is PlaceAtBrick { return "Перейти к X / Y" }
        if brick is MoveNStepsBrick { return "Двигаться на шагов" }
        if brick is TurnLeftBrick { return "Повернуть влево" }
        if brick is TurnRightBrick { return "Повернуть вправо" }
        if brick is SetXBrick { return "Установить X" }
        if brick is SetYBrick { return "Установить Y" }
        if brick is ChangeXByNBrick { return "Изменить X" }
        if brick is ChangeYByNBrick { return "Изменить Y" }
        if brick is GoNStepsBackBrick { return "Двигаться назад на шагов" }
        if brick is PointInDirectionBrick { return "Установить направление" }
        if brick is IfOnEdgeBounceBrick { return "Если на краю — оттолкнуться" }
        if brick is ComeToFrontBrick { return "Перейти на передний план" }
        if brick is SetLookByIndexBrick { return "Установить образ №" }
        if brick is StampBrick { return "Оставить отпечаток" }
        if brick is ClearGraphicEffectBrick { return "Очистить графические эффекты" }
        if brick is SetBrightnessBrick { return "Установить яркость" }
        if brick is SetColorBrick { return "Установить цвет" }
        if brick is SetVolumeToBrick { return "Установить громкость" }
        if brick is ChangeVolumeByNBrick { return "Изменить громкость на" }
        if brick is ChangeBrightnessByNBrick { return "Изменить яркость на" }
        if brick is ChangeColorByNBrick { return "Изменить цвет на" }
        if brick is ChangeTransparencyByNBrick { return "Изменить прозрачность на" }
        if brick is ThinkBubbleBrick { return "Подумать" }
        if brick is ClearBackgroundBrick { return "Очистить рисунок" }
        if brick is WaitUntilBrick { return "Ждать до условия" }
        if brick is ResetTimerBrick { return "Сбросить таймер" }
        if brick is FinishStageBrick { return "Завершить сцену" }
        if brick is ExitStageBrick { return "Выйти со сцены" }
        if brick is SetBounceBrick { return "Установить отскок" }
        if brick is SetMassBrick { return "Установить массу" }
        if brick is SetFrictionBrick { return "Установить трение" }
        if brick is SetTempoBrick { return "Установить темп" }
        if brick is ChangeTempoByNBrick { return "Изменить темп на" }
        if brick is PauseForBeatsBrick { return "Пауза на доли" }
        if brick is WaitBrick { return "Ждать" }
        if brick is ShowBrick { return "Показать" }
        if brick is HideBrick { return "Спрятать" }
        if brick is ForeverBrick { return "Повторять всегда" }
        if brick is RepeatBrick { return "Повторить раз" }
        if brick is RepeatUntilBrick { return "Повторять до условия" }
        if brick is IfThenLogicBeginBrick { return "Если условие" }
        if brick is IfLogicBeginBrick { return "Если / иначе" }
        if brick is SetVariableBrick { return "Установить переменную" }
        if brick is ChangeVariableBrick { return "Изменить переменную на" }
        if brick is SetSizeToBrick { return "Установить размер" }
        if brick is ChangeSizeByNBrick { return "Изменить размер" }
        if brick is SetTransparencyBrick { return "Прозрачность" }
        if brick is PenDownBrick { return "Опустить перо" }
        if brick is PenUpBrick { return "Поднять перо" }
        if brick is SetPenSizeBrick { return "Размер пера" }
        if brick is PlaySoundBrick { return "Воспроизвести звук" }
        if brick is StopAllSoundsBrick { return "Остановить звуки" }
        if brick is SpeakBrick { return "Сказать" }
        if brick is SpeakAndWaitBrick { return "Сказать и ждать" }
        return String(describing: Swift.type(of: brick)).replacingOccurrences(of: "Brick", with: "")
    }

    private func formulaFields(for brick: FormulaBrick) -> [AnyHashable] {
        var ordered: [AnyHashable] = []
        let compatible = brick as? AndroidCompatibleBrick
        let sceneSelectorTypes: Set<String> = ["SceneStartBrick", "SceneTransitionBrick"]
        let hidesLegacyStringField = compatible.map { sceneSelectorTypes.contains($0.androidTypeName) } ?? false
        if let compatible {
            for field in AndroidCompatibleBrickMetadata.fields(for: compatible.androidTypeName) {
                if hidesLegacyStringField && field == .string { continue }
                let key = AnyHashable(field)
                if brick.formulaMap.containsKey(key), !ordered.contains(key) {
                    ordered.append(key)
                }
            }
        }
        let remaining = brick.formulaMap.keys
            .filter {
                !ordered.contains($0)
                    && !(hidesLegacyStringField && ($0.base as? BrickField) == .string)
            }
            .sorted { String(describing: $0) < String(describing: $1) }
        ordered.append(contentsOf: remaining)
        return ordered
    }

    private func formulaSummary(_ brick: FormulaBrick) -> String {
        let fields = formulaFields(for: brick)
        let values = fields.enumerated().map { index, field -> String in
            let value = brick.getFormulaWithBrickField(field).root.map { FormulaExpressionParser.string(from: $0) } ?? "0"
            if fields.count == 1 { return value }
            return "\(formulaFieldTitle(field, index: index)): \(value)"
        }
        return values.isEmpty ? "Нажми для настройки" : values.joined(separator: "  ·  ")
    }

    private func detail(for brick: Brick) -> String {
        if let parameterized = brick as? ParameterizedBrick {
            return "Списков: \(parameterized.userLists.count) · вложено блоков: \(parameterized.nestedBricks.count)"
        }
        if let parameterizedEnd = brick as? ParameterizedEndBrick {
            return parameterizedEnd.userList?.name ?? "Нажми, чтобы выбрать ожидаемый список"
        }
        if let composite = brick as? CompositeBrick {
            if let variableBrick = brick as? UserVariableSelectableBrick {
                let variableName = variableBrick.userVariable?.name ?? "выбери переменную"
                return "Переменная: \(variableName) · блоков внутри: \(composite.nestedBricks.count) · нажми для настроек"
            }
            return "Вложено блоков: \(composite.nestedBricks.count) · нажми, чтобы открыть"
        }
        if let compatible = brick as? AndroidCompatibleBrick {
            if ["PlaySoundAndWaitBrick", "PlaySoundAtBrick"].contains(compatible.androidTypeName) {
                let sound = compatible.catrobatXMLArchive?[child: "sound"]
                return sound?.attributes["name"] ?? sound?.attributes["fileName"] ?? "Нажми, чтобы выбрать звук"
            }
            if Self.isRestrictedHardwareBrick(compatible.androidTypeName) { return "Недоступно в этой сборке" }
            let summary = androidParameterSummary(compatible)
            return summary.isEmpty ? "Нажми для настроек" : summary
        }
        if let variableBrick = brick as? UserVariableSelectableBrick {
            let name = variableBrick.userVariable?.name ?? "не выбрана"
            if let formula = brick as? FormulaBrick, formula.hasEditableFormulaField {
                return "Переменная: \(name) · значение: \(formulaSummary(formula))"
            }
            return "Переменная: \(name)"
        }
        if let broadcast = brick as? BroadcastBrick {
            let message = broadcast.broadcastMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? "Нажми, чтобы задать сообщение" : "Сообщение: \(message)"
        }
        if let soundBrick = brick as? PlaySoundBrick {
            return soundBrick.sound?.name ?? "Нажми, чтобы выбрать звук"
        }
        if let formula = brick as? FormulaBrick, formula.hasEditableFormulaField {
            return formulaSummary(formula)
        }
        return "Нажми для настройки"
    }

    private func androidParameterSummary(_ brick: AndroidCompatibleBrick) -> String {
        var parts: [String] = []
        if brick.requiresVariableSelection {
            parts.append("Переменная: " + (brick.selectedUserVariable?.name ?? "не выбрана"))
        }
        if let formula = brick as? FormulaBrick, formula.hasEditableFormulaField {
            let summary = formulaSummary(formula)
            if summary != "Нажми для настройки" { parts.append(summary) }
        }
        let archive = brick.catrobatXMLArchive
        func stored(_ key: String) -> String { archive?[child: key]?.text ?? "" }
        if !stored("motor").isEmpty {
            parts.append("Мотор: " + stored("motor").replacingOccurrences(of: "MOTOR_", with: ""))
        }
        if !stored("camera").isEmpty {
            parts.append("Камера: " + (stored("camera").lowercased().contains("front") ? "передняя" : "задняя"))
        }
        if !stored("ledStatus").isEmpty { parts.append("Свет: " + stored("ledStatus")) }
        if !stored("tone").isEmpty { parts.append("Тон: " + stored("tone").replacingOccurrences(of: "TONE_", with: "")) }
        if !stored("eye").isEmpty { parts.append("Свет: " + stored("eye")) }
        if !stored("sceneName").isEmpty { parts.append("Сцена: " + stored("sceneName")) }
        if let alignment = Int(stored("alignment")) {
            let label = ["Слева", "По центру", "Справа"].indices.contains(alignment) ? ["Слева", "По центру", "Справа"][alignment] : stored("alignment")
            parts.append("Выравнивание: " + label)
        }
        if let selection = Int(stored("spinnerSelection")) {
            let label = selection == 80 ? "К месту касания" : (selection == 81 ? "В случайное место" : "К другому объекту")
            parts.append("Куда: " + label)
        }
        return parts.joined(separator: " · ")
    }

    /// Resolve the exact Android brick_*.xml layout using the Java brick type.
    private func androidLayoutName(for brick: Brick) -> String? {
        let rawType = (brick as? AndroidCompatibleBrick)?.androidTypeName
            ?? String(describing: Swift.type(of: brick))
        let typeName = rawType.hasSuffix("Brick") ? String(rawType.dropLast(5)) : rawType
        let aliases: [String: String] = [
            "ArduinoSendDigitalValue": "arduino_send_digital",
            "JumpingSumoNoSound": "jumping_sumo_nosound",
            "RaspiSendDigitalValue": "raspi_send_digital",
            "RunningStitch": "running_stitch_with_length",
            "WhenRaspiPinChanged": "raspi_pin_changed",
            "ZigZagStitch": "zigzag_stitch",
            "AddItemToUserList": "add_item_to_userlist",
            "AssertUserLists": "assert_userlists",
            "ClearUserList": "clear_userlist",
            "DeleteItemOfUserList": "delete_item_of_userlist",
            "ForItemInUserList": "for_item_in_userlist",
            "InsertItemIntoUserList": "insert_item_into_userlist",
            "ReplaceItemInUserList": "replace_item_in_userlist",
            "StoreCSVIntoUserList": "store_csv_into_userlist",
            "MoveNSteps": "move_n_steps",
            "GoNStepsBack": "go_back",
            "ComeToFront": "go_to_front",
            "ChangeBrightnessByN": "change_brightness",
            "ChangeColorByN": "change_color_by",
            "ChangeTempoByN": "change_tempo",
            "ChangeTransparencyByN": "change_transparency",
            "ChangeVariable": "change_variable_by",
            "ChangeVolumeByN": "change_volume_by",
            "ChangeXByN": "change_x",
            "ChangeYByN": "change_y",
            "Else": "if_else",
            "LoopEndless": "forever",
            "UserDefined": "user_brick",
            "UserDefinedReceiver": "user_defined_script",
            "IfLogicBegin": "if_begin_if",
            "IfLogicElse": "if_else",
            "IfThenLogicBegin": "if_then_begin_if",
            "IfLogicEnd": "if_end_if",
            "IfThenLogicEnd": "if_end_if",
            "WhenStarted": "when_started",
            "WhenBackgroundChanges": "when_background_changes_to",
            "WhenCondition": "when_condition_true",
            "WhenTouchDown": "screen_touched",
            "BroadcastReceiver": "broadcast_receive",
            "SetColor": "set_color_to",
            "SetVolume": "set_volume_to",
            "SetBackgroundAndWait": "set_background",
            "SetBackgroundByIndex": "set_background_by_index",
            "SetBackgroundByIndexAndWait": "set_background_by_index_and_wait",
            "SetLookByIndex": "set_look_by_index",
            "SetSizeTo": "set_size_to",
            "SetVariable": "set_variable",
            "ShowVariable": "show_variable",
            "HideVariable": "hide_variable",
            "SetBounce": "physics_set_bounce_factor",
            "SetFriction": "physics_set_friction",
            "SetGravity": "physics_set_gravity",
            "SetMass": "physics_set_mass",
            "SetPhysicsObjectType": "physics_set_physics_object_type",
            "LegoEv3MotorMove": "ev3_motor_move",
            "LegoEv3MotorStop": "ev3_motor_stop",
            "LegoEv3MotorTurnAngle": "ev3_motor_turn_angle",
            "LegoEv3PlayTone": "ev3_play_tone",
            "LegoEv3SetLed": "ev3_set_led",
            "LegoNxtMotorMove": "nxt_motor_action",
            "LegoNxtMotorStop": "nxt_motor_stop",
            "LegoNxtMotorTurnAngle": "nxt_motor_turn_angle",
            "LegoNxtPlayTone": "nxt_play_tone",
            "DroneTakeOffLand": "drone_takeoff_land",
            "PhiroIfLogicBegin": "phiro_if_sensor",
            "RaspiIfLogicBegin": "raspi_if_begin_if",
            "UserDefinedBrick": "user_brick",
            "ParameterizedBrick": "parameterized_input",
            "ParameterizedEndBrick": "parameterized_input",
            "SetVelocity": "physics_set_velocity",
            "TurnLeftSpeed": "physics_turn_left_speed",
            "TurnRightSpeed": "physics_turn_right_speed",
            "PlaySound": "play_sound",
            "ClearGraphicEffect": "clear_graphic_effect",
            "SetBackground": "set_background",
            "SetLook": "set_look",
            "Repeat": "repeat"
        ]
        let snake = aliases[typeName] ?? typeName.replacingOccurrences(
            of: "([a-z0-9])([A-Z])", with: "$1_$2", options: .regularExpression
        ).lowercased()
        return "brick_\(snake).xml"
    }

    private func androidHeight(for brick: Brick) -> CGFloat {
        if let layoutName = androidLayoutName(for: brick),
           let originalHeight = PocketCodeAndroidAssets.androidLayoutMinimumHeight(named: layoutName) {
            return originalHeight
        }
        if brick is CompositeBrick { return 96 }
        let parameterCount = (brick as? FormulaBrick)?.formulaMap.count ?? 0
        if parameterCount >= 3 { return 120 }
        if parameterCount == 2 { return 96 }
        return 72
    }

    private func androidBackground(for brick: Brick) -> UIImage? {
        if let layoutName = androidLayoutName(for: brick),
           let originalBackground = PocketCodeAndroidAssets.androidLayoutBackground(named: layoutName) {
            return originalBackground
        }
        guard let category = androidCategory(for: brick) else { return nil }
        let height = max(1, min(3, Int(androidHeight(for: brick) / 24) - 2))
        if brick is CompositeBrick {
            return PocketCodeAndroidAssets.controlBrickBackground(height: min(height, 2))
                ?? PocketCodeAndroidAssets.androidBrickDrawable(for: category, height: min(height, 2), control: true)
        }
        return PocketCodeAndroidAssets.brickBackground(for: category, height: height)
    }

    private func androidCategory(for brick: Brick) -> String? {
        return CatrobatBlockPalette.androidCategory(for: brick, legacyGroup: "")
    }
    private func color(for brick: Brick) -> UIColor {
        // AndroidCompatibleBrick inherits UserVariableSelectableBrick through
        // UserVariableBrickWithFormula, even when its Android type has no
        // variable picker. Only genuinely variable-selecting bricks use the
        // data/variable tint.
        let selectsVariable: Bool
        if let compatible = brick as? AndroidCompatibleBrick {
            selectsVariable = compatible.requiresVariableSelection
        } else {
            selectsVariable = brick is UserVariableSelectableBrick
        }
        if selectsVariable {
            return PocketCodeAndroidAssets.brickTint(for: "Данные")
                ?? UIColor(red: 0.22, green: 0.56, blue: 0.43, alpha: 1)
        }
        if brick is ForeverBrick || brick is RepeatBrick || brick is RepeatUntilBrick { return UIColor(red: 0.94, green: 0.52, blue: 0.13, alpha: 1) }
        if brick is IfLogicBeginBrick || brick is IfThenLogicBeginBrick { return UIColor(red: 0.20, green: 0.60, blue: 0.38, alpha: 1) }
        if brick is MoveNStepsBrick || brick is GoNStepsBackBrick || brick is PointInDirectionBrick || brick is IfOnEdgeBounceBrick || brick is TurnLeftBrick || brick is TurnRightBrick || brick is SetXBrick || brick is SetYBrick || brick is ChangeXByNBrick || brick is ChangeYByNBrick { return UIColor(red: 0.17, green: 0.48, blue: 0.82, alpha: 1) }
        if brick is ShowBrick || brick is HideBrick || brick is SetSizeToBrick || brick is ChangeSizeByNBrick || brick is SetTransparencyBrick || brick is ComeToFrontBrick || brick is SetLookByIndexBrick || brick is StampBrick || brick is ClearGraphicEffectBrick || brick is SetBrightnessBrick || brick is SetColorBrick { return UIColor(red: 0.55, green: 0.34, blue: 0.76, alpha: 1) }
        if brick is WaitBrick { return UIColor(red: 0.93, green: 0.62, blue: 0.16, alpha: 1) }
        if brick is PenDownBrick || brick is PenUpBrick || brick is SetPenSizeBrick { return UIColor(red: 0.05, green: 0.57, blue: 0.58, alpha: 1) }
        if brick is PlaySoundBrick || brick is StopAllSoundsBrick || brick is SpeakBrick || brick is SpeakAndWaitBrick || brick is SetVolumeToBrick || brick is ChangeVolumeByNBrick || brick is SetTempoBrick || brick is ChangeTempoByNBrick || brick is PauseForBeatsBrick || brick is ThinkBubbleBrick { return UIColor(red: 0.80, green: 0.30, blue: 0.45, alpha: 1) }
        if brick is ClearBackgroundBrick { return UIColor(red: 0.05, green: 0.57, blue: 0.58, alpha: 1) }
        if brick is SetBounceBrick || brick is SetMassBrick || brick is SetFrictionBrick { return UIColor(red: 0.22, green: 0.52, blue: 0.50, alpha: 1) }
        if brick is WaitUntilBrick || brick is ExitStageBrick { return UIColor(red: 0.94, green: 0.52, blue: 0.13, alpha: 1) }
        if let category = androidCategory(for: brick),
           let tint = PocketCodeAndroidAssets.brickTint(for: category) {
            return tint
        }
        return UIColor(red: 0.34, green: 0.39, blue: 0.47, alpha: 1)
    }
}

/// Large, forgiving touch surface with the interlocking silhouette used by Pocket Code.
private final class PocketCodeBrickCard: UIControl {
    private let heading = UILabel()
    private let subheading = UILabel()
    private let blockColor: UIColor
    private let controlShape: Bool
    private let androidBackgroundView = UIImageView()
    private let minimumHeight: CGFloat

    init(title: String, detail: String, color: UIColor, isControl: Bool, androidBackground: UIImage?, minimumHeight: CGFloat, layoutContent: UIView? = nil) {
        self.minimumHeight = minimumHeight
        self.blockColor = color
        self.controlShape = isControl
        super.init(frame: .zero)
        // Never expose a plain rectangular card when an Android drawable is
        // unavailable. The custom fallback below keeps the interlocking brick
        // silhouette until the original nine-patch/XML skin is available. 
        backgroundColor = .clear
        layer.cornerRadius = 0
        layer.borderWidth = 0
        androidBackgroundView.image = androidBackground
        androidBackgroundView.contentMode = .scaleToFill
        androidBackgroundView.isUserInteractionEnabled = false
        androidBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(androidBackgroundView)
        NSLayoutConstraint.activate([
            androidBackgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            androidBackgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            androidBackgroundView.topAnchor.constraint(equalTo: topAnchor),
            androidBackgroundView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        heading.text = title
        heading.textColor = .white
        heading.font = .systemFont(ofSize: 16, weight: .bold)
        subheading.text = detail
        subheading.textColor = UIColor.white.withAlphaComponent(0.86)
        subheading.font = .systemFont(ofSize: 13, weight: .medium)
        subheading.numberOfLines = 2
        let labels = UIStackView(arrangedSubviews: [heading, subheading])
        labels.axis = .vertical
        labels.spacing = 3
        labels.isUserInteractionEnabled = false
        heading.isUserInteractionEnabled = false
        subheading.isUserInteractionEnabled = false
        labels.translatesAutoresizingMaskIntoConstraints = false
        addSubview(labels)
        NSLayoutConstraint.activate([
            labels.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            labels.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            labels.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            labels.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            heightAnchor.constraint(greaterThanOrEqualToConstant: minimumHeight)
        ])
        if let layoutContent {
            labels.isHidden = true
            layoutContent.translatesAutoresizingMaskIntoConstraints = false
            addSubview(layoutContent)
            NSLayoutConstraint.activate([
                layoutContent.leadingAnchor.constraint(equalTo: leadingAnchor),
                layoutContent.trailingAnchor.constraint(equalTo: trailingAnchor),
                layoutContent.topAnchor.constraint(equalTo: topAnchor),
                layoutContent.bottomAnchor.constraint(equalTo: bottomAnchor),
                heightAnchor.constraint(greaterThanOrEqualToConstant: minimumHeight)
            ])
        }
        accessibilityTraits = .button
        accessibilityLabel = title + ". " + detail
    }

    required init?(coder: NSCoder) { return nil }

    // The entire visible block is the touch target, not just its text or connector tab.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return bounds.contains(point)
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard androidBackgroundView.image == nil,
              let context = UIGraphicsGetCurrentContext(),
              bounds.width > 32, bounds.height > 20 else { return }

        let w = bounds.width
        let h = bounds.height
        let tabLeft: CGFloat = controlShape ? 22 : 26
        let tabRight: CGFloat = controlShape ? 66 : 62
        let tabHeight: CGFloat = controlShape ? 9 : 7
        let radius: CGFloat = 5

        // A connected puzzle-brick outline: a raised upper connector and a
        // matching lower socket. This is deliberately not a rounded rectangle.
        let path = UIBezierPath()
        path.move(to: CGPoint(x: radius, y: tabHeight))
        path.addLine(to: CGPoint(x: tabLeft, y: tabHeight))
        path.addLine(to: CGPoint(x: tabLeft, y: 0))
        path.addLine(to: CGPoint(x: tabRight, y: 0))
        path.addLine(to: CGPoint(x: tabRight, y: tabHeight))
        path.addLine(to: CGPoint(x: w - radius, y: tabHeight))
        path.addQuadCurve(to: CGPoint(x: w, y: tabHeight + radius),
                          controlPoint: CGPoint(x: w, y: tabHeight))
        path.addLine(to: CGPoint(x: w, y: h - radius))
        path.addQuadCurve(to: CGPoint(x: w - radius, y: h),
                          controlPoint: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: tabRight, y: h))
        path.addLine(to: CGPoint(x: tabRight, y: h - tabHeight))
        path.addLine(to: CGPoint(x: tabLeft, y: h - tabHeight))
        path.addLine(to: CGPoint(x: tabLeft, y: h))
        path.addLine(to: CGPoint(x: radius, y: h))
        path.addQuadCurve(to: CGPoint(x: 0, y: h - radius),
                          controlPoint: CGPoint(x: 0, y: h))
        path.addLine(to: CGPoint(x: 0, y: tabHeight + radius))
        path.addQuadCurve(to: CGPoint(x: radius, y: tabHeight),
                          controlPoint: CGPoint(x: 0, y: tabHeight))
        path.close()

        context.setFillColor(blockColor.cgColor)
        context.addPath(path.cgPath)
        context.fillPath()
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
        context.setLineWidth(1)
        context.addPath(path.cgPath)
        context.strokePath()
    }
}

private final class AndroidFormulaFieldsViewController: UITableViewController {
    private let blockTitle: String
    private let fields: [AnyHashable]
    private let fieldTitle: (AnyHashable, Int) -> String
    private let fieldValue: (AnyHashable) -> String
    private let onSelect: (AnyHashable, UIViewController) -> Void

    init(blockTitle: String,
         fields: [AnyHashable],
         fieldTitle: @escaping (AnyHashable, Int) -> String,
         fieldValue: @escaping (AnyHashable) -> String,
         onSelect: @escaping (AnyHashable, UIViewController) -> Void) {
        self.blockTitle = blockTitle
        self.fields = fields
        self.fieldTitle = fieldTitle
        self.fieldValue = fieldValue
        self.onSelect = onSelect
        super.init(style: .insetGrouped)
        title = blockTitle
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: blockTitle)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done))
        tableView.rowHeight = 86
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AndroidFormulaField")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        fields.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "AndroidFormulaField", for: indexPath)
        let field = fields[indexPath.row]
        cell.contentView.subviews.forEach { $0.removeFromSuperview() }
        let titleLabel = UILabel()
        titleLabel.text = fieldTitle(field, indexPath.row)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = CatroidMaterial3.onSurfaceVariant
        let valueButton = UIButton(type: .system)
        valueButton.setTitle(fieldValue(field) + "  ▾", for: .normal)
        valueButton.contentHorizontalAlignment = .left
        valueButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        valueButton.titleLabel?.lineBreakMode = .byTruncatingTail
        valueButton.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
        valueButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        valueButton.contentEdgeInsets = UIEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        valueButton.layer.cornerRadius = 8
        valueButton.layer.borderWidth = 1
        valueButton.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.45).cgColor
        valueButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onSelect(field, self)
        }, for: .touchUpInside)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        valueButton.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(titleLabel)
        cell.contentView.addSubview(valueButton)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            valueButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 5),
            valueButton.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            valueButton.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            valueButton.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -8),
            valueButton.heightAnchor.constraint(equalToConstant: 36)
        ])
        cell.accessoryType = .none
        CatroidMaterial3.styleCell(cell)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect(fields[indexPath.row], self)
    }

    @objc private func done() {
        dismiss(animated: true)
    }
}


private struct AndroidBrickSettingRow {
    let title: String
    let value: () -> String
    let action: (UIViewController) -> Void
}

private final class AndroidBrickSettingsViewController: UITableViewController {
    private let blockTitle: String
    private let rows: [AndroidBrickSettingRow]

    init(blockTitle: String, rows: [AndroidBrickSettingRow]) {
        self.blockTitle = blockTitle
        self.rows = rows
        super.init(style: .insetGrouped)
        title = blockTitle
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: blockTitle)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done))
        tableView.rowHeight = 86
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AndroidBrickSetting")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "AndroidBrickSetting", for: indexPath)
        let row = rows[indexPath.row]
        cell.contentView.subviews.forEach { $0.removeFromSuperview() }
        let titleLabel = UILabel()
        titleLabel.text = row.title
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = CatroidMaterial3.onSurfaceVariant
        let valueButton = UIButton(type: .system)
        valueButton.setTitle(row.value() + "  ▾", for: .normal)
        valueButton.contentHorizontalAlignment = .left
        valueButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        valueButton.titleLabel?.lineBreakMode = .byTruncatingTail
        valueButton.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
        valueButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        valueButton.contentEdgeInsets = UIEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        valueButton.layer.cornerRadius = 8
        valueButton.layer.borderWidth = 1
        valueButton.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.45).cgColor
        valueButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            row.action(self)
        }, for: .touchUpInside)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        valueButton.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(titleLabel)
        cell.contentView.addSubview(valueButton)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            valueButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 5),
            valueButton.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            valueButton.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            valueButton.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -8),
            valueButton.heightAnchor.constraint(equalToConstant: 36)
        ])
        cell.accessoryType = .none
        CatroidMaterial3.styleCell(cell)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        rows[indexPath.row].action(self)
    }

    @objc private func done() {
        dismiss(animated: true)
    }
}
