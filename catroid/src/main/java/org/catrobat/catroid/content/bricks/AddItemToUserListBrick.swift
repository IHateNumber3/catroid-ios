import Foundation

open class AddItemToUserListBrick: FormulaBrick, UserListSelectableBrick {
    public var selectedUserList: UserList?

    public required init() { super.init(); addAllowedBrickField(.listAddItem) }
    public convenience init(_ value: String) { self.init(); setFormulaWithBrickField(.listAddItem, Formula(value)) }
    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? AddItemToUserListBrick { selectedUserList = other.selectedUserList }
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let list = selectedUserList ?? Self.firstList(for: sprite)
        sequence.addAction(sprite.actionFactory.createAddItemToUserListAction(sprite, sequence, getFormulaWithBrickField(.listAddItem), list))
    }
    public static func firstList(for sprite: Sprite) -> UserList {
        if let list = ProjectManager.shared.currentProject?.userLists.first { return list }
        if let list = sprite.userLists.first { return list }
        let list = UserList(name: "Список")
        sprite.userLists.append(list)
        return list
    }
}
