import UIKit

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
        categoryStack.spacing = 0
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll.addSubview(categoryStack)
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView, grouped: false)
        tableView.separatorStyle = .none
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
            button.setBackgroundImage(PocketCodeAndroidAssets.categoryBackground(for: category), for: .normal)
            button.heightAnchor.constraint(equalToConstant: 90).isActive = true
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

    private func prototypeHeight(for brick: Brick) -> CGFloat {
        if brick is CompositeBrick { return 96 }
        let parameterCount = (brick as? FormulaBrick)?.formulaMap.count ?? 0
        if parameterCount >= 3 { return 120 }
        if parameterCount == 2 { return 96 }
        return 72
    }

    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        prototypeHeight(for: visibleItems[indexPath.row].factory())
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

    private func formulaPreview(for brick: Brick) -> String? {
        guard let formulaBrick = brick as? FormulaBrick else { return nil }
        let fields = formulaBrick.formulaMap.keys
            .compactMap { $0 as? BrickField }
            .sorted { $0.rawValue < $1.rawValue }
        let previews = fields.compactMap { field -> String? in
            guard let formula = formulaBrick.formulaWithBrickField(field),
                  let root = formula.root else { return nil }
            let value = root.getValue()
            guard !value.isEmpty else { return nil }
            return formulaFieldTitle(field) + ": " + value
        }
        return previews.isEmpty ? nil : previews.joined(separator: "  ·  ")
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "BlockPickerCell", for: indexPath)
        let item = visibleItems[indexPath.row]
        let prototype = item.factory()
        var details: [String] = []
        if selectedCategory.isEmpty { details.append(item.category) }
        if let compatible = prototype as? AndroidCompatibleBrick,
           compatible.requiresVariableSelection {
            details.append("Переменная: " + (compatible.selectedUserVariable?.name ?? "выбрать"))
        }
        if let soundBrick = prototype as? PlaySoundBrick,
           let sound = soundBrick.sound {
            details.append("Звук: " + sound.name)
        }
        if let preview = formulaPreview(for: prototype) { details.append(preview) }
        var content = cell.defaultContentConfiguration()
        content.text = item.title
        content.secondaryText = details.isEmpty ? nil : details.joined(separator: "  ·  ")
        content.textProperties.color = .white
        content.textProperties.font = .systemFont(ofSize: 15, weight: .medium)
        content.secondaryTextProperties.color = UIColor.white.withAlphaComponent(0.9)
        content.secondaryTextProperties.font = .systemFont(ofSize: 12, weight: .regular)
        content.secondaryTextProperties.numberOfLines = 2
        content.image = nil
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        cell.contentView.backgroundColor = .clear
        let height = Int(prototypeHeight(for: prototype) / 24) - 2
        let androidBrick = UIImageView(image: PocketCodeAndroidAssets.brickBackground(for: item.category, height: max(1, min(3, height))))
        androidBrick.contentMode = .scaleToFill
        androidBrick.clipsToBounds = false
        cell.backgroundView = androidBrick
        cell.clipsToBounds = false
        let selected = UIView()
        selected.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        cell.selectedBackgroundView = selected
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect(visibleItems[indexPath.row].factory())
        dismiss(animated: true)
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
