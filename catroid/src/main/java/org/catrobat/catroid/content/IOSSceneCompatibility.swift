import Foundation

/// Filename encoding used by scene folders. Keeps path separators and reserved characters out of names.
public enum FileMetaDataExtractor {
    public static func encodeSpecialCharsForFileSystem(_ name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r")
        return name.components(separatedBy: forbidden).joined(separator: "_")
    }
}

/// Backpack storage location for scenes when no project is attached.
public final class BackpackListManager {
    public static let shared = BackpackListManager()
    public let backpackSceneDirectory: URL
    private init() {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        backpackSceneDirectory = base.appendingPathComponent("Backpack/Scenes", isDirectory: true)
    }
}

/// Android-compatible clone-selection brick. Keeps the scene editor's selected target
/// while preserving the Android brick type and guarded action-dispatch behavior.
open class CloneBrick: AndroidCompatibleBrick {
    public var objectToClone: Sprite?
    public var selectedItem: Sprite? {
        get { objectToClone }
        set { objectToClone = newValue }
    }
    public var selectedTargetName: String? {
        let archivedName = catrobatXMLArchive?[child: "iosCloneTargetName"]?.text ?? ""
        return objectToClone?.name ?? (archivedName.isEmpty ? nil : archivedName)
    }

    public required init() {
        super.init(androidTypeName: "CloneBrick")
    }

    public func resetSpinner() {
        objectToClone = nil
        catrobatXMLArchive?.removeChildren(named: "objectToClone")
        catrobatXMLArchive?.setText("", forChild: "iosCloneTargetName")
    }

    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        objectToClone = (other as? CloneBrick)?.objectToClone
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let storedName = catrobatXMLArchive?[child: "iosCloneTargetName"]?.text ?? ""
        let scene = ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
        let archivedTarget = scene?.spriteList.first { $0.name == storedName }
        sequence.addAction(sprite.actionFactory.createCloneAction(objectToClone ?? archivedTarget ?? sprite))
    }
}

/// Message reference used by broadcast bricks.
open class BroadcastMessageBrick: BrickBaseType {
    public var broadcastMessage: String?
    public required init() { super.init() }
}
