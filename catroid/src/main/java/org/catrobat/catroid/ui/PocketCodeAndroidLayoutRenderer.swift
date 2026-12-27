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

        let content = UIStackView()
        content.axis = .vertical
        content.alignment = .fill
        content.distribution = .fill
        content.spacing = 0
        func makeHorizontalRow() -> UIStackView {
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.alignment = .center
            stack.distribution = .fill
            stack.spacing = PocketCodeAndroidAssets.androidDimension(named: "material_design_spacing_small") ?? 8
            return stack
        }
        var row = makeHorizontalRow()
        content.addArrangedSubview(row)
        let containerStyleName = (brickLayout.attributes["style"] ?? "").replacingOccurrences(of: "@style/", with: "")
        if !containerStyleName.isEmpty {
            let containerStyle = PocketCodeAndroidAssets.androidStyleAttributes(named: containerStyleName)
            if let minHeight = containerStyle["android:minHeight"],
               minHeight.hasPrefix("@dimen/"),
               let points = PocketCodeAndroidAssets.androidDimension(named: String(minHeight.dropFirst(7))) {
                content.heightAnchor.constraint(greaterThanOrEqualToConstant: points).isActive = true
            }
        }

        var textIndex = 0
        var fieldIndex = 0
        var insertedIcon = false
        let layoutChildren = flattenedLayoutChildren(of: brickLayout)
        var renderedFormulaField = false
        for child in layoutChildren {
            let startsNewLine = child.attributes["app:layout_newLine"] == "true"
                || child.attributes["layout_newLine"] == "true"
            if startsNewLine && !row.arrangedSubviews.isEmpty {
                row = makeHorizontalRow()
                content.addArrangedSubview(row)
            }
            if child.name == "include" {
                let reference = child.attributes["layout"] ?? ""
                if reference.contains("icon_brick_category") {
                    let icon = UIImageView(image: PocketCodeAndroidAssets.categoryIcon(for: category))
                    icon.contentMode = .scaleAspectFit
                    icon.tintColor = .white
                    icon.translatesAutoresizingMaskIntoConstraints = false
                    NSLayoutConstraint.activate([
                        icon.widthAnchor.constraint(equalToConstant: 40),
                        icon.heightAnchor.constraint(equalToConstant: 40)
                    ])
                    row.addArrangedSubview(icon)
                    insertedIcon = true
                }
                continue
            }
            guard child.name == "TextView" || child.name == "EditText" ||
                    child.name == "Spinner" || child.name == "CheckBox" ||
                    child.name == "ImageView" else { continue }
            if child.attributes["android:visibility"] == "gone" { continue }

            let identifier = child.attributes["android:id"] ?? ""
            let isSpinner = child.name == "Spinner"
            let isValueField = identifier.contains("edit_text") || child.name == "EditText" ||
                isSpinner
            if child.name == "ImageView" {
                let source = child.attributes["android:src"] ?? child.attributes["app:srcCompat"] ?? ""
                if source.hasPrefix("@drawable/") || source.hasPrefix("@mipmap/") {
                    let resource = String(source.dropFirst(source.firstIndex(of: "/").map { source.distance(from: source.startIndex, to: $0) + 1 } ?? source.count))
                    let image = PocketCodeAndroidAssets.drawable(named: resource + ".png")
                        ?? PocketCodeAndroidAssets.drawable(named: resource + ".webp")
                        ?? PocketCodeAndroidAssets.drawable(named: resource + ".jpg")
                    if let image {
                        let imageView = UIImageView(image: image)
                        imageView.contentMode = .scaleAspectFit
                        let width = CGFloat(Double((child.attributes["android:layout_width"] ?? "").replacingOccurrences(of: "dp", with: "")) ?? 24)
                        let height = CGFloat(Double((child.attributes["android:layout_height"] ?? "").replacingOccurrences(of: "dp", with: "")) ?? 24)
                        imageView.translatesAutoresizingMaskIntoConstraints = false
                        NSLayoutConstraint.activate([
                            imageView.widthAnchor.constraint(equalToConstant: max(12, width)),
                            imageView.heightAnchor.constraint(equalToConstant: max(12, height))
                        ])
                        row.addArrangedSubview(imageView)
                    }
                }
                continue
            }
            if child.name == "CheckBox" {
                let checkbox = UIButton(type: .system)
                checkbox.setImage(UIImage(systemName: "square"), for: .normal)
                checkbox.setImage(UIImage(systemName: "checkmark.square.fill"), for: .selected)
                checkbox.tintColor = .white
                checkbox.addAction(UIAction { [weak checkbox] _ in
                    checkbox?.isSelected.toggle()
                }, for: .touchUpInside)
                row.addArrangedSubview(checkbox)
                continue
            }
            let styleName = (child.attributes["style"] ?? "").replacingOccurrences(of: "@style/", with: "")
            let style = styleName.isEmpty ? [:] : PocketCodeAndroidAssets.androidStyleAttributes(named: styleName)
            func resolvedAttribute(_ name: String) -> String? {
                child.attributes[name] ?? style[name]
            }
            let label = UILabel()
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            let styleSize = style["android:textSize"].flatMap { raw -> CGFloat? in
                let number = raw.replacingOccurrences(of: "sp", with: "").replacingOccurrences(of: "dp", with: "")
                return Double(number).map { CGFloat($0) }
            } ?? (isValueField
                ? (PocketCodeAndroidAssets.androidDimension(named: "text_size_large") ?? 18)
                : (PocketCodeAndroidAssets.androidDimension(named: "text_size_medium") ?? 16))
            let androidTextColor = PocketCodeAndroidAssets.androidColor(resolvedAttribute("android:textColor"))
            if isValueField {
                label.textColor = androidTextColor ?? UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
            } else {
                label.textColor = androidTextColor ?? .white
            }
            if isValueField {
                let value = fieldValues.indices.contains(fieldIndex) ? fieldValues[fieldIndex] : (fieldValues.isEmpty ? detail : "")
                let currentIndex = fieldIndex
                fieldIndex += 1
                renderedFormulaField = true
                if isSpinner {
                    // Match the compact, outlined dropdown preview shown in the block picker.
                    // The containing brick handles selection; this control is visual only.
                    let selector = UIButton(type: .system)
                    selector.setTitle((value.isEmpty ? "…" : value) + "  ▾", for: .normal)
                    selector.setTitleColor(.white, for: .normal)
                    selector.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
                    selector.titleLabel?.lineBreakMode = .byTruncatingTail
                    selector.contentHorizontalAlignment = .center
                    selector.contentEdgeInsets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)
                    selector.backgroundColor = UIColor.white.withAlphaComponent(0.14)
                    selector.layer.cornerRadius = 6
                    selector.layer.borderWidth = 1
                    selector.layer.borderColor = UIColor.white.withAlphaComponent(0.32).cgColor
                    selector.accessibilityIdentifier = "android-spinner"
                    selector.accessibilityLabel = value
                    selector.isUserInteractionEnabled = false
                    selector.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                    selector.heightAnchor.constraint(greaterThanOrEqualToConstant: 27).isActive = true
                    row.addArrangedSubview(selector)
                    continue
                }
                if let onFieldChanged {
                    let input = UITextField()
                    input.text = value.isEmpty ? "…" : value
                    input.textColor = androidTextColor ?? UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
                    input.backgroundColor = PocketCodeAndroidAssets.androidColor(resolvedAttribute("backgroundTint"))
                        ?? UIColor.white.withAlphaComponent(0.94)
                    input.layer.cornerRadius = 5
                    input.clipsToBounds = true
                    input.textAlignment = .center
                    input.font = .systemFont(ofSize: styleSize, weight: .semibold)
                    input.borderStyle = .none
                    input.autocorrectionType = .no
                    input.spellCheckingType = .no
                    input.keyboardType = .default
                    input.returnKeyType = .done
                    input.addAction(UIAction { [weak input] _ in
                        input?.resignFirstResponder()
                    }, for: .editingDidEndOnExit)
                    input.setContentHuggingPriority(.required, for: .horizontal)
                    input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                    input.widthAnchor.constraint(greaterThanOrEqualToConstant: PocketCodeAndroidAssets.androidDimension(named: "brick_edit_text_min_width") ?? 48).isActive = true
                    input.addAction(UIAction { [weak input] _ in
                        onFieldChanged(currentIndex, input?.text ?? "")
                    }, for: .editingDidEnd)
                    row.addArrangedSubview(input)
                    continue
                }
                label.text = value.isEmpty ? "…" : value
                label.textColor = androidTextColor ?? UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1)
                label.backgroundColor = PocketCodeAndroidAssets.androidColor(resolvedAttribute("backgroundTint"))
                    ?? UIColor.white.withAlphaComponent(0.94)
                label.layer.cornerRadius = 5
                label.clipsToBounds = true
                label.textAlignment = .center
                label.setContentHuggingPriority(.required, for: .horizontal)
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                label.layoutMargins = UIEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)
                label.widthAnchor.constraint(greaterThanOrEqualToConstant: PocketCodeAndroidAssets.androidDimension(named: "brick_edit_text_min_width") ?? 48).isActive = true
            } else {
                let androidText = child.attributes["android:text"] ?? ""
                let resourceName = androidText.hasPrefix("@string/") ? String(androidText.dropFirst(8)) : ""
                let localizedText = resourceName.isEmpty
                    ? (androidText.hasPrefix("@") ? nil : androidText)
                    : PocketCodeAndroidAssets.androidString(named: resourceName)
                let isFirstText = textIndex == 0
                let isDynamicText = androidText.isEmpty && !identifier.isEmpty
                if isDynamicText {
                    let dynamicName: String
                    if identifier.contains("step_text_view") {
                        let quantity = Int(fieldValues.first ?? "") ?? 0
                        dynamicName = PocketCodeAndroidAssets.androidPlural(
                            named: "brick_move_n_step_plural", quantity: quantity
                        ) ?? "шагов"
                    } else if identifier.contains("time_text_view") {
                        dynamicName = "раз"
                    } else {
                        dynamicName = ""
                    }
                    label.text = dynamicName
                } else {
                    label.text = isFirstText ? (localizedText ?? title) : (localizedText ?? "")
                }
                label.textColor = androidTextColor ?? .white
                if resolvedAttribute("android:gravity")?.contains("center") == true {
                    label.textAlignment = .center
                }
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                textIndex += 1
            }
            row.addArrangedSubview(label)
        }

        if !renderedFormulaField && fieldValues.isEmpty && !detail.isEmpty {
            let summary = UILabel()
            summary.text = detail
            summary.textColor = UIColor.white.withAlphaComponent(0.92)
            summary.font = .systemFont(ofSize: 13, weight: .regular)
            summary.numberOfLines = 1
            summary.lineBreakMode = .byTruncatingTail
            summary.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            row.addArrangedSubview(summary)
        }

        if !insertedIcon, let iconImage = PocketCodeAndroidAssets.categoryIcon(for: category) {
            let icon = UIImageView(image: iconImage)
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 40),
                icon.heightAnchor.constraint(equalToConstant: 40)
            ])
            let firstRow = content.arrangedSubviews.first as? UIStackView ?? row
            firstRow.insertArrangedSubview(icon, at: 0)
        }
        guard content.arrangedSubviews.contains(where: { ($0 as? UIStackView)?.arrangedSubviews.isEmpty == false }) else { return nil }
        content.backgroundColor = .clear
        content.translatesAutoresizingMaskIntoConstraints = false
        return content
    }

    private static func makeHorizontalRow() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .fill
        row.spacing = PocketCodeAndroidAssets.androidDimension(named: "material_design_spacing_small") ?? 8
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 7, left: 13, bottom: 7, right: 12)
        return row
    }

    /// Preserve the order of controls while flattening Android wrapper containers.
    private static func flattenedLayoutChildren(of node: Node) -> [Node] {
        var result: [Node] = []
        for child in node.children {
            if ["LinearLayout", "FrameLayout", "RelativeLayout", "androidx.constraintlayout.widget.ConstraintLayout"].contains(child.name) {
                result.append(contentsOf: flattenedLayoutChildren(of: child))
            } else {
                result.append(child)
            }
        }
        return result
    }

    private static func findBrickLayout(in node: Node) -> Node? {
        if node.name == "org.catrobat.catroid.ui.BrickLayout" { return node }
        for child in node.children {
            if let found = findBrickLayout(in: child) { return found }
        }
        return nil
    }
}
