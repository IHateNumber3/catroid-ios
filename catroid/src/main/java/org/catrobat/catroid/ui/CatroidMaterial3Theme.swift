import UIKit

/// Shared Material 3 visual system adapted from Catroid's Android palette.
/// Uses the Android app's deep-teal surfaces, light-cyan accent and amber actions.
public enum CatroidMaterial3 {
    public static let background = UIColor(hex: 0x04222C)
    public static let surface = UIColor(hex: 0x002B3B)
    public static let surfaceContainer = UIColor(hex: 0x004156)
    public static let surfaceContainerHigh = UIColor(hex: 0x00475E)
    public static let surfaceElevated = UIColor(hex: 0x075064)
    public static let primary = UIColor(hex: 0xA8DFF4)
    public static let onPrimary = UIColor(hex: 0x002B3B)
    public static let secondary = UIColor(hex: 0x00ACC1)
    public static let amber = UIColor(hex: 0xFFAB08)
    public static let onSurface = UIColor(hex: 0xF2FAFC)
    public static let onSurfaceVariant = UIColor(hex: 0xB7CDD4)
    public static let outline = UIColor(hex: 0x51656C)
    public static let destructive = UIColor(hex: 0xFF6B62)

    public static func apply(to controller: UIViewController, title: String? = nil) {
        controller.view.backgroundColor = background
        if let title { controller.title = title }
        controller.navigationController?.view.backgroundColor = background
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = surface
        appearance.titleTextAttributes = [.foregroundColor: onSurface]
        appearance.largeTitleTextAttributes = [.foregroundColor: onSurface]
        appearance.shadowColor = outline.withAlphaComponent(0.35)
        let bar = controller.navigationController?.navigationBar
        bar?.standardAppearance = appearance
        bar?.scrollEdgeAppearance = appearance
        bar?.compactAppearance = appearance
        bar?.tintColor = primary
        bar?.isTranslucent = false
        controller.navigationItem.largeTitleDisplayMode = .never
    }

    public static func style(_ table: UITableView, grouped: Bool = true) {
        table.backgroundColor = .clear
        table.separatorColor = outline.withAlphaComponent(0.55)
        table.sectionHeaderTopPadding = 8
        table.keyboardDismissMode = .interactive
        table.indicatorStyle = .white
        if grouped {
            table.backgroundView = nil
        }
    }

    public static func styleCard(_ view: UIView, elevated: Bool = false) {
        view.backgroundColor = elevated ? surfaceElevated : surfaceContainer
        view.layer.cornerRadius = 16
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 1
        view.layer.borderColor = outline.withAlphaComponent(0.45).cgColor
        view.clipsToBounds = true
    }

    public static func stylePrimaryButton(_ button: UIButton) {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = primary
        config.baseForegroundColor = onPrimary
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 16, weight: .semibold)
            return outgoing
        }
        button.configuration = config
        button.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
    }

    public static func styleTonalButton(_ button: UIButton) {
        var config = UIButton.Configuration.tinted()
        config.baseBackgroundColor = secondary
        config.baseForegroundColor = onSurface
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        button.configuration = config
        button.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
    }

    public static func styleTextField(_ field: UITextField) {
        field.backgroundColor = surfaceContainerHigh
        field.textColor = onSurface
        field.tintColor = primary
        field.layer.cornerRadius = 12
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = outline.cgColor
        field.leftView = field.leftView ?? UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: field.placeholder ?? "",
            attributes: [.foregroundColor: onSurfaceVariant]
        )
    }

    public static func styleLabel(_ label: UILabel, secondary: Bool = false) {
        label.textColor = secondary ? onSurfaceVariant : onSurface
    }

    public static func styleCell(_ cell: UITableViewCell) {
        cell.backgroundColor = surfaceContainer
        cell.contentView.backgroundColor = .clear
        cell.textLabel?.textColor = onSurface
        cell.detailTextLabel?.textColor = onSurfaceVariant
        cell.tintColor = primary
        cell.selectedBackgroundView = UIView()
        cell.selectedBackgroundView?.backgroundColor = surfaceElevated
        cell.layer.cornerRadius = 12
        cell.layer.cornerCurve = .continuous
        cell.clipsToBounds = true
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
