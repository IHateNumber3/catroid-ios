import Foundation

/// Catroid SetRotationStyleBrick: 0 = left/right, 1 = all around, 2 = none.
open class SetRotationStyleBrick: BrickBaseType {
    public var rotationStyle: Int = Look.rotationStyleAllAround

    public required init() { super.init() }

    public convenience init(_ rotationStyle: Int) {
        self.init()
        self.rotationStyle = min(max(rotationStyle, Look.rotationStyleLeftRightOnly), Look.rotationStyleNone)
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createSetRotationStyleAction(sprite, rotationStyle))
    }
}
