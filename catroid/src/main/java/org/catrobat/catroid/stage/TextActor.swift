import Foundation
import SpriteKit
import UIKit

/// Scene actor used by the Catrobat Set Text action.
public final class TextActor: Actor {
    private let labelNode = SKLabelNode(fontNamed: "Helvetica")

    public var text: String {
        didSet { labelNode.text = text }
    }

    public var posX: Int {
        didSet { updatePosition() }
    }

    public var posY: Int {
        didSet { updatePosition() }
    }

    /// SpriteKit node rendered by the active StageScene.
    public var node: SKLabelNode { labelNode }

    public init(text: String, posX: Int, posY: Int) {
        self.text = text
        self.posX = posX
        self.posY = posY
        super.init()
        labelNode.text = text
        labelNode.fontSize = 16.0
        labelNode.fontColor = .red
        labelNode.verticalAlignmentMode = .baseline
        labelNode.name = "__catroid_set_text"
        updatePosition()
    }

    private func updatePosition() {
        labelNode.position = CGPoint(x: CGFloat(posX), y: CGFloat(posY))
    }

    public func setPosX(_ posX: Int) {
        self.posX = posX
    }

    public func setPosY(_ posY: Int) {
        self.posY = posY
    }

    public func setText(_ text: String) {
        self.text = text
    }
}
