import UIKit

/// Material 3 category-aware block picker, replacing the long flat action sheet.
public final class CatrobatBlockPickerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let onSelect: (Brick) -> Void
    private let searchBar = UISearchBar()
    private let categoryScroll = UIScrollView()
    private let categoryStack = UIStackView()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var selectedCategory = "Все"
    private var query = ""
    private var visibleItems: [(category: String, title: String, factory: () -> Brick)] = []

    private var categories: [String] { ["Все"] + CatrobatBlockPalette.groups.map { $0.0 } }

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
        searchBar.delegate = self
        searchBar.placeholder = "Поиск блоков"
        searchBar.searchBarStyle = .minimal
        searchBar.tintColor = CatroidMaterial3.primary
        searchBar.barTintColor = CatroidMaterial3.background
        searchBar.backgroundColor = .clear
        categoryScroll.showsHorizontalScrollIndicator = false
        categoryScroll.showsVerticalScrollIndicator = false
        categoryStack.axis = .horizontal
        categoryStack.alignment = .fill
        categoryStack.spacing = 8
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll.addSubview(categoryStack)
        tableView.dataSource = self
        tableView.delegate = self
        CatroidMaterial3.style(tableView, grouped: false)
        tableView.separatorStyle = .none
        tableView.rowHeight = 82
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "BlockPickerCell")
        [searchBar, categoryScroll, tableView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            categoryScroll.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 8),
            categoryScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            categoryScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            categoryScroll.heightAnchor.constraint(equalToConstant: 52),
            categoryStack.topAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.topAnchor, constant: 3),
            categoryStack.bottomAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.bottomAnchor, constant: -3),
            categoryStack.leadingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.leadingAnchor),
            categoryStack.trailingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.trailingAnchor),
            categoryStack.heightAnchor.constraint(equalTo: categoryScroll.frameLayoutGuide.heightAnchor, constant: -6),
            tableView.topAnchor.constraint(equalTo: categoryScroll.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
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
            var config = UIButton.Configuration.tinted()
            config.title = category
            config.cornerStyle = .medium
            config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 5, bottom: 8, trailing: 5)
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 11, weight: .semibold)
                return outgoing
            }
            let button = UIButton(configuration: config)
            let selected = category == selectedCategory
            button.configuration?.baseBackgroundColor = selected ? color(for: category) : CatroidMaterial3.surfaceContainerHigh
            button.configuration?.baseForegroundColor = .white
            button.titleLabel?.numberOfLines = 2
            button.titleLabel?.textAlignment = .center
            button.heightAnchor.constraint(equalToConstant: 42).isActive = true
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 76).isActive = true
            button.addAction(UIAction { [weak self] _ in
                self?.selectedCategory = category
                self?.renderCategories()
                self?.rebuildItems()
            }, for: .touchUpInside)
            categoryStack.addArrangedSubview(button)
        }
    }

    private func rebuildItems() {
        let normalized = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        visibleItems.removeAll(keepingCapacity: true)
        for (group, items) in CatrobatBlockPalette.groups {
            guard selectedCategory == "Все" || selectedCategory == group else { continue }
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

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "BlockPickerCell", for: indexPath)
        let item = visibleItems[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = item.title
        content.secondaryText = item.category + "  ·  нажми, чтобы добавить"
        content.textProperties.color = .white
        content.textProperties.font = .systemFont(ofSize: 15, weight: .bold)
        content.secondaryTextProperties.color = UIColor.white.withAlphaComponent(0.78)
        content.secondaryTextProperties.font = .systemFont(ofSize: 11, weight: .medium)
        content.image = UIImage(systemName: "puzzlepiece.extension")
        content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 25, weight: .semibold)
        content.imageProperties.tintColor = .white
        cell.contentConfiguration = content
        cell.backgroundColor = color(for: item.category)
        cell.contentView.backgroundColor = .clear
        cell.layer.cornerRadius = 11
        cell.layer.cornerCurve = .continuous
        cell.clipsToBounds = true
        cell.accessoryType = .none
        cell.selectionStyle = .default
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
