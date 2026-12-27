import UIKit
import Foundation

/// A small UIKit inflater for the real Pocket Code brick XML layouts.
/// It reads the Android layout tree (including category icon includes) and
/// recreates its horizontal content order instead of guessing a card from its title.
enum PocketCodeAndroidLayoutRenderer {
    private final class Node {
        let name: String
        let attributes: [String: String]
        var children: [Node] = []
        init(name: String, attributes: [String: String]) {
            self.name = name
            self.attributes = attributes
        }
    }

    private final class Parser: NSObject, XMLParserDelegate {
        var roots: [Node] = []
        private var stack: [Node] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?,
                    attributes attributeDict: [String: String] = [:]) {
            let node = Node(name: elementName, attributes: attributeDict)
            if let parent = stack.last { parent.children.append(node) } else { roots.append(node) }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?) {
            if !stack.isEmpty { stack.removeLast() }
        }
    }

    static func makeView(layoutName: String, title: String, detail: String,
                         fieldValues: [String], category: String,
                         onFieldChanged: ((Int, String) -> Void)? = nil) -> UIView? {
        guard let xml = PocketCodeAndroidAssets.androidLayoutXML(named: layoutName),
              let data = xml.data(using: .utf8) else { return nil }
        let parserDelegate = Parser()
        let parser = XMLParser(data: data)
        parser.delegate = parserDelegate
        guard parser.parse(), let root = parserDelegate.roots.first,
              let brickLayout = findBrickLayout(in: root) else { return nil }

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .fill
        row.spacing = 7
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 7, left: 13, bottom: 7, right: 12)

        var textIndex = 0
        var fieldIndex = 0
        var insertedIcon = false
        for child in brickLayout.children {
            if child.name == "include" {
                let reference = child.attributes["layout"] ?? ""
                if reference.contains("icon_brick_category") {
                    let icon = UIImageView(image: PocketCodeAndroidAssets.categoryIcon(for: category))
                    icon.contentMode = .scaleAspectFit
                    icon.tintColor = .white
                    icon.translatesAutoresizingMaskIntoConstraints = false
                    NSLayoutConstraint.activate([
                        icon.widthAnchor.constraint(equalToConstant: 30),
                        icon.heightAnchor.constraint(equalToConstant: 30)
                    ])
                    row.addArrangedSubview(icon)
                    insertedIcon = true
                }
                continue
            }
            guard child.name == "TextView" || child.name == "EditText" ||
                    child.name == "Spinner" || child.name == "CheckBox" else { continue }
            if child.attributes["android:visibility"] == "gone" { continue }

            let identifier = child.attributes["android:id"] ?? ""
            let isValueField = identifier.contains("edit_text") || child.name == "EditText" ||
                child.name == "Spinner"
            let label = UILabel()
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            label.font = isValueField
                ? .systemFont(ofSize: 15, weight: .semibold)
                : .systemFont(ofSize: 15, weight: .medium)
            if isValueField {
                let value = fieldValues.indices.contains(fieldIndex) ? fieldValues[fieldIndex] : detail
                let currentIndex = fieldIndex
                fieldIndex += 1
                if let onFieldChanged {
                    let input = UITextField()
                    input.text = value.isEmpty ? "…" : value
                    input.textColor = UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
                    input.backgroundColor = UIColor.white.withAlphaComponent(0.94)
                    input.layer.cornerRadius = 5
                    input.clipsToBounds = true
                    input.textAlignment = .center
                    input.font = .systemFont(ofSize: 15, weight: .semibold)
                    input.borderStyle = .none
                    input.autocorrectionType = .no
                    input.spellCheckingType = .no
                    input.keyboardType = .numbersAndPunctuation
                    input.setContentHuggingPriority(.required, for: .horizontal)
                    input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                    input.widthAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
                    input.addAction(UIAction { [weak input] _ in
                        onFieldChanged(currentIndex, input?.text ?? "")
                    }, for: .editingDidEnd)
                    row.addArrangedSubview(input)
                    continue
                }
                label.text = value.isEmpty ? "…" : value
                label.textColor = UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
                label.backgroundColor = UIColor.white.withAlphaComponent(0.94)
                label.layer.cornerRadius = 5
                label.clipsToBounds = true
                label.textAlignment = .center
                label.setContentHuggingPriority(.required, for: .horizontal)
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                label.layoutMargins = UIEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)
                label.widthAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
            } else {
                let androidText = child.attributes["android:text"] ?? ""
                let resourceName = androidText.hasPrefix("@string/") ? String(androidText.dropFirst(8)) : ""
                let localizedText = resourceName.isEmpty ? nil : PocketCodeAndroidAssets.androidString(named: resourceName)
                label.text = textIndex == 0 ? title : (localizedText ?? "")
                label.textColor = .white
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                textIndex += 1
            }
            row.addArrangedSubview(label)
        }

        if !insertedIcon, let iconImage = PocketCodeAndroidAssets.categoryIcon(for: category) {
            let icon = UIImageView(image: iconImage)
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 30),
                icon.heightAnchor.constraint(equalToConstant: 30)
            ])
            row.insertArrangedSubview(icon, at: 0)
        }
        guard !row.arrangedSubviews.isEmpty else { return nil }
        row.backgroundColor = .clear
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private static func findBrickLayout(in node: Node) -> Node? {
        if node.name == "org.catrobat.catroid.ui.BrickLayout" { return node }
        for child in node.children {
            if let found = findBrickLayout(in: child) { return found }
        }
        return nil
    }
}
