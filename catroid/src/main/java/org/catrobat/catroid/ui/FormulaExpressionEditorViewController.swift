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
        colorButton.setTitle(Locale.current.languageCode == "ru" ? "🎨  Цвет" : "🎨  Color", for: .normal)
        colorButton.backgroundColor = CatroidMaterial3.surfaceContainerHigh
        colorButton.setTitleColor(CatroidMaterial3.primary, for: .normal)
        colorButton.layer.cornerRadius = 12
        colorButton.addTarget(self, action: #selector(openColorPicker), for: .touchUpInside)
        colorButton.translatesAutoresizingMaskIntoConstraints = false
        colorButton.isHidden = !showsColorPicker
        hexButton.setTitle("HEX: " + (Self.firstColor(in: field.text ?? "") ?? "#FFFFFF"), for: .normal)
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

    /// Localized captions from Pocket Code's original formula editor resources.
    /// Only the caption is translated; the canonical token is inserted unchanged.
    private func displayTitle(for token: String) -> String {
        let language = Locale.current.languageCode ?? "en"
        let russian = language == "ru"
        let key = token.hasSuffix("(") ? String(token.dropLast()) : token
        let labels: [String: (String, String)] = [
            "DIVIDE": ("÷", "÷"),
            "MULT": ("×", "×"),
            "MINUS": ("-", "-"),
            "PLUS": ("+", "+"),
            "SIN": ("синус", "sine"),
            "COS": ("косинус", "cosine"),
            "TAN": ("тангенс", "tangent"),
            "LN": ("натуральный логарифм", "natural logarithm"),
            "LOG": ("десятичный логарифм", "decimal logarithm"),
            "PI": ("пи", "pi"),
            "SQRT": ("квадратный корень", "square root"),
            "RAND": ("случайное значение от до", "random value from to"),
            "ABS": ("абсолютное значение", "absolute value"),
            "ROUND": ("округлить", "round"),
            "MOD": ("остаток от деления", "modulo"),
            "ARCSIN": ("арксинус", "arcsine"),
            "ARCCOS": ("арккосинус", "arccosine"),
            "ARCTAN": ("арктангенс", "arctangent"),
            "ARCTAN2": ("арктангенс2", "arctangent2"),
            "EXP": ("экспонента", "exponent"),
            "POWER": ("степень", "power"),
            "FLOOR": ("округлить к меньшему", "floor"),
            "CEIL": ("округлить к большему", "ceiling"),
            "MAX": ("максимум из", "maximum of"),
            "MIN": ("минимум из", "minimum of"),
            "IF_THEN_ELSE": ("если то иначе", "if then else"),
            "TRUE": ("истина", "true"),
            "FALSE": ("ложь", "false"),
            "LENGTH": ("длина", "length"),
            "NUMBER_OF_ITEMS": ("количество элементов", "number of items"),
            "LETTER": ("символ", "letter"),
            "SUBTEXT": ("подстрока", "subtext"),
            "JOIN": ("соединить", "join"),
            "JOIN3": ("соединить", "join"),
            "REGEX": ("регулярное выражение", "regular expression"),
            "FLATTEN": ("объединить элементы", "flatten"),
            "DRONE_BATTERY_STATUS": ("состояние батареи дрона", "drone battery status"),
            "DRONE_EMERGENCY_STATE": ("аварийное состояние дрона", "drone emergency state"),
            "DRONE_FLYING": ("дрон летает", "drone flying"),
            "DRONE_INITIALIZED": ("дрон инициализирован", "drone initialized"),
            "DRONE_USB_ACTIVE": ("usb дрона активен", "drone usb active"),
            "DRONE_USB_REMAINING_TIME": ("оставшееся время usb дрона", "drone usb remaining time"),
            "DRONE_CAMERA_READY": ("камера дрона готова", "drone camera ready"),
            "DRONE_RECORD_READY": ("дрон готов к записи", "drone record ready"),
            "DRONE_RECORDING": ("камера дрона записывает", "drone camera recording"),
            "DRONE_NUM_FRAMES": ("количество кадров камеры дрона", "drone camera number of frames"),
            "ARDUINOANALOG": ("аналоговый пин arduino", "arduino analog pin"),
            "FINGER_X": ("x касания сцены", "stage touch x"),
            "FINGER_Y": ("y касания сцены", "stage touch y"),
            "FINGER_TOUCHED": ("сцена нажата", "stage is touched"),
            "MULTI_FINGER_X": ("x касания сцены", "stage touch x"),
            "MULTI_FINGER_Y": ("y касания сцены", "stage touch y"),
            "MULTI_FINGER_TOUCHED": ("сцена нажата", "stage is touched"),
            "INDEX_CURRENT_TOUCH": ("индекс текущего касания", "index of current touch"),
            "LAST_FINGER_INDEX": ("индекс последнего касания сцены", "last stage touch index"),
            "NUMBER_CURRENT_TOUCHES": ("количество одновременных касаний", "number of current touches"),
            "LIST_ITEM": ("элемент", "item"),
            "CONTAINS": ("содержит", "contains"),
            "INDEX_OF_ITEM": ("индекс элемента", "item's index"),
            "COLOR_AT_XY": ("цвет в точке x y", "color at x y"),
            "COLOR_EQUALS_COLOR": ("цвет равен цвету с допуском в %", "color equals color with % tolerance"),
            "X_ACCELERATION": ("ускорение по оси X", "acceleration x"),
            "Y_ACCELERATION": ("ускорение по оси Y", "acceleration y"),
            "Z_ACCELERATION": ("ускорение по оси Z", "acceleration z"),
            "COMPASS_DIRECTION": ("направление компаса", "compass direction"),
            "LATITUDE": ("широта", "latitude"),
            "LONGITUDE": ("долгота", "longitude"),
            "LOCATION_ACCURACY": ("точность местоположения", "location accuracy"),
            "ALTITUDE": ("высота", "altitude"),
            "USER_LANGUAGE": ("язык пользователя", "user language"),
            "X_INCLINATION": ("наклон по оси X", "inclination x"),
            "Y_INCLINATION": ("наклон по оси Y", "inclination y"),
            "FACE_DETECTED": ("видно первое лицо", "first face is visible"),
            "FACE_SIZE": ("размер первого лица", "first face size"),
            "FACE_X": ("положение первого лица по оси X", "first face x position"),
            "FACE_Y": ("положение первого лица по оси Y", "first face y position"),
            "SECOND_FACE_DETECTED": ("видно второе лицо", "second face is visible"),
            "SECOND_FACE_SIZE": ("размер второго лица", "second face size"),
            "SECOND_FACE_X": ("положение второго лица по оси X", "second face x position"),
            "SECOND_FACE_Y": ("положение второго лица по оси Y", "second face y position"),
            "HEAD_TOP_X": ("макушка по оси X", "head top x"),
            "HEAD_TOP_Y": ("макушка по оси Y", "head top y"),
            "NECK_X": ("шея по оси X", "neck x"),
            "NECK_Y": ("шея по оси Y", "neck y"),
            "NOSE_X": ("нос по оси X", "nose x"),
            "NOSE_Y": ("нос по оси Y", "nose y"),
            "LEFT_EYE_INNER_X": ("внутренний угол левого глаза по оси X", "left eye inner x"),
            "LEFT_EYE_INNER_Y": ("внутренний угол левого глаза по оси Y", "left eye inner y"),
            "LEFT_EYE_CENTER_X": ("центр левого глаза по оси X", "left eye center x"),
            "LEFT_EYE_CENTER_Y": ("центр левого глаза по оси Y", "left eye center y"),
            "LEFT_EYE_OUTER_X": ("внешний угол левого глаза по оси X", "left eye outer x"),
            "LEFT_EYE_OUTER_Y": ("внешний угол левого глаза по оси Y", "left eye outer y"),
            "RIGHT_EYE_INNER_X": ("внутренний угол правого глаза по оси X", "right eye inner x"),
            "RIGHT_EYE_INNER_Y": ("внутренний угол правого глаза по оси Y", "right eye inner y"),
            "RIGHT_EYE_CENTER_X": ("центр правого глаза по оси X", "right eye center x"),
            "RIGHT_EYE_CENTER_Y": ("центр правого глаза по оси Y", "right eye center y"),
            "RIGHT_EYE_OUTER_X": ("внешний угол правого глаза по оси X", "right eye outer x"),
            "RIGHT_EYE_OUTER_Y": ("внешний угол правого глаза по оси Y", "right eye outer y"),
            "LEFT_EAR_X": ("левое ухо по оси X", "left ear x"),
            "LEFT_EAR_Y": ("левое ухо по оси Y", "left ear y"),
            "RIGHT_EAR_X": ("правое ухо по оси X", "right ear x"),
            "RIGHT_EAR_Y": ("правое ухо по оси Y", "right ear y"),
            "MOUTH_LEFT_CORNER_X": ("левый угол рта по оси X", "mouth left corner x"),
            "MOUTH_LEFT_CORNER_Y": ("левый угол рта по оси Y", "mouth left corner y"),
            "MOUTH_RIGHT_CORNER_X": ("правый угол рта по оси X", "mouth right corner x"),
            "MOUTH_RIGHT_CORNER_Y": ("правый угол рта по оси Y", "mouth right corner y"),
            "LEFT_SHOULDER_X": ("левое плечо по оси X", "left shoulder x"),
            "LEFT_SHOULDER_Y": ("левое плечо по оси Y", "left shoulder y"),
            "RIGHT_SHOULDER_X": ("правое плечо по оси X", "right shoulder x"),
            "RIGHT_SHOULDER_Y": ("правое плечо по оси Y", "right shoulder y"),
            "LEFT_ELBOW_X": ("левый локоть по оси X", "left elbow x"),
            "LEFT_ELBOW_Y": ("левый локоть по оси Y", "left elbow y"),
            "RIGHT_ELBOW_X": ("правый локоть по оси X", "right elbow x"),
            "RIGHT_ELBOW_Y": ("правый локоть по оси Y", "right elbow y"),
            "LEFT_WRIST_X": ("левое запястье по оси X", "left wrist x"),
            "LEFT_WRIST_Y": ("левое запястье по оси Y", "left wrist y"),
            "RIGHT_WRIST_X": ("правое запястье по оси X", "right wrist x"),
            "RIGHT_WRIST_Y": ("правое запястье по оси Y", "right wrist y"),
            "LEFT_PINKY_X": ("сустав мизинца левой руки по оси X", "left pinky knuckle x"),
            "LEFT_PINKY_Y": ("сустав мизинца левой руки по оси Y", "left pinky knuckle y"),
            "RIGHT_PINKY_X": ("сустав мизинца правой руки по оси X", "right pinky knuckle x"),
            "RIGHT_PINKY_Y": ("сустав мизинца правой руки по оси Y", "right pinky knuckle y"),
            "LEFT_INDEX_X": ("сустав указательного пальца левой руки по оси X", "left index knuckle x"),
            "LEFT_INDEX_Y": ("сустав указательного пальца левой руки по оси Y", "left index knuckle y"),
            "RIGHT_INDEX_X": ("сустав указательного пальца правой руки по оси X", "right index knuckle x"),
            "RIGHT_INDEX_Y": ("сустав указательного пальца правой руки по оси Y", "right index knuckle y"),
            "LEFT_THUMB_X": ("сустав большого пальца левой руки по оси X", "left thumb knuckle x"),
            "LEFT_THUMB_Y": ("сустав большого пальца левой руки по оси Y", "left thumb knuckle y"),
            "RIGHT_THUMB_X": ("сустав большого пальца правой руки по оси X", "right thumb knuckle x"),
            "RIGHT_THUMB_Y": ("сустав большого пальца правой руки по оси Y", "right thumb knuckle y"),
            "LEFT_HIP_X": ("левое бедро по оси X", "left hip x"),
            "LEFT_HIP_Y": ("левое бедро по оси Y", "left hip y"),
            "RIGHT_HIP_X": ("правое бедро по оси X", "right hip x"),
            "RIGHT_HIP_Y": ("правое бедро по оси Y", "right hip y"),
            "LEFT_KNEE_X": ("левое колено по оси X", "left knee x"),
            "LEFT_KNEE_Y": ("левое колено по оси Y", "left knee y"),
            "RIGHT_KNEE_X": ("правое колено по оси X", "right knee x"),
            "RIGHT_KNEE_Y": ("правое колено по оси Y", "right knee y"),
            "LEFT_ANKLE_X": ("левая лодыжка по оси X", "left ankle x"),
            "LEFT_ANKLE_Y": ("левая лодыжка по оси Y", "left ankle y"),
            "RIGHT_ANKLE_X": ("правая лодыжка по оси X", "right ankle x"),
            "RIGHT_ANKLE_Y": ("правая лодыжка по оси Y", "right ankle y"),
            "LEFT_HEEL_X": ("левая пятка по оси X", "left heel x"),
            "LEFT_HEEL_Y": ("левая пятка по оси Y", "left heel y"),
            "RIGHT_HEEL_X": ("правая пятка по оси X", "right heel x"),
            "RIGHT_HEEL_Y": ("правая пятка по оси Y", "right heel y"),
            "LEFT_FOOT_INDEX_X": ("носок левой ноги по оси X", "left foot index x"),
            "LEFT_FOOT_INDEX_Y": ("носок левой ноги по оси Y", "left foot index y"),
            "RIGHT_FOOT_INDEX_X": ("носок правой ноги по оси X", "right foot index x"),
            "RIGHT_FOOT_INDEX_Y": ("носок правой ноги по оси Y", "right foot index y"),
            "TEXT_FROM_CAMERA": ("текст с камеры", "text from camera"),
            "TEXT_BLOCKS_NUMBER": ("количество текстовых блоков", "number of text blocks"),
            "TEXT_BLOCK_X": ("текстовый блок по оси X с камеры", "text block x from camera"),
            "TEXT_BLOCK_Y": ("текстовый блок по оси Y с камеры", "text block y from camera"),
            "TEXT_BLOCK_SIZE": ("размер текстового блока с камеры", "text block size from camera"),
            "TEXT_BLOCK_FROM_CAMERA": ("текстовый блок с камеры", "text block from camera"),
            "TEXT_BLOCK_LANGUAGE_FROM_CAMERA": ("язык текстового блока с камеры", "text block language from camera"),
            "GAMEPAD_A_PRESSED": ("на геймпаде нажата A", "gamepad A pressed"),
            "GAMEPAD_B_PRESSED": ("на геймпаде нажата B", "gamepad B pressed"),
            "GAMEPAD_UP_PRESSED": ("на геймпаде нажата \"вверх\"", "gamepad up pressed"),
            "GAMEPAD_DOWN_PRESSED": ("на геймпаде нажата \"вниз\"", "gamepad down pressed"),
            "GAMEPAD_LEFT_PRESSED": ("на геймпаде нажата \"влево\"", "gamepad left pressed"),
            "GAMEPAD_RIGHT_PRESSED": ("на геймпаде нажата \"вправо\"", "gamepad right pressed"),
            "NXT_SENSOR_1": ("NXT датчик 1", "NXT sensor 1"),
            "NXT_SENSOR_2": ("NXT датчик 2", "NXT sensor 2"),
            "NXT_SENSOR_3": ("NXT датчик 3", "NXT sensor 3"),
            "NXT_SENSOR_4": ("NXT датчик 4", "NXT sensor 4"),
            "EV3_SENSOR_1": ("EV3 датчик 1", "EV3 sensor 1"),
            "EV3_SENSOR_2": ("EV3 датчик 2", "EV3 sensor 2"),
            "EV3_SENSOR_3": ("EV3 датчик 3", "EV3 sensor 3"),
            "EV3_SENSOR_4": ("EV3 датчик 4", "EV3 sensor 4"),
            "PHIRO_FRONT_LEFT": ("передний левый датчик phiro", "phiro front left sensor"),
            "PHIRO_FRONT_RIGHT": ("передний правый датчик phiro", "phiro front right sensor"),
            "PHIRO_SIDE_LEFT": ("левый боковой датчик phiro", "phiro side left sensor"),
            "PHIRO_SIDE_RIGHT": ("правый боковой датчик phiro", "phiro side right sensor"),
            "PHIRO_BOTTOM_LEFT": ("левый нижний датчик phiro", "phiro bottom left sensor"),
            "PHIRO_BOTTOM_RIGHT": ("правый нижний датчик phiro", "phiro bottom right sensor"),
            "NFC_TAG_ID": ("ID NFC-метки", "nfc tag id"),
            "NFC_TAG_MESSAGE": ("сообщение NFC-метки", "nfc tag message"),
            "LOUDNESS": ("громкость", "loudness"),
            "STAGE_WIDTH": ("ширина сцены", "stage width"),
            "STAGE_HEIGHT": ("высота сцены", "stage height"),
            "TIMER": ("таймер", "timer"),
            "DATE_YEAR": ("год", "year"),
            "DATE_MONTH": ("месяц", "month"),
            "DATE_DAY": ("день", "day"),
            "DATE_WEEKDAY": ("день недели", "weekday"),
            "TIME_HOUR": ("час", "hour"),
            "TIME_MINUTE": ("минута", "minute"),
            "TIME_SECOND": ("секунда", "second"),
            "OBJECT_X": ("координата X", "position x"),
            "OBJECT_Y": ("координата Y", "position y"),
            "OBJECT_TRANSPARENCY": ("прозрачность", "transparency"),
            "OBJECT_BRIGHTNESS": ("яркость", "brightness"),
            "OBJECT_COLOR": ("цвет", "color"),
            "OBJECT_SIZE": ("размер", "size"),
            "MOTION_DIRECTION": ("направление движения", "motion direction"),
            "LOOK_DIRECTION": ("направление образа", "look direction"),
            "OBJECT_LAYER": ("слой", "layer"),
            "COLOR_TOUCHES_COLOR": ("цвет касается цвета", "color touches color"),
            "OBJECT_X_VELOCITY": ("скорость по оси X", "x velocity"),
            "OBJECT_Y_VELOCITY": ("скорость по оси Y", "y velocity"),
            "OBJECT_ANGULAR_VELOCITY": ("угловая скорость", "angular velocity"),
            "OBJECT_NUMBER_OF_LOOKS": ("количество образов", "number of looks"),
            "OBJECT_DISTANCE_TO": ("расстояние до точки касания", "distance to touch position"),
            "LOGICAL_NOT": ("не", "not"),
            "NOT_EQUAL": ("≠", "≠"),
            "EQUAL": ("=", "="),
            "GREATER_OR_EQUAL": ("≥", "≥"),
            "GREATER_THAN": (">", ">"),
            "LOGICAL_AND": ("и", "and"),
            "LOGICAL_OR": ("или", "or"),
            "SMALLER_OR_EQUAL": ("≤", "≤"),
            "SMALLER_THAN": ("<", "<"),
            "SPEECH_RECOGNITION_LANGUAGE": ("язык прослушивания", "listening language"),
            "ID_OF_DETECTED_OBJECT": ("ID обнаруженного объекта", "ID of detected object"),
            "OBJECT_WITH_ID_VISIBLE": ("объект с ID виден", "object with ID visible"),
            "IF": ("если то иначе", "if then else"),
            "COLLIDES_WITH_COLOR": ("касается цвета", "touches color"),
            "ARDUINODIGITAL": ("цифровой пин arduino", "arduino digital pin"),
            "RASPIDIGITAL": ("цифровой пин raspberry pi", "raspberry pi digital pin")
        ]
        if let label = labels[key] { return russian ? label.0 : label.1 }
        if token == "⌫" { return token }
        if token.range(of: #"^[A-Z][A-Z0-9_]*$"#, options: .regularExpression) != nil {
            let words = token.lowercased().replacingOccurrences(of: "_", with: " ")
            return String(words.prefix(1)).uppercased() + String(words.dropFirst())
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
