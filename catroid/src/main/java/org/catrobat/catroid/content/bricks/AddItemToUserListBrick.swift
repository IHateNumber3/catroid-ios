import Foundation

open class AddItemToUserListBrick: FormulaBrick {
    public required init() { super.init(); addAllowedBrickField(.listAddItem) }
    public convenience init(_ value: String) { self.init(); setFormulaWithBrickField(.listAddItem, Formula(value)) }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let list = Self.firstList(for: sprite)
        sequence.addAction(sprite.actionFactory.createAddItemToUserListAction(sprite, sequence, getFormulaWithBrickField(.listAddItem), list))
    }
    fileprivate static func firstList(for sprite: Sprite) -> UserList {
        if let list = sprite.userLists.first { return list }
        let list = UserList(name: "Список")
        sprite.userLists.append(list)
        return list
    }
}
