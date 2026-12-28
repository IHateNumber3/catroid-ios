import UIKit

/// Pocket Code-style formula keyboard. Tokens are inserted into a single editable
/// expression; the parser converts the expression to the runtime Formula tree.
public final class FormulaExpressionEditorViewController: UIViewController, UIColorPickerViewControllerDelegate {
    private let initialValue: String
    private var variables: [String]
    private var lists: [String]
    private let onSave: (String) -> Void
    private let onCreateVariable: ((String) -> Void)?
    private var showsColorPicker = true
    private var pendingPickedColor: UIColor?
    private let colorButton = UIButton(type: .system)
    private let hexButton = UIButton(type: .system)
    private let field = UITextField()
    private let variableButton = UIButton(type: .system)
    private let listButton = UIButton(type: .system)
    private let category = UISegmentedControl(items: ["Матем.", "Логика", "Текст", "Списки", "Датчики", "Перем.", "Объекты"])
    private let keys = UIStackView()

    private let groups: [[String]] = [
        ["7", "8", "9", "÷", "(", ")", "4", "5", "6", "×", "^", "%", "1", "2", "3", "−", "π", "√(", "0", ".", "+", "⌫", "RAND(", "ABS(", "SIN(", "COS(", "TAN(", "LOG(", "LN(", "ROUND(", "SQRT(", "MIN(", "MAX(", "MOD(", "ARCSIN(", "ARCCOS(", "ARCTAN(", "ARCTAN2(", "EXP(", "POWER(", "FLOOR(", "CEIL("],
        ["AND", "OR", "NOT", "=", "≠", "<", ">", "≤", "≥", "TRUE", "FALSE", "IF(", "MULTI_FINGER_TOUCHED(", "COLLIDES_WITH_COLOR(", "COLOR_TOUCHES_COLOR(", "COLOR_EQUALS_COLOR("],
        ["JOIN(", "JOIN3(", "LENGTH(", "LETTER(", "SUBTEXT(", "REGEX(", "TEXT_BLOCK_FROM_CAMERA(", "TEXT_BLOCK_LANGUAGE_FROM_CAMERA("],
        ["NUMBER_OF_ITEMS(", "LIST_ITEM(", "CONTAINS(", "INDEX_OF_ITEM(", "FLATTEN("],
        Sensors.allCases.map(\.rawValue),
        [],
        ["MULTI_FINGER_X(", "MULTI_FINGER_Y(", "INDEX_CURRENT_TOUCH(", "ARDUINOANALOG(", "ARDUINODIGITAL(", "RASPIDIGITAL(", "COLOR_AT_XY(", "TEXT_BLOCK_X(", "TEXT_BLOCK_Y(", "TEXT_BLOCK_SIZE(", "ID_OF_DETECTED_OBJECT(", "OBJECT_WITH_ID_VISIBLE(" ]
    ]

    public init(value: String, variables: [String], lists: [String] = [], onCreateVariable: ((String) -> Void)? = nil, showsColorPicker: Bool = false, onSave: @escaping (String) -> Void) {
        initialValue = value
        self.variables = variables
        self.lists = lists
        self.onCreateVariable = onCreateVariable
        self.showsColorPicker = showsColorPicker
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
        title = "Редактор формул"
    }

