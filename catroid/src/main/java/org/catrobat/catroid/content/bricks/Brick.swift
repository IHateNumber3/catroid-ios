import Foundation

/// Аналог интерфейса Brick. UI-часть (getView, getPrototypeView, CheckBox, spinners)
/// вынесена в отдельный слой (BrickView) и будет портирована вместе с UI.
public protocol Brick: AnyObject {
    /// Runtime-safe dispatch helpers used by composite bricks through the Brick existential.
    func addRequiredResourcesIfAllowed(_ resourcesSet: ResourcesSet)
    func addActionToSequenceIfAllowed(sprite: Sprite, sequence: ScriptSequenceAction)

    func addRequiredResources(_ resourcesSet: ResourcesSet)
    func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction)

    func clone() -> Brick
    func addToFlatList(_ bricks: inout [Brick])
    func consistsOfMultipleParts() -> Bool
    func getAllParts() -> [Brick]

    var script: Script? { get }
    var positionInScript: Int { get }
    var parent: Brick? { get }
    func setParent(_ parent: Brick?)

    var dragAndDropTargetList: [Brick] { get }
    var positionInDragAndDropTargetList: Int { get }

    func removeChild(_ brick: Brick) -> Bool

    var isCommentedOut: Bool { get }
    func setCommentedOut(_ commentedOut: Bool)

    func hasHelpPage() -> Bool
    func getHelpUrl(category: String) -> String

    var brickID: UUID { get }

    func findBricksInNestedBricks(brickIds: [UUID]) -> [Brick]?
    func addBrickInNestedBrick(parentId: UUID, subStackIndex: Int, bricksToAdd: [Brick]) -> Bool
}


public extension Brick {
    func addRequiredResourcesIfAllowed(_ resourcesSet: ResourcesSet) {
        let typeName = (self as? AndroidCompatibleBrick)?.androidTypeName
            ?? String(describing: type(of: self))
        guard !AndroidCompatibleBrick.isRestrictedHardwareType(typeName) else { return }
        addRequiredResources(resourcesSet)
    }

    func addActionToSequenceIfAllowed(sprite: Sprite, sequence: ScriptSequenceAction) {
        let typeName = (self as? AndroidCompatibleBrick)?.androidTypeName
            ?? String(describing: type(of: self))
        guard !AndroidCompatibleBrick.isRestrictedHardwareType(typeName) else { return }
        addActionToSequence(sprite: sprite, sequence: sequence)
    }
}
