import CoreFoundation
import SpriteKit
import UIKit

/// Renders a Catrobat "show variable" label using the same size, color,
/// alignment and variable-scope rules as Android's ShowTextActor.
public final class ShowTextActor: SKNode {
    public static let defaultAlignment = 1
    private static let defaultTextSize: CGFloat = 45
    private static let maximumTextSize: CGFloat = 1125

    private let variableToShow: UserVariable
    private let sprite: Sprite
    private let androidStringProvider: AndroidStringProvider
    private var textSize: CGFloat
    private var color: UIColor
    private var alignment: Int
    private var xPosition: Int
    private var yPosition: Int
    private let labelNode = SKLabelNode(fontNamed: "Helvetica")

    public private(set) var variableNameToCompare: String

    /// Cached render state: avoid touching SpriteKit text nodes unless the value or visibility changed.
    private var lastRenderedText: String?
    private var lastRenderedHidden: Bool?

    public init(userVariable: UserVariable,
                xPosition: Int,
                yPosition: Int,
                relativeSize: Float,
                color: String,
                sprite: Sprite,
                alignment: Int = ShowTextActor.defaultAlignment,
                androidStringProvider: AndroidStringProvider = AndroidStringProvider()) {
        self.variableToShow = userVariable
        self.variableNameToCompare = userVariable.name
        self.sprite = sprite
        self.androidStringProvider = androidStringProvider
        self.xPosition = xPosition
        self.yPosition = yPosition
        self.textSize = min(max(0, ShowTextActor.defaultTextSize * CGFloat(relativeSize)),
                            ShowTextActor.maximumTextSize)
        self.color = Self.parseColor(color)
        self.alignment = alignment
        super.init()
        setupLabel()
        updateVariables()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLabel() {
        labelNode.fontSize = textSize
        labelNode.fontColor = color
        switch alignment {
        case 0: labelNode.horizontalAlignmentMode = .left
        case 2: labelNode.horizontalAlignmentMode = .right
        default: labelNode.horizontalAlignmentMode = .center
        }
        labelNode.verticalAlignmentMode = .baseline
        updatePosition()
        addChild(labelNode)
    }

    private func updatePosition() {
        // Android applies a small default x offset when drawing the variable bitmap.
        labelNode.position = CGPoint(x: CGFloat(xPosition) + 3, y: CGFloat(yPosition))
    }

    /// Resolve the actual runtime variable, not a detached variable copied from a brick.
    public static func resolveLiveVariable(named name: String, sprite: Sprite) -> UserVariable? {
        guard let project = ProjectManager.shared.currentProject else { return nil }
        // Formula evaluation resolves sprite-local variables before project variables.
        // Android's renderer also draws the sprite list last, so a same-named local
        // variable is the value that remains visible. Keep the same precedence here.
        return sprite.userVariables.first(where: { $0.name == name })
            ?? project.multiplayerVariables.first(where: { $0.name == name })
            ?? project.userVariables.first(where: { $0.name == name })
    }

    public static func setVariableVisibility(named name: String, sprite: Sprite, visible: Bool) {
        resolveLiveVariable(named: name, sprite: sprite)?.setVisible(visible)
    }

    /// Update an existing label in place. This keeps repeated Show Variable bricks
    /// from deleting and recreating the node on every pass through a loop.
    public func updateDisplay(xPosition: Int, yPosition: Int, relativeSize: Float,
                              color: String, alignment: Int) {
        self.xPosition = xPosition
        self.yPosition = yPosition
        self.textSize = min(max(0, Self.defaultTextSize * CGFloat(relativeSize)), Self.maximumTextSize)
        self.color = Self.parseColor(color)
        self.alignment = alignment
        labelNode.fontSize = textSize
        labelNode.fontColor = self.color
        switch alignment {
        case 0: labelNode.horizontalAlignmentMode = .left
        case 2: labelNode.horizontalAlignmentMode = .right
        default: labelNode.horizontalAlignmentMode = .center
        }
        updatePosition()
        updateVariables()
    }

    /// Resolve the live variable by name in project, multiplayer, then sprite scope.
    /// The brick's stored UserVariable can be a detached XML/editor instance; its value
    /// is not necessarily the object updated by Set Variable actions at runtime.
    public func updateVariables() {
        guard ProjectManager.shared.currentProject != nil else {
            applyRenderedState(text: nil, hidden: true)
            return
        }

        if variableToShow.isDummy {
            applyRenderedState(text: "No variable selected", hidden: false)
            return
        }

        guard let liveVariable = Self.resolveLiveVariable(named: variableNameToCompare, sprite: sprite),
              liveVariable.isVisible else {
            applyRenderedState(text: nil, hidden: true)
            return
        }

        let value = liveVariable.value
        let rendered: String
        if let boolean = value as? Bool {
            rendered = androidStringProvider.getTrueOrFalse(boolean)
        } else if let number = value as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID() {
            let doubleValue = number.doubleValue
            if doubleValue.isFinite && doubleValue.rounded() == doubleValue {
                rendered = String(format: "%.0f", doubleValue)
            } else {
                rendered = String(describing: value)
            }
        } else {
            rendered = String(describing: value)
        }

        applyRenderedState(text: rendered, hidden: rendered.isEmpty)
    }

    private func applyRenderedState(text: String?, hidden: Bool) {
        if lastRenderedText != text {
            labelNode.text = text
            lastRenderedText = text
        }
        if lastRenderedHidden != hidden {
            labelNode.isHidden = hidden
            lastRenderedHidden = hidden
        }
    }

    private static func parseColor(_ value: String) -> UIColor {
        let hex = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hex.count == 7, hex.first == "#",
              let rgb = UInt64(hex.dropFirst(), radix: 16) else {
            // Android ShowTextActor uses black when the stored color is invalid.
            return .black
        }
        return UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }

    public func setPositionX(_ xPosition: Int) {
        self.xPosition = xPosition
        updatePosition()
    }

    public func setPositionY(_ yPosition: Int) {
        self.yPosition = yPosition
        updatePosition()
    }

    public var targetVariableNameToCompare: String { variableNameToCompare }
    public var associatedSprite: Sprite { sprite }
}
