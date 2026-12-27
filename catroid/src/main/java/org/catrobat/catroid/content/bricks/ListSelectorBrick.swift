import Foundation

/// В Kotlin это абстрактный класс с UI; здесь — только модельная часть.
/// Single-list counterpart to ListSelectorBrick, used by native Pocket Code data bricks.
public protocol UserListSelectableBrick: Brick {
    var selectedUserList: UserList? { get set }
}

public protocol ListSelectorBrick: Brick {
    var userLists: [UserList] { get set }
    func deselectElements(_ deletedElements: [UserData])
}

public extension ListSelectorBrick {
    func deselectElements(_ deletedElements: [UserData]) {
        for element in deletedElements {
            userLists.removeAll { $0.name == element.name }
        }
    }
}
