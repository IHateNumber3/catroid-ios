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
    private let textSize: CGFloat
    private let color: UIColor
    private let alignment: Int
    private var xPosition: Int
    private var yPosition: Int
    private let labelNode = SKLabelNode(fontNamed: "Helvetica")

    public private(set) var variableNameToCompare: String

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

    /// Resolve the live variable by name in project, multiplayer, then sprite scope.
    /// The brick's stored UserVariable can be a detached XML/editor instance; its value
    /// is not necessarily the object updated by Set Variable actions at runtime.
    public func updateVariables() {
        guard let project = ProjectManager.shared.currentProject else {
            labelNode.isHidden = true
            return
        }

        if variableToShow.isDummy {
            labelNode.text = "No variable selected"
            labelNode.isHidden = false
            return
        }

        let candidates = project.userVariables + project.multiplayerVariables + sprite.userVariables
        guard let liveVariable = candidates.first(where: { $0.name == variableNameToCompare }),
              liveVariable.isVisible else {
            labelNode.isHidden = true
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

        labelNode.text = rendered
        labelNode.isHidden = rendered.isEmpty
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
