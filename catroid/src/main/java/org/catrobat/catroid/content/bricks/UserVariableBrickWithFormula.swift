import Foundation

/// Formula brick whose target is a selectable object-, project-, or multiplayer variable.
open class UserVariableBrickWithFormula: FormulaBrick {
    public var userVariable: UserVariable?

    public func getUserVariable() -> UserVariable? { userVariable }
    public func setUserVariable(_ variable: UserVariable?) { userVariable = variable }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? UserVariableBrickWithFormula {
            userVariable = other.userVariable
        }
    }
}
