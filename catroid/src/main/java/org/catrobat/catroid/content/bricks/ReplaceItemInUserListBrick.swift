import Foundation

open class ReplaceItemInUserListBrick: FormulaBrick, UserListSelectableBrick {
    public var selectedUserList: UserList?
    public required init() {
        super.init()
        addAllowedBrickField(.replaceItemInUserlistValue)
        addAllowedBrickField(.replaceItemInUserlistIndex)
    }
    public convenience init(_ value: String, _ index: Double) {
        self.init()
        setFormulaWithBrickField(.replaceItemInUserlistValue, Formula(value))
        setFormulaWithBrickField(.replaceItemInUserlistIndex, Formula(index))
    }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? ReplaceItemInUserListBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createReplaceItemInUserListAction(sprite, sequence, getFormulaWithBrickField(.replaceItemInUserlistIndex), getFormulaWithBrickField(.replaceItemInUserlistValue), selectedUserList ?? AddItemToUserListBrick.firstList(for: sprite)))
    }
}
