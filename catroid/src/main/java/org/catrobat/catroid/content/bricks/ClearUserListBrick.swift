import Foundation

open class ClearUserListBrick: BrickBaseType {
    public required init() { super.init() }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createClearUserListAction(AddItemToUserListBrick.firstList(for: sprite)))
    }
}
