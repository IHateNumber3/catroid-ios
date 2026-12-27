import Foundation

open class DeleteItemOfUserListBrick: FormulaBrick, UserListSelectableBrick {
    public var selectedUserList: UserList?
    public required init() { super.init(); addAllowedBrickField(.listDeleteItem) }
    public convenience init(_ index: Double) { self.init(); setFormulaWithBrickField(.listDeleteItem, Formula(index)) }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? DeleteItemOfUserListBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createDeleteItemOfUserListAction(sprite, sequence, getFormulaWithBrickField(.listDeleteItem), selectedUserList ?? AddItemToUserListBrick.firstList(for: sprite)))
    }
}
