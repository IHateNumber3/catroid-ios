import UIKit

/// Pocket Code-style formula keyboard. Tokens are inserted into a single editable
/// expression; the parser converts the expression to the runtime Formula tree.
public final class FormulaExpressionEditorViewController: UIViewController {
    private let initialValue: String
    private let variables: [String]
    private let onSave: (String) -> Void
    private let field = UITextField()
    private let category = UISegmentedControl(items: ["Матем.", "Логика", "Текст", "Списки", "Датчики", "Перем."])
    private let keys = UIStackView()

    private let groups: [[String]] = [
        ["7", "8", "9", "÷", "(", ")", "4", "5", "6", "×", "^", "%", "1", "2", "3", "−", "π", "√(", "0", ".", "+", "⌫", "RAND(", "ABS(", "SIN(", "COS(", "TAN(", "LOG(", "LN(", "ROUND(", "SQRT(", "MIN(", "MAX("],
        ["AND", "OR", "NOT", "=", "≠", "<", ">", "≤", "≥", "TRUE", "FALSE", "IF("],
        ["JOIN(", "JOIN3(", "LENGTH(", "LETTER(", "SUBTEXT(", "REGEX("],
        ["NUMBER_OF_ITEMS(", "LIST_ITEM(", "CONTAINS(", "INDEX_OF_ITEM(", "FLATTEN("],
        ["TIMER", "OBJECT_X", "OBJECT_Y", "OBJECT_SIZE", "OBJECT_COLOR", "MOTION_DIRECTION", "LOUDNESS", "X_ACCELERATION", "Y_ACCELERATION", "Z_ACCELERATION", "COMPASS_DIRECTION", "LATITUDE", "LONGITUDE", "FINGER_TOUCHED", "FINGER_X", "FINGER_Y", "STAGE_WIDTH", "STAGE_HEIGHT"],
        []
    ]

    public init(value: String, variables: [String], onSave: @escaping (String) -> Void) {
        initialValue = value
        self.variables = variables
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
        keys.axis = .vertical
        keys.spacing = 8
        keys.distribution = .fill
        keys.translatesAutoresizingMaskIntoConstraints = false
        field.translatesAutoresizingMaskIntoConstraints = false
        category.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(keys)
        view.addSubview(field)
        view.addSubview(category)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),
            field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            field.heightAnchor.constraint(equalToConstant: 52),
            category.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 14),
            category.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            category.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: category.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            keys.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            keys.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor)
        ])
        renderKeys()
    }

    @objc private func changeCategory() { renderKeys() }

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
            for value in values[offset..<min(offset + 4, values.count)] {
                let button = UIButton(type: .system)
                button.setTitle(value, for: .normal)
                button.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
                button.titleLabel?.adjustsFontSizeToFitWidth = true
                button.backgroundColor = CatroidMaterial3.surfaceContainerHigh
                button.layer.cornerRadius = 14
                button.layer.cornerCurve = .continuous
                button.layer.borderWidth = 1
                button.layer.borderColor = CatroidMaterial3.outline.withAlphaComponent(0.45).cgColor
                button.heightAnchor.constraint(equalToConstant: 48).isActive = true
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
            if !text.isEmpty { field.text = String(text.dropLast()) }
            return
        }
        let replacements = ["×": "*", "÷": "/", "−": "-", "π": "PI", "√(": "SQRT("]
        let value = replacements[token] ?? token
        field.text = text + value
    }

    @objc private func cancel() { dismiss(animated: true) }
    @objc private func save() {
        let value = field.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty else { return }
        onSave(value)
        dismiss(animated: true)
    }
}
