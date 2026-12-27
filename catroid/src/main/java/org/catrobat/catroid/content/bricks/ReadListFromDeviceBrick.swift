import Foundation

open class ReadListFromDeviceBrick: BrickBaseType, UserListSelectableBrick {
    public var selectedUserList: UserList?
    public required init() { super.init() }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? ReadListFromDeviceBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createReadListFromDeviceAction(selectedUserList ?? AddItemToUserListBrick.firstList(for: sprite)))
    }
}
