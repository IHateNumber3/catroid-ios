import Foundation

open class WriteListOnDeviceBrick: BrickBaseType {
    public required init() { super.init() }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createWriteListOnDeviceAction(AddItemToUserListBrick.firstList(for: sprite)))
    }
}
