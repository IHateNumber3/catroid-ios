import UIKit

private final class AndroidFormulaFieldPreview: UITextField {
    private let underline = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        borderStyle = .none
        backgroundColor = .clear
        layer.addSublayer(underline)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        borderStyle = .none
        backgroundColor = .clear
        layer.addSublayer(underline)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        underline.backgroundColor = UIColor.white.cgColor
        underline.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }
}

private final class AndroidMultilineFormulaFieldPreview: UITextView {
    private let underline = CALayer()

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        backgroundColor = .clear
        textColor = .white
        font = .systemFont(ofSize: 16, weight: .regular)
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        isScrollEnabled = false
        isEditable = false
        isSelectable = false
        layer.addSublayer(underline)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        underline.backgroundColor = UIColor.white.cgColor
        underline.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }
}

/// Android Pocket Code category list and brick picker.
public final class CatrobatBlockPickerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let onSelect: (Brick) -> Void
    private let searchBar = UISearchBar()
    private let categoryScroll = UIScrollView()
    private let categoryStack = UIStackView()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var selectedCategory = ""
    private var query = ""
    private var visibleItems: [(category: String, title: String, factory: () -> Brick)] = []

    private var categories: [String] { CatrobatBlockPalette.groups.map { $0.0 } }

    public init(onSelect: @escaping (Brick) -> Void) {
        self.onSelect = onSelect
        super.init(nibName: nil, bundle: nil)
        title = "Добавить блок"
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Добавить блок")
        view.backgroundColor = CatroidMaterial3.background
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .search, target: self, action: #selector(startGlobalSearch))
        searchBar.delegate = self
        searchBar.isHidden = true
        tableView.isHidden = true
        searchBar.placeholder = "Поиск блоков"
        searchBar.searchBarStyle = .minimal
        searchBar.tintColor = CatroidMaterial3.primary
        searchBar.barTintColor = CatroidMaterial3.background
        searchBar.backgroundColor = .clear
        categoryScroll.showsHorizontalScrollIndicator = false
        categoryScroll.showsVerticalScrollIndicator = true
        categoryStack.axis = .vertical
        categoryStack.alignment = .fill
        categoryStack.spacing = 8
        categoryStack.isLayoutMarginsRelativeArrangement = true
        categoryStack.layoutMargins = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll.addSubview(categoryStack)
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView, grouped: false)
        tableView.separatorStyle = .none
        tableView.backgroundColor = CatroidMaterial3.background
        tableView.isOpaque = false
        tableView.rowHeight = 72
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "BlockPickerCell")
        [searchBar, categoryScroll, tableView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        NSLayoutConstraint.activate([
            categoryScroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            categoryScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            categoryScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            categoryScroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            categoryStack.topAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.topAnchor),
            categoryStack.bottomAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.bottomAnchor),
            categoryStack.leadingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.leadingAnchor),
            categoryStack.trailingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.trailingAnchor),
            categoryStack.widthAnchor.constraint(equalTo: categoryScroll.frameLayoutGuide.widthAnchor),
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        if let sheet = sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .large
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
        renderCategories()
        rebuildItems()
    }

    private func renderCategories() {
        categoryStack.arrangedSubviews.forEach { categoryStack.removeArrangedSubview($0); $0.removeFromSuperview() }
        for category in categories {
            let button = UIButton(type: .system)
            button.setTitle(category, for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 22, weight: .regular)
            button.contentHorizontalAlignment = .left
            // Android BrickCategory uses 21dp start padding and a 10dp icon gap.
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 21, bottom: 0, right: 14)
            button.setImage(PocketCodeAndroidAssets.categoryIcon(for: category, tint: .white), for: .normal)
            button.imageView?.contentMode = .scaleAspectFit
            button.imageEdgeInsets = UIEdgeInsets(top: 25, left: 0, bottom: 25, right: 10)
            // Render each category as a colored Pocket Code-style brick.
            // Rounded corners preserve the soft curved silhouette without a flat list background.
            button.backgroundColor = categoryBackgroundColor(for: category)
            button.layer.cornerRadius = 18
            button.layer.masksToBounds = true
            button.heightAnchor.constraint(equalToConstant: 78).isActive = true
            button.accessibilityLabel = category
            button.addAction(UIAction { [weak self] _ in
                self?.selectCategory(category)
            }, for: .touchUpInside)
            categoryStack.addArrangedSubview(button)
        }
    }

    private func selectCategory(_ category: String) {
        selectedCategory = category
        query = ""
        searchBar.text = ""
        navigationItem.title = category
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Категории", style: .plain, target: self, action: #selector(showCategories))
        categoryScroll.isHidden = true
        searchBar.isHidden = false
        tableView.isHidden = false
        rebuildItems()
    }

    /// Android exposes block search as a separate screen from the category list.
    @objc private func startGlobalSearch() {
        selectedCategory = ""
        query = ""
        searchBar.text = ""
        navigationItem.title = "Поиск блоков"
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Категории", style: .plain, target: self, action: #selector(showCategories))
        categoryScroll.isHidden = true
        searchBar.isHidden = false
        tableView.isHidden = false
        rebuildItems()
        searchBar.becomeFirstResponder()
    }

    @objc private func showCategories() {
        selectedCategory = ""
        query = ""
        searchBar.text = ""
        searchBar.isHidden = true
        tableView.isHidden = true
        categoryScroll.isHidden = false
        navigationItem.title = "Добавить блок"
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .search, target: self, action: #selector(startGlobalSearch))
    }

    private func rebuildItems() {
        let normalized = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        visibleItems.removeAll(keepingCapacity: true)
        if selectedCategory.isEmpty && normalized.isEmpty {
            tableView.reloadData()
            return
        }
        for (group, items) in CatrobatBlockPalette.groups {
            guard selectedCategory.isEmpty || selectedCategory == group else { continue }
            for (title, factory) in items {
                let haystack = (group + " " + title).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                guard normalized.isEmpty || haystack.contains(normalized) else { continue }
                visibleItems.append((category: group, title: title, factory: factory))
            }
        }
        tableView.reloadData()
    }

    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        query = searchText
        rebuildItems()
    }

    public func numberOfSections(in tableView: UITableView) -> Int { 1 }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visibleItems.count }

    private func isUnavailableInTeenBuild(_ brick: Brick) -> Bool {
        let typeName = (brick as? AndroidCompatibleBrick)?.androidTypeName
            ?? String(describing: type(of: brick))
        return AndroidCompatibleBrick.isRestrictedHardwareType(typeName)
    }

    private func prototypeHeight(for brick: Brick) -> CGFloat {
        if brick is CompositeBrick { return 96 }
        let parameterCount = (brick as? FormulaBrick)?.formulaMap.count ?? 0
        if brick is PlaySoundBrick { return 96 }
        if brick is UserVariableSelectableBrick {
            return parameterCount > 0 ? 120 : 96
        }
        if parameterCount >= 3 { return 120 }
        if parameterCount == 2 { return 96 }
        return 72
    }

    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        let item = visibleItems[indexPath.row]
        let brick = item.factory()
        let flow = makePrototypeLayout(for: item, brick: brick)
        let availableWidth = max(1, tableView.bounds.width - 24)
        let measured = flow.sizeThatFits(CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude))
        return max(prototypeHeight(for: brick), ceil(measured.height) + 10)
    }

    private func formulaFieldTitle(_ field: BrickField) -> String {
        switch field {
        case .steps: return "шагов"
        case .degrees, .turnRightDegrees, .turnLeftDegrees: return "градусов"
        case .xPosition, .xDestination, .goThroughX1, .goThroughX2: return "X"
        case .yPosition, .yDestination, .goThroughY1, .goThroughY2: return "Y"
        case .durationInSeconds, .timeToWaitInSeconds: return "секунд"
        case .timesToRepeat: return "повторить"
        case .variable: return "значение"
        case .forLoopFrom: return "от"
        case .forLoopTo: return "до"
        case .variableChange: return "изменить на"
        case .size: return "размер"
        case .sizeChange: return "изменить размер на"
        case .volume: return "громкость"
        case .volumeChange: return "изменить громкость на"
        case .ifCondition, .repeatUntilCondition: return "условие"
        default:
            return field.rawValue.lowercased().replacingOccurrences(of: "_", with: " ")
        }
    }

    private func formulaFieldRawValue(_ field: AnyHashable) -> String {
        if let field = field as? BrickField { return field.rawValue }
        if let field = field.base as? AndroidBrickFormulaField { return field.rawValue }
        if let field = field.base as? InputFormulaField { return field.input }
        return String(describing: field)
    }

    private func formulaFieldTitle(_ rawValue: String) -> String {
        switch rawValue {
        case "STEPS": return "шагов"
        case "DEGREES", "TURN_RIGHT_DEGREES", "TURN_LEFT_DEGREES": return "градусов"
        case "X_POSITION", "X_DESTINATION", "GO_THROUGH_X1", "GO_THROUGH_X2": return "X"
        case "Y_POSITION", "Y_DESTINATION", "GO_THROUGH_Y1", "GO_THROUGH_Y2": return "Y"
        case "DURATION_IN_SECONDS", "TIME_TO_WAIT_IN_SECONDS": return "секунд"
        case "TIMES_TO_REPEAT": return "раз"
        case "FOR_LOOP_FROM": return "от"
        case "FOR_LOOP_TO": return "до"
        case "VARIABLE": return "значение"
        case "VARIABLE_CHANGE": return "изменить на"
        case "SIZE": return "размер"
        case "SIZE_CHANGE": return "изменить размер на"
        case "VOLUME": return "громкость"
        case "VOLUME_CHANGE": return "изменить громкость на"
        case "IF_CONDITION", "REPEAT_UNTIL_CONDITION": return "условие"
        case "ARC_RADIUS": return "радиус"
        case "PEN_SIZE": return "размер пера"
        case "NOTE_TO_PLAY", "NOTE": return "нота"
        case "BEATS_TO_PLAY_NOTE", "BEATS_TO_PAUSE": return "долей"
        case "OPEN_URL": return "ссылка"
        case "PLAY_SOUND_AT": return "секунд"
        case "WRITE_FILENAME", "READ_FILENAME": return "имя файла"
        case "BACKGROUND_INDEX", "BACKGROUND_WAIT_INDEX": return "номер фона"
        case "HORIZONTAL_FLEXIBILITY", "PHYSICS_GRAVITY_X", "PHYSICS_VELOCITY_X": return "X"
        case "VERTICAL_FLEXIBILITY", "PHYSICS_GRAVITY_Y", "PHYSICS_VELOCITY_Y": return "Y"
        case "COLOR": return "цвет"
        case "PEN_COLOR_RED": return "красный"
        case "PEN_COLOR_GREEN": return "зелёный"
        case "PEN_COLOR_BLUE": return "синий"
        case "THREAD_COLOR": return "цвет нити"
        case "NFC_NDEF_MESSAGE": return "сообщение"
        case "STORE_CSV_INTO_USERLIST_COLUMN": return "столбец"
        case "STORE_CSV_INTO_USERLIST_CSV": return "CSV-данные"
        case "LEGO_NXT_SPEED", "LEGO_EV3_SPEED": return "%"
        case "PHIRO_SPEED": return "скорость"
        case "LEGO_NXT_DEGREES", "LEGO_EV3_DEGREES": return "°"
        case "PHIRO_DURATION_IN_SECONDS", "LEGO_NXT_DURATION_IN_SECONDS", "LEGO_EV3_DURATION_IN_SECONDS": return "секунд"
        case "PHIRO_LIGHT_RED": return "Красный"
        case "PHIRO_LIGHT_GREEN": return "Зелёный"
        case "PHIRO_LIGHT_BLUE": return "Синий"
        case "ARDUINO_ANALOG_PIN_NUMBER": return "контакт"
        case "ARDUINO_ANALOG_PIN_VALUE": return "значение"
        case "ARDUINO_DIGITAL_PIN_NUMBER": return "цифровой контакт"
        case "ARDUINO_DIGITAL_PIN_VALUE": return "значение"
        case "RASPI_DIGITAL_PIN_NUMBER": return "цифровой контакт"
        case "RASPI_DIGITAL_PIN_VALUE": return "значение"
        case "RASPI_PWM_PERCENTAGE": return "процент"
        case "RASPI_PWM_FREQUENCY": return "частота"
        case "PHYSICS_BOUNCE_FACTOR": return "упругость"
        case "PHYSICS_FRICTION": return "трение"
        case "PHYSICS_MASS": return "масса"
        case "PHYSICS_TURN_LEFT_SPEED": return "скорость поворота влево"
        case "PHYSICS_TURN_RIGHT_SPEED": return "скорость поворота вправо"
        case "EMBROIDERY_LENGTH": return "длина стежка"
        case "ZIGZAG_EMBROIDERY_LENGTH": return "длина зигзага"
        case "ZIGZAG_EMBROIDERY_WIDTH": return "ширина зигзага"
        case "ASSERT_EQUALS_EXPECTED": return "ожидается"
        case "ASSERT_EQUALS_ACTUAL": return "фактически"
        case "ASSERT_LOOP_ACTUAL": return "фактически"
        case "TEMPO": return "темп"
        case "TEMPO_CHANGE": return "изменить темп на"
        case "VIBRATE_DURATION_IN_SECONDS": return "секунд"
        case "LIST_ADD_ITEM": return "элемент"
        case "LIST_DELETE_ITEM": return "номер элемента"
        case "INSERT_ITEM_INTO_USERLIST_VALUE": return "элемент"
        case "INSERT_ITEM_INTO_USERLIST_INDEX": return "позиция"
        case "REPLACE_ITEM_IN_USERLIST_VALUE": return "новое значение"
        case "REPLACE_ITEM_IN_USERLIST_INDEX": return "номер элемента"
        case "DRONE_TIME_TO_FLY_IN_SECONDS": return "секунд полёта"
        case "DRONE_POWER_IN_PERCENT", "JUMPING_SUMO_SPEED": return "процентов"
        case "DRONE_ALTITUDE_LIMIT": return "ограничение высоты"
        case "DRONE_VERTICAL_SPEED_MAX": return "вертикальная скорость"
        case "DRONE_ROTATION_MAX": return "скорость вращения"
        case "DRONE_TILT_ANGLE", "JUMPING_SUMO_ROTATE": return "градусов"
        case "JUMPING_SUMO_TIME_TO_DRIVE_IN_SECONDS": return "секунд"
        case "JUMPING_SUMO_VOLUME", "LEGO_EV3_VOLUME": return "громкость"
        case "LEGO_NXT_FREQUENCY", "LEGO_EV3_FREQUENCY": return "частота"
        case "LEGO_EV3_POWER": return "мощность"
        case "LEGO_EV3_PERIOD_IN_SECONDS": return "секунд"
        default:
            return rawValue.lowercased().replacingOccurrences(of: "_", with: " ")
        }
    }

    private func formulaPreview(for brick: Brick) -> String? {
        guard brick is FormulaBrick else { return nil }
        // Keep the compact summary in the same Android XML order as the visible prototype.
        let previews = prototypeFormulaFields(for: brick).map { title, value in
            title + ": " + value
        }
        return previews.isEmpty ? nil : previews.joined(separator: "  ·  ")
    }

    private func prototypeToken(_ text: String, editable: Bool = false, forceNewLine: Bool = false, multiline: Bool = false) -> UIView {
        if editable && multiline {
            let field = AndroidMultilineFormulaFieldPreview()
            field.text = text
            field.accessibilityIdentifier = "android-edit-text-force-new-line"
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
            field.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
            return field
        }
        if editable {
            let field = AndroidFormulaFieldPreview()
            field.text = text
            field.textColor = .white
            field.font = .systemFont(ofSize: 16, weight: .regular)
            field.textAlignment = .center
            field.adjustsFontSizeToFitWidth = true
            field.minimumFontSize = 12
            field.isUserInteractionEnabled = false
            field.accessibilityIdentifier = forceNewLine ? "android-edit-text-force-new-line" : "android-edit-text"
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 27).isActive = true
            field.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
            return field
        }

        let label = UILabel()
        label.text = text.isEmpty ? " " : text
        label.accessibilityIdentifier = "android-brick-token"
        label.textColor = .white
        label.font = .systemFont(ofSize: 16, weight: .bold)
        label.textAlignment = .center
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.backgroundColor = .clear
        label.heightAnchor.constraint(greaterThanOrEqualToConstant: 27).isActive = true
        return label
    }

    private func prototypeFormulaFields(for brick: Brick) -> [(String, String)] {
        guard let formulaBrick = brick as? FormulaBrick else { return [] }
        let androidOrder: [String]
        if let compatibleBrick = brick as? AndroidCompatibleBrick {
            androidOrder = compatibleBrick.androidFormulaFieldOrder
        } else if brick is GlideToBrick {
            androidOrder = ["DURATION_IN_SECONDS", "X_DESTINATION", "Y_DESTINATION"]
        } else if brick is PlaceAtBrick {
            androidOrder = ["X_POSITION", "Y_POSITION"]
        } else {
            androidOrder = []
        }
        func fieldOrder(_ rawValue: String) -> Int {
            if let index = androidOrder.firstIndex(of: rawValue) { return index }
            if let field = BrickField(rawValue: rawValue),
               let index = BrickField.allCases.firstIndex(of: field) {
                return androidOrder.count + index
            }
            return Int.max
        }
        let spinnerBackedFields: Set<String>
        if let compatibleBrick = brick as? AndroidCompatibleBrick {
            switch compatibleBrick.androidTypeName {
            case "PlayDrumForBeatsBrick": spinnerBackedFields = ["PLAY_DRUM"]
            case "SetInstrumentBrick": spinnerBackedFields = ["NOTE"]
            case "SetLookBrick": spinnerBackedFields = ["LOOK_INDEX"]
            case "SetBackgroundBrick", "SetBackgroundAndWaitBrick": spinnerBackedFields = ["BACKGROUND_REQUEST"]
            case "SceneStartBrick", "SceneTransitionBrick", "SetListeningLanguageBrick": spinnerBackedFields = ["STRING"]
            default: spinnerBackedFields = []
            }
        } else {
            spinnerBackedFields = []
        }
        let fields = formulaBrick.formulaMap.keys.filter {
            !spinnerBackedFields.contains(formulaFieldRawValue($0))
        }.sorted {
            let left = formulaFieldRawValue($0)
            let right = formulaFieldRawValue($1)
            let leftOrder = fieldOrder(left)
            let rightOrder = fieldOrder(right)
            return leftOrder == rightOrder ? left < right : leftOrder < rightOrder
        }
        return fields.compactMap { field in
            let formula = formulaBrick.getFormulaWithBrickField(field)
            guard let root = formula.root else { return nil }
            let raw = formulaFieldRawValue(field)
            let androidType = (brick as? AndroidCompatibleBrick)?.androidTypeName ?? ""
            let title: String
            if androidType == "PhiroPlayToneBrick" && raw == "PHIRO_DURATION_IN_SECONDS" {
                title = "Продолжительность"
            } else if androidType == "SetCameraFocusPointBrick" {
                title = raw == "HORIZONTAL_FLEXIBILITY" ? "горизонтальной и" : "вертикальной гибкостью"
            } else {
                title = formulaFieldTitle(raw)
            }
            return (title, root.getValue())
        }
    }

    private func makePrototypeLayout(for item: (category: String, title: String, factory: () -> Brick),
                                     brick: Brick) -> BrickLayout {
        let flow = BrickLayout()
        flow.horizontalSpacing = 8
        flow.verticalSpacing = 3
        flow.usePng = true
        flow.forcesNewLine = { view in
            view.accessibilityIdentifier == "android-force-new-line" ||
                view.accessibilityIdentifier == "android-edit-text-force-new-line"
        }
        flow.isSpinnerEquivalent = { view in
            view.accessibilityIdentifier == "android-spinner"
        }
        flow.isEditableField = { view in
            view.accessibilityIdentifier == "android-edit-text" ||
                view.accessibilityIdentifier == "android-edit-text-force-new-line"
        }

        let icon = UIImageView(image: PocketCodeAndroidAssets.categoryIcon(for: item.category, tint: .white))
        icon.contentMode = .scaleAspectFit
        icon.accessibilityIdentifier = "android-brick-category-icon"
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 28),
            icon.heightAnchor.constraint(equalToConstant: 28)
        ])
        flow.addSubview(icon)

        let titleLabel = UILabel()
        titleLabel.text = item.title
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 16, weight: .bold)
        titleLabel.numberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.accessibilityIdentifier = "android-brick-title"
        flow.addSubview(titleLabel)

        if isUnavailableInTeenBuild(brick) {
            let status = UILabel()
            status.text = "Недоступно в этой сборке"
            status.textColor = UIColor.white.withAlphaComponent(0.78)
            status.font = .systemFont(ofSize: 13, weight: .medium)
            status.numberOfLines = 1
            status.accessibilityIdentifier = "android-brick-unavailable"
            flow.addSubview(status)
            return flow
        }

        let fields = prototypeFormulaFields(for: brick)
        var prefixElements: [UIView] = []
        var suffixElements: [UIView] = []
        func label(_ title: String, in elements: inout [UIView], forceNewLine: Bool = false) {
            let token = prototypeToken(title)
            if forceNewLine { token.accessibilityIdentifier = "android-force-new-line" }
            elements.append(token)
        }
        func selector(_ title: String, in elements: inout [UIView]) {
            let button = UIButton(type: .system)
            button.setTitle(title + "  ▾", for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.contentHorizontalAlignment = .center
            button.contentEdgeInsets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)
            button.backgroundColor = UIColor.white.withAlphaComponent(0.14)
            button.layer.cornerRadius = 6
            button.layer.borderWidth = 1
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.32).cgColor
            button.accessibilityIdentifier = "android-spinner"
            button.accessibilityLabel = title
            button.isUserInteractionEnabled = false // picker prototype; selection is edited after insertion
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 27).isActive = true
            elements.append(button)
        }

        if let soundBrick = brick as? PlaySoundBrick {
            selector(soundBrick.sound?.name ?? "Выбрать звук", in: &suffixElements)
        } else if let receiver = brick as? BroadcastReceiverBrick {
            selector(receiver.broadcastMessage ?? "Выбрать сообщение", in: &suffixElements)
        } else if let broadcastBrick = brick as? BroadcastBrick {
            selector(broadcastBrick.broadcastMessage.isEmpty ? "Выбрать сообщение" : broadcastBrick.broadcastMessage, in: &suffixElements)
        } else if let forEachBrick = brick as? ForItemInUserListBrick {
            // Android brick_for_item_in_userlist.xml: label, list Spinner,
            // "in" label, variable Spinner.
            label("Для каждого значения от", in: &prefixElements)
            selector("Выбрать список", in: &prefixElements)
            label("в", in: &prefixElements)
            selector(forEachBrick.userVariable?.name ?? "Выбрать переменную", in: &prefixElements)
        } else if let variableBrick = brick as? UserVariableSelectableBrick {
            selector(variableBrick.userVariable?.name ?? "Выбрать переменную", in: &suffixElements)
        } else if let compatibleBrick = brick as? AndroidCompatibleBrick {
            switch compatibleBrick.androidTypeName {
            case "AssertUserListsBrick":
                // Exact labels from values-ru/strings.xml.
                label("Фактически:", in: &prefixElements)
                selector("Выбрать список", in: &prefixElements)
                label("Ожидается:", in: &prefixElements)
                selector("Выбрать список", in: &prefixElements)
            case "PlaySoundAtBrick":
                selector("Выбрать звук", in: &prefixElements)
                label("с", in: &prefixElements)
                // The formula field title supplies the Android trailing "seconds" label.
            case "PlaySoundAndWaitBrick":
                selector("Выбрать звук", in: &suffixElements)
            case "PlayDrumForBeatsBrick":
                selector("Выбрать ударный инструмент", in: &prefixElements)
                label("на", in: &prefixElements)
                // BEATS_TO_PLAY_NOTE already supplies the trailing "beats" label.
            case "SetInstrumentBrick":
                selector("Выбрать инструмент", in: &suffixElements)
            case "SetListeningLanguageBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "language", fallback: "Выбрать язык"), in: &suffixElements)
            case "SetLookBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "lookName", fallback: "Выбрать образ"), in: &suffixElements)
            case "SetBackgroundBrick", "SetBackgroundAndWaitBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "backgroundName", fallback: "Выбрать фон"), in: &suffixElements)
            case "GoToBrick", "PointToBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "spriteName", fallback: "Выбрать объект"), in: &suffixElements)
            case "SceneStartBrick", "SceneTransitionBrick":
                let key = compatibleBrick.androidTypeName == "SceneStartBrick" ? "sceneToStart" : "sceneForTransition"
                selector(compatibleBrick.archivedDisplayValue(for: key, fallback: "Выбрать сцену"), in: &suffixElements)
            case "ChooseCameraBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "camera", fallback: "Выбрать камеру"), in: &suffixElements)
            case "CloneBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "iosCloneTargetName", fallback: "Этот объект"), in: &prefixElements)
            case "LegoEv3MotorMoveBrick", "LegoEv3MotorStopBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "motor", fallback: "Выбрать мотор EV3"), in: &prefixElements)
                if compatibleBrick.androidTypeName == "LegoEv3MotorMoveBrick" {
                    label("на", in: &prefixElements, forceNewLine: true)
                }
            case "LegoNxtMotorMoveBrick", "LegoNxtMotorStopBrick", "LegoNxtMotorTurnAngleBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "motor", fallback: "Выбрать мотор NXT"), in: &prefixElements)
                if compatibleBrick.androidTypeName == "LegoNxtMotorTurnAngleBrick" {
                    label("на", in: &prefixElements, forceNewLine: true)
                }
            case "LegoEv3SetLedBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "led", fallback: "Выбрать состояние LED"), in: &prefixElements)
            case "PhiroMotorMoveBackwardBrick", "PhiroMotorMoveForwardBrick", "PhiroMotorStopBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "motor", fallback: "Выбрать мотор Phiro"), in: &prefixElements)
            case "PhiroPlayToneBrick":
                label("тон", in: &prefixElements)
                selector(compatibleBrick.archivedDisplayValue(for: "tone", fallback: "Выбрать тон"), in: &prefixElements)
            case "PhiroRGBLightBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "action", fallback: "Выбрать действие подсветки"), in: &prefixElements)
            case "SetNfcTagBrick":
                label("как тип записи", in: &suffixElements)
                selector(compatibleBrick.archivedDisplayValue(for: "ndefRecord", fallback: "Выбрать тип записи"), in: &suffixElements)
            case "ReadVariableFromFileBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "variable", fallback: "Выбрать переменную"), in: &prefixElements)
                label("из файла", in: &prefixElements, forceNewLine: true)
                label("и", in: &suffixElements)
                selector(compatibleBrick.archivedDisplayValue(for: "mode", fallback: "Выбрать режим чтения"), in: &suffixElements)
            case "WriteVariableToFileBrick":
                selector(compatibleBrick.archivedDisplayValue(for: "variable", fallback: "Выбрать переменную"), in: &prefixElements)
                label("в файл", in: &prefixElements, forceNewLine: true)
            case "AskBrick":
                label("и сохранить введенный ответ в", in: &suffixElements)
                selector(compatibleBrick.selectedUserVariable?.name ?? "Выбрать переменную", in: &suffixElements)
            case "AskSpeechBrick":
                label("и сохранить произнесенный ответ в", in: &suffixElements)
                selector(compatibleBrick.selectedUserVariable?.name ?? "Выбрать переменную", in: &suffixElements)
            case "WebRequestBrick":
                label("и сохранить ответ в", in: &suffixElements)
                selector(compatibleBrick.selectedUserVariable?.name ?? "Выбрать переменную", in: &suffixElements)
            default:
                if compatibleBrick.requiresVariableSelection {
                    selector(compatibleBrick.selectedUserVariable?.name ?? "Выбрать переменную", in: &suffixElements)
                }
            }
        } else if let parameterizedBrick = brick as? ParameterizedBrick {
            let selectedLists = parameterizedBrick.userLists.map(\.name).joined(separator: ", ")
            selector(selectedLists.isEmpty ? "Выбрать список" : selectedLists, in: &suffixElements)
        }

        for element in prefixElements {
            flow.addSubview(element)
        }

        let isVariableRange = fields.contains(where: { $0.0 == "от" }) &&
            fields.contains(where: { $0.0 == "до" })
        for field in fields {
            let (fieldTitle, fieldValue) = field
            let androidType = (brick as? AndroidCompatibleBrick)?.androidTypeName ?? ""
            let labelBeforeValue = isVariableRange ||
                androidType == "PhiroRGBLightBrick" ||
                androidType == "PhiroPlayToneBrick" ||
                androidType == "SetNfcTagBrick" ||
                androidType == "SetPenColorBrick" ||
                androidType == "SetGravityBrick" ||
                androidType == "SetVelocityBrick" ||
                androidType == "SetCameraFocusPointBrick" ||
                androidType == "ArduinoSendPWMValueBrick" ||
                androidType == "StoreCSVIntoUserListBrick"
            if androidType == "GlideToBrick" {
                if fieldTitle == "X" {
                    let coordinateLabel = prototypeToken("X")
                    coordinateLabel.accessibilityIdentifier = "android-force-new-line"
                    flow.addSubview(coordinateLabel)
                    flow.addSubview(prototypeToken(fieldValue, editable: true))
                } else if fieldTitle == "Y" {
                    flow.addSubview(prototypeToken("Y"))
                    flow.addSubview(prototypeToken(fieldValue, editable: true))
                } else {
                    flow.addSubview(prototypeToken(fieldValue, editable: true))
                    flow.addSubview(prototypeToken(fieldTitle))
                }
            } else if androidType == "PlaceAtBrick" {
                let coordinateLabel = prototypeToken(fieldTitle)
                if fieldTitle == "X" { coordinateLabel.accessibilityIdentifier = "android-force-new-line" }
                flow.addSubview(coordinateLabel)
                flow.addSubview(prototypeToken(fieldValue, editable: true))
            } else if androidType == "SetNfcTagBrick" ||
                androidType == "ReadVariableFromFileBrick" ||
                androidType == "WriteVariableToFileBrick" ||
                androidType == "SetBackgroundByIndexBrick" ||
                androidType == "SetBackgroundByIndexAndWaitBrick" ||
                androidType == "SetParticleColorBrick" ||
                androidType == "SetThreadColorBrick" ||
                androidType == "SavePlotBrick" ||
                androidType == "SharePlotBrick" {
                let forceLine = androidType == "SetNfcTagBrick" ||
                    androidType == "SavePlotBrick" ||
                    androidType == "SharePlotBrick"
                flow.addSubview(prototypeToken(fieldValue, editable: true, forceNewLine: forceLine, multiline: androidType == "SetNfcTagBrick"))
            } else if androidType == "SetCameraFocusPointBrick" {
                flow.addSubview(prototypeToken(fieldValue, editable: true, forceNewLine: true))
                flow.addSubview(prototypeToken("%"))
                flow.addSubview(prototypeToken(fieldTitle))
            } else if androidType == "StoreCSVIntoUserListBrick" {
                let raw = fieldTitle
                if raw == "столбец" {
                    flow.addSubview(prototypeToken("столбец"))
                    flow.addSubview(prototypeToken(fieldValue, editable: true))
                    flow.addSubview(prototypeToken("из"))
                } else {
                    let csvLabel = prototypeToken("значений через запятую")
                    csvLabel.accessibilityIdentifier = "android-force-new-line"
                    flow.addSubview(csvLabel)
                    flow.addSubview(prototypeToken(fieldValue, editable: true, forceNewLine: true))
                }
            } else if labelBeforeValue {
                flow.addSubview(prototypeToken(fieldTitle))
                let forceNewLine = androidType == "SetNfcTagBrick" ||
                    androidType == "SetCameraFocusPointBrick"
                flow.addSubview(prototypeToken(fieldValue, editable: true, forceNewLine: forceNewLine))
            } else {
                flow.addSubview(prototypeToken(fieldValue, editable: true))
                flow.addSubview(prototypeToken(fieldTitle))
            }
        }
        if let compatibleBrick = brick as? AndroidCompatibleBrick {
            switch compatibleBrick.androidTypeName {
            case "LegoEv3MotorMoveBrick", "LegoNxtMotorMoveBrick":
                label("скорость", in: &suffixElements)
            case "PhiroMotorMoveBackwardBrick", "PhiroMotorMoveForwardBrick":
                label("%", in: &suffixElements)
            case "PhiroPlayToneBrick":
                label("секунд", in: &suffixElements)
            case "SetGravityBrick":
                label("шагов в секунду²", in: &suffixElements)
            case "SetVelocityBrick":
                label("шагов в секунду", in: &suffixElements)
            case "StoreCSVIntoUserListBrick":
                label("в", in: &suffixElements, forceNewLine: true)
                selector("Выбрать список", in: &suffixElements)
            default:
                break
            }
        }

        // Android brick_for_variable_from_to.xml puts the variable selector after "in".
        if isVariableRange && !suffixElements.isEmpty {
            flow.addSubview(prototypeToken("в"))
        }
        for element in suffixElements {
            flow.addSubview(element)
        }
        return flow
    }

    private func makePrototypeContent(for item: (category: String, title: String, factory: () -> Brick),
                                      brick: Brick, cell: UITableViewCell) {
        cell.contentConfiguration = nil
        cell.contentView.subviews.forEach { $0.removeFromSuperview() }
        let flow = makePrototypeLayout(for: item, brick: brick)
        flow.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(flow)
        NSLayoutConstraint.activate([
            flow.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 12),
            flow.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12),
            flow.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 5),
            flow.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -5)
        ])
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "BlockPickerCell", for: indexPath)
        let item = visibleItems[indexPath.row]
        let prototype = item.factory()
        makePrototypeContent(for: item, brick: prototype, cell: cell)

        // Android prototype rows grow with their XML content. A fixed 72pt row
        // forced every entry to use the 1h drawable, even when its fields wrapped.
        // Match the original 1h/2h/3h skin to the prototype field count while
        // Auto Layout calculates the actual row height.
        let fieldCount = prototypeFormulaFields(for: prototype).count
        let height = fieldCount >= 3 ? 3 : (fieldCount == 2 ? 2 : 1)
        // Keep the Android category color visible even if a nine-patch asset
        // is absent or cannot be decoded. A nil UIImageView image otherwise
        // exposes UITableViewCell's default white background.
        let background = UIView()
        // Keep category colors visible beneath the Android nine-patch skin,
        // including when an asset is unavailable on iOS.
        background.backgroundColor = categoryBackgroundColor(for: item.category)
        background.layer.cornerRadius = 14
        background.isOpaque = false

        // Use the original Android nine-patch brick skin as the actual row
        // surface. Constraints are important here: backgroundView can be
        // installed while its bounds are still zero, so a frame/autoresizing
        // setup can leave the sprite invisible on the first layout pass.
        let androidBrickImage: UIImage?
        if prototype is ScriptBrickBaseType {
            // Event triggers use Pocket Code's separate brown "when" header,
            // not the ordinary orange Events-category action-brick skin.
            androidBrickImage = PocketCodeAndroidAssets.eventHeaderBackground(height: min(height, 2))
        } else if prototype is CompositeBrick {
            androidBrickImage = PocketCodeAndroidAssets.controlBrickBackground(height: min(height, 2))
                ?? PocketCodeAndroidAssets.androidBrickDrawable(for: item.category, height: min(height, 2), control: true)
        } else {
            androidBrickImage = PocketCodeAndroidAssets.brickBackground(for: item.category, height: height)
        }
        let androidBrick = UIImageView(image: androidBrickImage)
        androidBrick.translatesAutoresizingMaskIntoConstraints = false
        androidBrick.contentMode = .scaleToFill
        androidBrick.clipsToBounds = false
        androidBrick.isUserInteractionEnabled = false
        background.addSubview(androidBrick)
        NSLayoutConstraint.activate([
            androidBrick.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            androidBrick.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            androidBrick.topAnchor.constraint(equalTo: background.topAnchor),
            androidBrick.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        ])
        cell.backgroundView = background
        cell.backgroundColor = .clear
        cell.contentView.backgroundColor = .clear
        cell.contentView.isOpaque = false
        cell.clipsToBounds = false
        let selected = UIView()
        selected.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        cell.selectedBackgroundView = selected
        let unavailable = isUnavailableInTeenBuild(prototype)
        cell.isUserInteractionEnabled = !unavailable
        cell.alpha = unavailable ? 0.62 : 1
        cell.accessibilityLabel = item.title
        cell.accessibilityValue = unavailable ? "Недоступно в этой сборке" : nil
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let brick = visibleItems[indexPath.row].factory()
        guard !isUnavailableInTeenBuild(brick) else { return }
        onSelect(brick)
        dismiss(animated: true)
    }

    private func categoryBackgroundColor(for category: String) -> UIColor {
        switch category {
        case "Движение", "Физика": return UIColor(red: 64/255, green: 138/255, blue: 197/255, alpha: 1)
        case "Образы", "Внешний вид": return UIColor(red: 107/255, green: 156/255, blue: 73/255, alpha: 1)
        case "Звук", "Звук и речь": return UIColor(red: 143/255, green: 76/255, blue: 186/255, alpha: 1)
        case "Управление", "Условия": return UIColor(red: 249/255, green: 151/255, blue: 97/255, alpha: 1)
        case "Данные", "Тестирование": return UIColor(red: 242/255, green: 78/255, blue: 80/255, alpha: 1)
        case "События": return UIColor(red: 207/255, green: 87/255, blue: 23/255, alpha: 1)
        case "Устройство", "Arduino", "Raspberry Pi": return UIColor(red: 149/255, green: 117/255, blue: 12/255, alpha: 1)
        case "Перо": return UIColor(red: 48/255, green: 87/255, blue: 22/255, alpha: 1)
        case "Плоттер": return UIColor(red: 145/255, green: 13/255, blue: 6/255, alpha: 1)
        case "Лазерный резак": return UIColor(red: 170/255, green: 39/255, blue: 78/255, alpha: 1)
        case "AR.Drone 2.0", "Jumping Sumo": return UIColor(red: 174/255, green: 166/255, blue: 38/255, alpha: 1)
        case "LEGO NXT", "LEGO EV3": return UIColor(red: 252/255, green: 203/255, blue: 65/255, alpha: 1)
        case "Вышивка": return UIColor(red: 207/255, green: 122/255, blue: 166/255, alpha: 1)
        case "Phiro": return UIColor(red: 38/255, green: 166/255, blue: 174/255, alpha: 1)
        case "Ваши блоки": return UIColor(red: 57/255, green: 92/255, blue: 171/255, alpha: 1)
        default: return CatroidMaterial3.background
        }
    }

    private func color(for category: String) -> UIColor {
        switch category {
        case "Движение": return UIColor(red: 0.22, green: 0.55, blue: 0.88, alpha: 1)
        case "Внешний вид": return UIColor(red: 0.62, green: 0.42, blue: 0.82, alpha: 1)
        case "Звук и речь": return UIColor(red: 0.86, green: 0.38, blue: 0.56, alpha: 1)
        case "Перо": return UIColor(red: 0.12, green: 0.67, blue: 0.65, alpha: 1)
        case "Данные": return CatroidMaterial3.amber
        case "Устройство": return CatroidMaterial3.secondary
        case "Управление", "Условия": return CatroidMaterial3.amber
        case "Физика": return UIColor(red: 0.25, green: 0.65, blue: 0.55, alpha: 1)
        default: return CatroidMaterial3.primary
        }
    }

    @objc private func cancel() { dismiss(animated: true) }
}
