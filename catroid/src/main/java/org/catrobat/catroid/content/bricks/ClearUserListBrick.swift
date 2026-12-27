import Foundation

open class ClearUserListBrick: BrickBaseType, UserListSelectableBrick {
    public var selectedUserList: UserList?

    public required init() { super.init() }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? ClearUserListBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createClearUserListAction(
            selectedUserList ?? AddItemToUserListBrick.firstList(for: sprite)
        ))
    }
}