    required init?(coder: NSCoder) { nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Редактор формул")
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(save))
        field.text = initialValue
        field.borderStyle = .none
        CatroidMaterial3.styleTextField(field)
        field.font = .monospacedSystemFont(ofSize: 20, weight: .medium)
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.clearButtonMode = .whileEditing
        category.selectedSegmentIndex = 0
        category.addTarget(self, action: #selector(changeCategory), for: .valueChanged)
        variableButton.setTitle("▦  Выбрать переменную", for: .normal)
        variableButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        variableButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        variableButton.setTitleColor(CatroidMaterial3.primary, for: .normal)
        variableButton.layer.cornerRadius = 12
        variableButton.layer.borderWidth = 1
        variableButton.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.55).cgColor
        variableButton.addTarget(self, action: #selector(chooseVariable), for: .touchUpInside)
        variableButton.translatesAutoresizingMaskIntoConstraints = false
        listButton.setTitle("☷  Выбрать список", for: .normal)
        listButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        listButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        listButton.setTitleColor(CatroidMaterial3.primary, for: .normal)
        listButton.layer.cornerRadius = 12
        listButton.layer.borderWidth = 1
        listButton.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.55).cgColor
        listButton.addTarget(self, action: #selector(chooseList), for: .touchUpInside)
        listButton.translatesAutoresizingMaskIntoConstraints = false
        colorButton.setTitle("🎨  Цвет", for: .normal)
        colorButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        colorButton.setTitleColor(CatroidMaterial3.primary, for: .normal)
        colorButton.layer.cornerRadius = 12
        colorButton.addTarget(self, action: #selector(openColorPicker), for: .touchUpInside)
        colorButton.translatesAutoresizingMaskIntoConstraints = false
        colorButton.isHidden = !showsColorPicker
        hexButton.setTitle("HEX: " + (field.text ?? "#FFFFFF"), for: .normal)
        hexButton.titleLabel?.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        hexButton.addTarget(self, action: #selector(editHex), for: .touchUpInside)
        hexButton.translatesAutoresizingMaskIntoConstraints = false
        hexButton.isHidden = !showsColorPicker
        keys.axis = .vertical
        keys.spacing = 8
        keys.distribution = .fill
        keys.translatesAutoresizingMaskIntoConstraints = false
        field.translatesAutoresizingMaskIntoConstraints = false
        category.translatesAutoresizingMaskIntoConstraints = false
        // Keep the expression input and every keyboard key at a fixed,
        // touch-friendly size. Only the key grid scrolls when vertical space is tight.
        let actionRow = UIStackView(arrangedSubviews: [variableButton, listButton])
        actionRow.axis = .horizontal
        actionRow.spacing = 8
        actionRow.distribution = .fillEqually
        actionRow.translatesAutoresizingMaskIntoConstraints = false

        let colorRow = UIStackView(arrangedSubviews: [colorButton, hexButton])
        colorRow.axis = .horizontal
        colorRow.spacing = 8
        colorRow.distribution = .fillEqually
        colorRow.translatesAutoresizingMaskIntoConstraints = false
        colorRow.isHidden = !showsColorPicker

        let categoryScroll = UIScrollView()
        categoryScroll.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll.showsHorizontalScrollIndicator = false
        categoryScroll.alwaysBounceHorizontal = true
        categoryScroll.addSubview(category)

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .interactive
        scroll.addSubview(keys)

        field.translatesAutoresizingMaskIntoConstraints = false
        category.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(field)
        view.addSubview(actionRow)
        view.addSubview(colorRow)
        view.addSubview(categoryScroll)
        view.addSubview(scroll)

        // Required compression resistance prevents UIKit's sheet/layout solver
        // from shrinking the expression or keyboard controls into tiny strips.
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        actionRow.setContentCompressionResistancePriority(.required, for: .vertical)
        colorRow.setContentCompressionResistancePriority(.required, for: .vertical)
        categoryScroll.setContentCompressionResistancePriority(.required, for: .vertical)
        keys.setContentCompressionResistancePriority(.required, for: .vertical)

        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            field.heightAnchor.constraint(equalToConstant: 56),

            actionRow.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 8),
            actionRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            actionRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            actionRow.heightAnchor.constraint(equalToConstant: 42),

            colorRow.topAnchor.constraint(equalTo: actionRow.bottomAnchor, constant: 6),
            colorRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            colorRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            colorRow.heightAnchor.constraint(equalToConstant: 38),

            categoryScroll.topAnchor.constraint(equalTo: showsColorPicker ? colorRow.bottomAnchor : actionRow.bottomAnchor, constant: 8),
            categoryScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            categoryScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            categoryScroll.heightAnchor.constraint(equalToConstant: 36),

            category.leadingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.leadingAnchor),
            category.trailingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.trailingAnchor),
            category.topAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.topAnchor),
            category.bottomAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.bottomAnchor),
            category.widthAnchor.constraint(equalToConstant: 7 * 76),
            category.heightAnchor.constraint(equalTo: categoryScroll.frameLayoutGuide.heightAnchor),

            scroll.topAnchor.constraint(equalTo: categoryScroll.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),

            keys.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            keys.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor)
        ])
        renderKeys()
    }

    @objc private func changeCategory() { renderKeys() }

    @objc private func openColorPicker() {
        let picker = UIColorPickerViewController()
        picker.delegate = self
        picker.supportsAlpha = false
        picker.selectedColor = Self.firstColor(in: field.text ?? "").flatMap { Self.color(from: $0) } ?? .white
        present(picker, animated: true)
    }

    public func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
        pendingPickedColor = viewController.selectedColor
    }

    public func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        applyColor(pendingPickedColor ?? viewController.selectedColor)
        pendingPickedColor = nil
    }

    private func applyColor(_ color: UIColor) {
        var red: CGFloat = 1, green: CGFloat = 1, blue: CGFloat = 1
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let hex = String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
        hexButton.setTitle("HEX: " + hex, for: .normal)
        insert("'\(hex)'")
    }

    @objc private func editHex() {
        let alert = UIAlertController(title: "Цвет HEX", message: "Введи #RRGGBB. Можно скопировать или вставить значение.", preferredStyle: .alert)
        alert.addTextField { text in
            text.placeholder = "#RRGGBB"
            text.text = Self.firstColor(in: self.field.text ?? "") ?? "#FFFFFF"
            text.autocapitalizationType = .allCharacters
            text.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "Копировать", style: .default) { [weak alert] _ in
            UIPasteboard.general.string = alert?.textFields?.first?.text
        })
        alert.addAction(UIAlertAction(title: "Вставить", style: .default) { [weak self] _ in
            guard let self, let value = UIPasteboard.general.string else { return }
            self.applyHex(value)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let value = alert?.textFields?.first?.text else { return }
            self.applyHex(value)
        })
        present(alert, animated: true)
    }

    private func applyHex(_ raw: String) {
        let hex = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard Self.color(from: hex) != nil else { return }
        guard let color = Self.color(from: hex) else { return }
        applyColor(color)
    }

    private static func firstColor(in expression: String) -> String? {
        guard let range = expression.range(of: "#[0-9A-Fa-f]{6}", options: .regularExpression) else { return nil }
        return String(expression[range])
    }

    private static func color(from raw: String) -> UIColor? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard value.count == 6, let number = UInt64(value, radix: 16) else { return nil }
        return UIColor(red: CGFloat((number >> 16) & 255) / 255,
                       green: CGFloat((number >> 8) & 255) / 255,
                       blue: CGFloat(number & 255) / 255, alpha: 1)
    }

    public func updateVariables(_ names: [String]) {
        variables = Array(NSOrderedSet(array: names)).compactMap { $0 as? String }.sorted()
        if category.selectedSegmentIndex == 5 { renderKeys() }
    }

    @objc private func chooseVariable() {
        let sheet = UIAlertController(title: "Выбрать переменную", message: "Переменная вставится в текущую позицию курсора.", preferredStyle: .actionSheet)
        for name in variables {
            sheet.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in self?.insert(name) })
        }
        sheet.addAction(UIAlertAction(title: "＋ Создать переменную…", style: .default) { [weak self] _ in self?.promptForVariable() })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = variableButton; pop.sourceRect = variableButton.bounds }
        present(sheet, animated: true)
    }

    public func updateLists(_ names: [String]) {
        lists = Array(NSOrderedSet(array: names)).compactMap { $0 as? String }.sorted()
    }

    @objc private func chooseList() {
        let sheet = UIAlertController(title: "Выбрать список", message: "Список вставится в текущую позицию формулы.", preferredStyle: .actionSheet)
        if lists.isEmpty {
            sheet.message = "В этом проекте пока нет списков."
        }
        for name in lists {
            sheet.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in self?.insert(name) })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = listButton; pop.sourceRect = listButton.bounds }
        present(sheet, animated: true)
    }

    private func promptForVariable() {
        let alert = UIAlertController(title: "Новая переменная", message: "Создай переменную и сразу вставь её в формулу.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Например, Счёт"; $0.autocapitalizationType = .words }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать и вставить", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            guard !self.variables.contains(name) else { self.insert(name); return }
            self.onCreateVariable?(name)
            self.variables.append(name)
            self.variables.sort()
            self.insert(name)
            if self.category.selectedSegmentIndex == 5 { self.renderKeys() }
        })
        present(alert, animated: true)
    }

    /// Localized captions mirror the original Pocket Code formula keyboard.
    /// The raw token is still inserted, so parsing and saved XML remain canonical.
    private func displayTitle(for token: String) -> String {
        let language = Locale.current.languageCode ?? "en"
        let russian = language == "ru"
        let labels: [String: (String, String)] = [
            "SIN(": ("синус", "sine"), "COS(": ("косинус", "cosine"),
            "TAN(": ("тангенс", "tangent"), "LN(": ("натуральный логарифм", "natural logarithm"),
            "LOG(": ("десятичный логарифм", "decimal logarithm"), "SQRT(": ("квадратный корень", "square root"),
            "RAND(": ("случайное число", "random value"), "ABS(": ("модуль", "absolute value"),
            "PI": ("пи", "pi"), "ROUND(": ("округлить", "round"),
            "MOD(": ("остаток от деления", "modulo"), "ARCSIN(": ("арксинус", "arcsine"),
            "ARCCOS(": ("арккосинус", "arccosine"), "ARCTAN(": ("арктангенс", "arctangent"),
            "ARCTAN2(": ("арктангенс 2", "arctangent 2"), "EXP(": ("экспонента", "exponent"),
            "POWER(": ("степень", "power"), "FLOOR(": ("округлить вниз", "floor"),
            "CEIL(": ("округлить вверх", "ceiling"), "MAX(": ("максимум", "maximum"),
            "MIN(": ("минимум", "minimum"), "IF(": ("если — то — иначе", "if then else"),
            "TRUE": ("истина", "true"), "FALSE": ("ложь", "false"),
            "LENGTH(": ("длина", "length"), "LETTER(": ("символ", "letter"),
            "SUBTEXT(": ("часть текста", "subtext"), "JOIN(": ("объединить текст", "join"),
            "JOIN3(": ("объединить три текста", "join three"), "REGEX(": ("регулярное выражение", "regular expression"),
            "LIST_ITEM(": ("элемент списка", "list item"), "CONTAINS(": ("содержит", "contains"),
            "INDEX_OF_ITEM(": ("индекс элемента", "item index"), "NUMBER_OF_ITEMS(": ("количество элементов", "number of items"),
            "FLATTEN(": ("развернуть список", "flatten list"),
            "MULTI_FINGER_X(": ("X касания", "touch X"), "MULTI_FINGER_Y(": ("Y касания", "touch Y"),
            "MULTI_FINGER_TOUCHED(": ("есть касание", "is touched"), "INDEX_CURRENT_TOUCH(": ("индекс касания", "touch index"),
            "COLLIDES_WITH_COLOR(": ("касается цвета", "touches color"), "COLOR_TOUCHES_COLOR(": ("цвет касается цвета", "color touches color"),
            "COLOR_AT_XY(": ("цвет в точке", "color at position"), "COLOR_EQUALS_COLOR(": ("цвет совпадает", "color matches"),
            "TEXT_BLOCK_X(": ("X текстового блока", "text block X"), "TEXT_BLOCK_Y(": ("Y текстового блока", "text block Y"),
            "TEXT_BLOCK_SIZE(": ("размер текстового блока", "text block size"),
            "TEXT_BLOCK_FROM_CAMERA(": ("текст с камеры", "text from camera"),
            "TEXT_BLOCK_LANGUAGE_FROM_CAMERA(": ("язык текста с камеры", "text language from camera"),
            "ID_OF_DETECTED_OBJECT(": ("ID найденного объекта", "detected object ID"),
            "OBJECT_WITH_ID_VISIBLE(": ("объект с ID виден", "object with ID visible"),
            "ARDUINOANALOG(": ("аналоговый вход Arduino", "Arduino analog pin"),
            "ARDUINODIGITAL(": ("цифровой вход Arduino", "Arduino digital pin"),
            "RASPIDIGITAL(": ("цифровой вход Raspberry Pi", "Raspberry Pi digital pin"),
            "AND": ("и", "and"), "OR": ("или", "or"), "NOT": ("не", "not")
        ]
        if let label = labels[token] { return russian ? label.0 : label.1 }
        if token == "⌫" { return token }
        if token.range(of: #"^[A-Z][A-Z0-9_]*$"#, options: .regularExpression) != nil {
            let words = token.lowercased().replacingOccurrences(of: "_", with: " ")
            return words.prefix(1).uppercased() + words.dropFirst()
        }
        return token
    }

    private func renderKeys() {
        keys.arrangedSubviews.forEach { keys.removeArrangedSubview($0); $0.removeFromSuperview() }
        var values = groups[category.selectedSegmentIndex]
        if category.selectedSegmentIndex == 5 { values = variables }
        if values.isEmpty {
            let hint = UILabel()
            hint.text = "Создай переменную кнопкой «Переменные» в редакторе блоков."
            hint.textColor = CatroidMaterial3.onSurfaceVariant
            hint.numberOfLines = 0
            keys.addArrangedSubview(hint)
            return
        }
        for offset in stride(from: 0, to: values.count, by: 4) {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 7
            row.distribution = .fillEqually
            row.heightAnchor.constraint(equalToConstant: 50).isActive = true
            row.setContentCompressionResistancePriority(.required, for: .vertical)
            for value in values[offset..<min(offset + 4, values.count)] {
                let button = UIButton(type: .system)
                button.setTitle(displayTitle(for: value), for: .normal)
                button.accessibilityLabel = displayTitle(for: value)
                button.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
                button.titleLabel?.adjustsFontSizeToFitWidth = true
                button.backgroundColor = CatroidMaterial3.surfaceContainerHigh
                button.layer.cornerRadius = 14
                button.layer.cornerCurve = .continuous
                button.layer.borderWidth = 1
                button.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.45).cgColor
                button.heightAnchor.constraint(equalToConstant: 50).isActive = true
                button.setContentCompressionResistancePriority(.required, for: .vertical)
                button.addAction(UIAction { [weak self] _ in self?.insert(value) }, for: .touchUpInside)
                row.addArrangedSubview(button)
            }
            while row.arrangedSubviews.count < 4 {
                let spacer = UIView()
                row.addArrangedSubview(spacer)
            }
            keys.addArrangedSubview(row)
        }
    }

    private func insert(_ token: String) {
        guard let text = field.text else { field.text = token; return }
        if token == "⌫" {
            if let range = field.selectedTextRange,
               let previous = field.position(from: range.start, offset: -1),
               let deletion = field.textRange(from: previous, to: range.start) {
                field.replace(deletion, withText: "")
            } else if !text.isEmpty {
                field.text = String(text.dropLast())
            }
            return
        }
        let replacements = ["×": "*", "÷": "/", "−": "-", "π": "PI", "√(": "SQRT("]
        let value = replacements[token] ?? token
        if let range = field.selectedTextRange {
            field.replace(range, withText: value)
        } else {
            field.text = text + value
        }
    }

    @objc private func cancel() { dismiss(animated: true) }
    @objc private func save() {
        let value = field.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty else { return }
        onSave(value)
        dismiss(animated: true)
    }
}
