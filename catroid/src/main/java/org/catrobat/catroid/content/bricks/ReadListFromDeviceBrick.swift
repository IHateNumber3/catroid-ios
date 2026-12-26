import Foundation

open class ReadListFromDeviceBrick: BrickBaseType {
    public required init() { super.init() }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createReadListFromDeviceAction(AddItemToUserListBrick.firstList(for: sprite)))
    }
}
