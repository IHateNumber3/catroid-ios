import UIKit

/// Flow container used by Android-compatible brick prototypes.
/// Its measurement and placement share one line-breaking pass so the
/// height reported to Auto Layout always matches the frames placed on screen.
public class BrickLayout: UIView {

    public static let horizontal = 0
    public static let vertical = 1

    public var horizontalSpacing: CGFloat = 0 {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }
    public var verticalSpacing: CGFloat = 0 {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }
    public var orientation: Int = 0
    public var debugDraw: Bool = false
    public var userBrick: Bool = false
    public var usePng: Bool = false {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    /// Adapter hook for Android Spinner equivalents and XML forceNewLine fields.
    /// Return true when the view must begin a new line.
    public var forcesNewLine: ((UIView) -> Bool)?
    /// Adapter hook for Spinner-like controls; Android puts the following child on a new line too.
    public var isSpinnerEquivalent: ((UIView) -> Bool)?
    /// Adapter hook for XML editText fields whose widths share the remaining line width.
    public var isEditableField: ((UIView) -> Bool)?

    private struct Item {
        let view: UIView
        var size: CGSize
    }

    private struct Line {
        var items: [Item] = []
        var height: CGFloat = 0
        var width: CGFloat = 0
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayout()
    }

    private func setupLayout() {
        clipsToBounds = false
    }

    private var isRightToLeft: Bool {
        UIView.userInterfaceLayoutDirection(for: semanticContentAttribute) == .rightToLeft
    }

    private func contentInsets(for width: CGFloat) -> UIEdgeInsets {
        let leading = usePng ? 0 : width * 0.14
        return UIEdgeInsets(top: 0, left: leading, bottom: 0, right: 0)
    }

    private func measuredSize(of view: UIView, constrainedTo width: CGFloat) -> CGSize {
        let proposed = view.sizeThatFits(CGSize(width: max(0, width), height: CGFloat.greatestFiniteMagnitude))
        let intrinsic = view.intrinsicContentSize
        let fallbackWidth = intrinsic.width > 0 && intrinsic.width.isFinite ? intrinsic.width : view.bounds.width
        let fallbackHeight = intrinsic.height > 0 && intrinsic.height.isFinite ? intrinsic.height : view.bounds.height
        let measuredWidth = proposed.width > 0 && proposed.width.isFinite ? proposed.width : fallbackWidth
        let measuredHeight = proposed.height > 0 && proposed.height.isFinite ? proposed.height : fallbackHeight
        return CGSize(width: min(max(0, measuredWidth), max(0, width)),
                      height: max(0, measuredHeight))
    }

    private func makeLines(for availableWidth: CGFloat) -> [Line] {
        let width = max(0, availableWidth)
        var lines: [Line] = []
        var current = Line()
        for child in subviews where !child.isHidden && child.alpha > 0.001 {
            let spinner = isSpinnerEquivalent?(child) == true
            let mustStartLine = forcesNewLine?(child) ?? false
            var itemSize = measuredSize(of: child, constrainedTo: width)
            let editableField = isEditableField?(child) == true
            if editableField {
                // Keep each inline formula input independent. A normal field has
                // a compact width; multiline text inputs alone may use the row width.
                itemSize.width = min(itemSize.height > 40 ? width : formulaFieldWidth, width)
            }
            if spinner {
                // Spinner selectors stay beside their labels/values instead of
                // forcing a full-width row. Long names are truncated by the control.
                itemSize.width = min(itemSize.width, min(spinnerMaximumWidth, width))
            }

            if mustStartLine && !current.items.isEmpty {
                lines.append(current)
                current = Line()
            }

            let spacing = current.items.isEmpty ? 0 : horizontalSpacing
            if !current.items.isEmpty && current.width + spacing + itemSize.width > width {
                lines.append(current)
                current = Line()
            }

            let itemSpacing = current.items.isEmpty ? 0 : horizontalSpacing
            current.items.append(Item(view: child, size: itemSize))
            current.width += itemSpacing + itemSize.width
            current.height = max(current.height, itemSize.height)
        }

        if !current.items.isEmpty {
            lines.append(current)
        }

        return lines
    }

    private let formulaFieldWidth: CGFloat = 76
    private let spinnerMaximumWidth: CGFloat = 168

    private func measuredLayout(for size: CGSize) -> (lines: [Line], size: CGSize) {
        let insets = contentInsets(for: size.width)
        let availableWidth = max(0, size.width - insets.left - insets.right)
        let lines = makeLines(for: availableWidth)
        let contentHeight = lines.reduce(CGFloat.zero) { $0 + $1.height }
            + CGFloat(max(0, lines.count - 1)) * verticalSpacing
        let contentWidth = lines.map(\.width).max() ?? 0
        return (lines, CGSize(width: min(size.width, contentWidth + insets.left + insets.right),
                              height: contentHeight))
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        measuredLayout(for: size).size
    }

    public override var intrinsicContentSize: CGSize {
        let width = bounds.width > 0 ? bounds.width : UIView.noIntrinsicMetric
        guard width != UIView.noIntrinsicMetric else {
            return CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
        }
        let measured = measuredLayout(for: CGSize(width: width, height: UIView.noIntrinsicMetric)).size
        return CGSize(width: UIView.noIntrinsicMetric, height: measured.height)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let insets = contentInsets(for: bounds.width)
        let layout = measuredLayout(for: bounds.size)
        var y: CGFloat = 0

        for line in layout.lines {
            var x = isRightToLeft ? bounds.width - insets.right : insets.left
            for item in line.items {
                if isRightToLeft {
                    x -= item.size.width
                }
                let verticalOffset = max(0, (line.height - item.size.height) / 2)
                item.view.frame = CGRect(x: x, y: y + verticalOffset,
                                         width: item.size.width, height: item.size.height)
                if isRightToLeft {
                    x -= horizontalSpacing
                } else {
                    x += item.size.width + horizontalSpacing
                }
            }
            y += line.height + verticalSpacing
        }
    }

    public override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard debugDraw, let context = UIGraphicsGetCurrentContext() else { return }
        context.setStrokeColor(UIColor.red.cgColor)
        context.setLineWidth(1)
        for child in subviews where !child.isHidden {
            context.stroke(child.frame)
        }
    }
}
