import Foundation

open class InsertItemIntoUserListBrick: FormulaBrick, UserListSelectableBrick {
    public var selectedUserList: UserList?
    public required init() {
        super.init()
        addAllowedBrickField(.insertItemIntoUserlistValue)
        addAllowedBrickField(.insertItemIntoUserlistIndex)
    }
    public convenience init(_ value: String, _ index: Double) {
        self.init()
        setFormulaWithBrickField(.insertItemIntoUserlistValue, Formula(value))
        setFormulaWithBrickField(.insertItemIntoUserlistIndex, Formula(index))
    }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? InsertItemIntoUserListBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createInsertItemIntoUserListAction(sprite, sequence, getFormulaWithBrickField(.insertItemIntoUserlistIndex), getFormulaWithBrickField(.insertItemIntoUserlistValue), selectedUserList ?? AddItemToUserListBrick.firstList(for: sprite)))
    }
}
