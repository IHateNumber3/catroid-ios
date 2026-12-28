import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Small lossless XML tree used by the Catrobat XStream compatibility layer.
/// It intentionally preserves unknown elements and attributes instead of dropping them.
public final class CatrobatXMLNode {
    public var name: String
    public var attributes: [String: String]
    public var text: String
    public var children: [CatrobatXMLNode]

    public init(name: String, attributes: [String: String] = [:], text: String = "", children: [CatrobatXMLNode] = []) {
        self.name = name
        self.attributes = attributes
        self.text = text
        self.children = children
    }

    public subscript(child name: String) -> CatrobatXMLNode? {
        return children.first { $0.name == name }
    }

    public func descendants(named target: String) -> [CatrobatXMLNode] {
        var result: [CatrobatXMLNode] = []
        for child in children {
            if child.name == target { result.append(child) }
            result.append(contentsOf: child.descendants(named: target))
        }
        return result
    }

    public func xmlString() -> String {
        let attrs = attributes.keys.sorted().map { key in
            " \(key)=\"\(Self.escape(attributes[key] ?? "", attribute: true))\""
        }.joined()
        if children.isEmpty && text.isEmpty { return "<\(name)\(attrs)/>" }
        let body = Self.escape(text, attribute: false) + children.map { $0.xmlString() }.joined()
        return "<\(name)\(attrs)>\(body)</\(name)>"
    }

    /// Deep copy used before merging edited model values into an archived XStream node.
    public func deepCopy() -> CatrobatXMLNode {
        CatrobatXMLNode(name: name, attributes: attributes, text: text,
                        children: children.map { $0.deepCopy() })
    }

    public func setChild(_ child: CatrobatXMLNode) {
        if let index = children.firstIndex(where: { $0.name == child.name }) {
            children[index] = child
            // XStream fields represented by setChild are singular. Remove duplicate
            // stale copies so the next import cannot pick an older value.
            var foundReplacement = false
            children.removeAll { candidate in
                guard candidate.name == child.name else { return false }
                if !foundReplacement {
                    foundReplacement = true
                    return false
                }
                return true
            }
        } else {
            children.append(child)
        }
    }

    public func setText(_ value: String, forChild name: String) {
        if let child = self[child: name] {
            child.text = value
            child.children.removeAll()
            var foundValue = false
            children.removeAll { candidate in
                guard candidate.name == name else { return false }
                if !foundValue {
                    foundValue = true
                    return false
                }
                return true
            }
        } else {
            children.append(CatrobatXMLNode(name: name, text: value))
        }
    }

    public func removeChildren(named name: String) {
        children.removeAll { $0.name == name }
    }

    private static func escape(_ value: String, attribute: Bool) -> String {
        var result = value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        if attribute {
            result = result.replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "'", with: "&apos;")
        }
        return result
    }
}

public enum CatrobatXMLArchiveError: Error {
    case malformedXML(String)
    case missingScriptList
    case objectNotFound(String)
    case ambiguousObjectName(String)
    case invalidObjectIndex(Int)
}

private final class CatrobatXMLTreeParser: NSObject, XMLParserDelegate {
    private(set) var root: CatrobatXMLNode?
    private var stack: [CatrobatXMLNode] = []
    private var parseError: Error?

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let node = CatrobatXMLNode(name: elementName, attributes: attributeDict)
        if let parent = stack.last { parent.children.append(node) }
        else { root = node }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard let string = String(data: CDATABlock, encoding: .utf8) else { return }
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        self.parseError = parseError
    }

    static func parse(_ data: Data) throws -> CatrobatXMLNode {
        let delegate = CatrobatXMLTreeParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), let root = delegate.root else {
            throw CatrobatXMLArchiveError.malformedXML(String(describing: delegate.parseError ?? parser.parserError ?? NSError(domain: "CatrobatXML", code: 1)))
        }
        return root
    }
}

/// A brick unknown to this iOS build remains in the script as an inert model object.
/// Its original XML (including formulas and custom fields) is written back unchanged.
public final class ArchivedBrick: BrickBaseType {
    public var archivedTypeName = ""
    public required init() { super.init() }

    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        archivedTypeName = (other as? ArchivedBrick)?.archivedTypeName ?? ""
    }
}

/// Fallback for script subclasses not yet ported to the iOS target.
public final class ArchivedScript: Script {
    public var archivedTypeName = ""
    public override func copyState(from other: Script) {
        super.copyState(from: other)
        archivedTypeName = (other as? ArchivedScript)?.archivedTypeName ?? ""
    }

    public override var scriptBrick: ScriptBrick {
        if cachedScriptBrick == nil { cachedScriptBrick = EmptyEventBrick(script: self) }
        return cachedScriptBrick!
    }
    public override func createEventId(for sprite: Sprite) -> EventId? { return nil }
}

/// Decoder for XStream's <script type="..."> and <brick type="..."> nodes.
/// The raw node is retained on every decoded object, so unported parameters survive a save.
public enum CatrobatScriptArchiveCodec {
    public static func parse(_ data: Data) throws -> CatrobatXMLNode {
        return try CatrobatXMLTreeParser.parse(data)
    }

    public static func decodeScriptList(from objectNode: CatrobatXMLNode,
                                        sprite: Sprite? = nil) -> [Script] {
        guard let list = objectNode[child: "scriptList"] else { return [] }
        return list.children.filter { $0.name == "script" }.map { decodeScript($0, sprite: sprite) }
    }

    /// Convenience entry point for a real code.xml file and an already-created Sprite model.
    public static func restoreScripts(on sprite: Sprite, from codeXML: Data) throws {
        let root = try parse(codeXML)
        let matchingObjects = root.descendants(named: "object").filter {
            $0.attributes["name"] == sprite.name
        }
        guard let objectNode = matchingObjects.first else {
            throw CatrobatXMLArchiveError.objectNotFound(sprite.name)
        }
        // Object names are not guaranteed to be unique across scenes. Silently taking
        // the first match can attach another scene's scripts to this sprite.
        guard matchingObjects.count == 1 else {
            throw CatrobatXMLArchiveError.ambiguousObjectName(sprite.name)
        }
        restoreScripts(on: sprite, from: objectNode)
    }

    /// Restore from the object's zero-based position in code.xml. This is the
    /// unambiguous entry point for importers that already preserve object ordering.
    public static func restoreScripts(on sprite: Sprite, from codeXML: Data,
                                      objectIndex: Int) throws {
        let root = try parse(codeXML)
        let objects = root.descendants(named: "object")
        guard objects.indices.contains(objectIndex) else {
            throw CatrobatXMLArchiveError.invalidObjectIndex(objectIndex)
        }
        let objectNode = objects[objectIndex]
        guard objectNode.attributes["name"] == sprite.name else {
            throw CatrobatXMLArchiveError.objectNotFound(sprite.name)
        }
        restoreScripts(on: sprite, from: objectNode)
    }

    public static func restoreScripts(on sprite: Sprite, from objectNode: CatrobatXMLNode) {
        sprite.removeAllScripts()
        for script in decodeScriptList(from: objectNode, sprite: sprite) { sprite.addScript(script) }
    }

    public static func restoreUserDefinedBrickDefinitions(on sprite: Sprite,
                                                             from objectNode: CatrobatXMLNode) {
        guard let list = objectNode[child: "userDefinedBrickList"] else { return }
        for node in list.children where node.name == "brick" {
            if let brick = decodeBrick(node, sprite: sprite) as? UserDefinedBrick {
                sprite.addUserDefinedBrick(brick)
            }
        }
    }

    public static func encodeUserDefinedBrickDefinitions(_ bricks: [Brick],
                                                              archived: CatrobatXMLNode? = nil) -> CatrobatXMLNode {
        let encoded = bricks.map { encodeBrick($0) }
        // Definitions whose class is not implemented on iOS are not added to
        // Sprite.userDefinedBrickList during decoding. Keep those raw entries,
        // but do not resurrect a supported definition that the user deleted.
        let knownDefinitionTypes: Set<String> = ["UserDefinedBrick", "UserDefinedReceiverBrick"]
        let preserved = archived?.children.filter { child in
            // Keep future metadata and definitions whose class is not implemented.
            // A supported definition omitted from the model was intentionally deleted.
            guard child.name == "brick" else { return true }
            return !knownDefinitionTypes.contains(child.attributes["type"] ?? "")
        }.map { $0.deepCopy() } ?? []
        let list = archived?.deepCopy() ?? CatrobatXMLNode(name: "userDefinedBrickList")
        list.name = "userDefinedBrickList"
        list.children = encoded + preserved
        return list
    }

    public static func encodeScriptList(_ scripts: [Script], sprite: Sprite? = nil,
                                        archived: CatrobatXMLNode? = nil) -> CatrobatXMLNode {
        let list = archived?.deepCopy() ?? CatrobatXMLNode(name: "scriptList")
        list.name = "scriptList"
        let encoded = scripts.map { encodeScript($0, sprite: sprite) }
        let extensions = archived?.children.filter { $0.name != "script" }.map { $0.deepCopy() } ?? []
        list.children = encoded + extensions
        return list
    }

    public static func encodeScript(_ script: Script, sprite: Sprite? = nil) -> CatrobatXMLNode {
        let node = script.catrobatXMLArchive?.deepCopy()
            ?? CatrobatXMLNode(name: "script", attributes: ["type": String(describing: type(of: script))])
        let archivedScriptType = (script as? ArchivedScript)?.archivedTypeName
        node.attributes["type"] = (archivedScriptType?.isEmpty == false
            ? archivedScriptType : nil) ?? String(describing: type(of: script))
        // XStreamScriptConverter stores the script's position as XML attributes.
        node.attributes["posX"] = String(script.posX)
        node.attributes["posY"] = String(script.posY)
        node.removeChildren(named: "posX")
        node.removeChildren(named: "posY")
        // ScriptBrick triggers belong to the script header, never to its executable
        // brickList. Older iOS palette versions incorrectly inserted them as body bricks.
        let executableBricks = script.brickList.filter { !isScriptTriggerBrick($0) }
        node.setChild(CatrobatXMLNode(name: "brickList", children: executableBricks.map { encodeBrick($0, sprite: sprite) }))
        node.setText(String(script.commentedOut), forChild: "commentedOut")
        if let broadcast = script as? BroadcastScript {
            node.setText(broadcast.broadcastMessage ?? "", forChild: "receivedMessage")
        }
        if let gamepad = script as? WhenGamepadButtonScript {
            node.setText(gamepad.action ?? "", forChild: "action")
        }
        if let raspi = script as? RaspiInterruptScript {
            node.setText(raspi.pin ?? "", forChild: "pin")
            node.setText(raspi.eventValue ?? "", forChild: "eventValue")
        }
        if let bounce = script as? WhenBounceOffScript {
            node.setText(bounce.spriteToBounceOffName ?? "", forChild: "spriteToBounceOffName")
        }
        if let userScript = script as? UserDefinedScript {
            if let id = userScript.userDefinedBrickID {
                node.setText(id.uuidString, forChild: "userDefinedBrickID")
            }
            node.setText(String(userScript.screenRefresh), forChild: "screenRefresh")
            let oldInputs = node[child: "userDefinedBrickInputs"]
            var remainingArchivedInputs = oldInputs?.children ?? []
            func mergeScriptInputPreservingUnknown(_ old: CatrobatXMLNode,
                                                   with new: CatrobatXMLNode) -> CatrobatXMLNode {
                let merged = old.deepCopy()
                merged.text = new.text
                for (key, value) in new.attributes { merged.attributes[key] = value }
                for child in new.children {
                    if let previous = merged[child: child.name] {
                        merged.setChild(mergeScriptInputPreservingUnknown(previous, with: child))
                    } else {
                        merged.setChild(child.deepCopy())
                    }
                }
                return merged
            }
            let knownInputs = userScript.userDefinedBrickInputs.compactMap { value -> CatrobatXMLNode? in
                guard let fresh = encodeScriptInput(value) else { return nil }
                guard let matchIndex = remainingArchivedInputs.firstIndex(where: {
                    Self.sameScriptInputIdentity($0, fresh)
                }) else { return fresh }
                let archived = remainingArchivedInputs.remove(at: matchIndex)
                // Update known values recursively while retaining unmodeled XStream
                // fields at every level of the input object.
                return mergeScriptInputPreservingUnknown(archived, with: fresh)
            }
            // Preserve only genuinely unrecognized extension nodes. A known input
            // that no longer exists in the edited script was deleted and must not be
            // resurrected from the archived XML on the next import.
            let knownInputNodeNames: Set<String> = ["userVariable", "userList", "userDefinedBrickInput"]
            let unknownInputs = remainingArchivedInputs
                .filter { !knownInputNodeNames.contains($0.name) }
                .map { $0.deepCopy() }
            let inputsNode = oldInputs?.deepCopy()
                ?? CatrobatXMLNode(name: "userDefinedBrickInputs")
            inputsNode.children = knownInputs + unknownInputs
            node.setChild(inputsNode)
        }
        if let nfc = script as? WhenNfcScript {
            node.setText(String(nfc.matchAll), forChild: "matchAll")
            if let tag = nfc.nfcTag {
                let tagNode = node[child: "nfcTag"]?.deepCopy() ?? CatrobatXMLNode(name: "nfcTag")
                if let sprite, sprite.nfcTagList.contains(where: { $0 === tag }) {
                    updateArchivedNfcTagReference(tagNode, selectedTag: tag, in: sprite)
                } else {
                    tagNode.attributes.removeValue(forKey: "reference")
                    tagNode.setText(tag.name, forChild: "name")
                    tagNode.setText(tag.nfcTagUid, forChild: "uid")
                }
                node.setChild(tagNode)
            } else {
                node.removeChildren(named: "nfcTag")
            }
        }
        if let background = script as? WhenBackgroundChangesScript {
            if let look = background.look {
                let archivedLook = node[child: "look"]?.deepCopy() ?? CatrobatXMLNode(name: "look")
                if let sprite, sprite.lookList.contains(where: { $0 === look }) {
                    updateArchivedLookReference(archivedLook, selectedLook: look, in: sprite)
                } else {
                    archivedLook.attributes.removeValue(forKey: "reference")
                    archivedLook.attributes["name"] = look.name
                    if let fileName = look.fileName {
                        archivedLook.attributes["fileName"] = fileName
                    } else {
                        archivedLook.attributes.removeValue(forKey: "fileName")
                    }
                }
                node.setChild(archivedLook)
            } else {
                node.removeChildren(named: "look")
            }
        }
        if let condition = script as? WhenConditionScript {
            node.setChild(encodeFormulaMap(condition.formulaMap,
                                           archived: node[child: "formulaMap"],
                                           elementName: "formulaMap",
                                           preserveUnparsed: true,
                                           decodedFields: condition.decodedArchiveFormulaFields))
        }
        script.catrobatXMLArchive = node
        return node
    }

    public static func encodeBrick(_ brick: Brick, sprite: Sprite? = nil) -> CatrobatXMLNode {
        let archived = brick as? BrickBaseType
        let node = archived?.catrobatXMLArchive?.deepCopy() ?? CatrobatXMLNode(name: "brick")
        let archivedBrickType = (brick as? ArchivedBrick)?.archivedTypeName
        let compatibleBrickType = (brick as? AndroidCompatibleBrick)?.androidTypeName
        node.attributes["type"] = (archivedBrickType?.isEmpty == false
            ? archivedBrickType : nil)
            ?? (compatibleBrickType?.isEmpty == false ? compatibleBrickType : nil)
            ?? String(describing: type(of: brick))
        if let base = archived {
            node.setText(String(base.isCommentedOut), forChild: "commentedOut")
        }
        if let variableBrick = brick as? UserVariableSelectableBrick,
           !(brick is ForItemInUserListBrick) {
            if let variable = variableBrick.userVariable {
                // The serializer resolves this identity marker against the canonical
                // program/object variable table and rewrites the XStream reference.
                let variableNode = node[child: "userVariable"]?.deepCopy()
                    ?? CatrobatXMLNode(name: "userVariable")
                variableNode.attributes["iosSelectedVariableName"] = variable.name
                variableNode.attributes["iosSelectedVariableKey"] = variable.deviceValueKey.uuidString
                variableNode.attributes["iosSelectedVariableInitialIndex"] = String(variable.initialIndex)
                if variableNode.attributes["reference"] == nil && variableNode.children.isEmpty {
                    variableNode.children = [
                        CatrobatXMLNode(name: "name", text: variable.name),
                        CatrobatXMLNode(name: "initialIndex", text: String(variable.initialIndex)),
                        CatrobatXMLNode(name: "deviceValueKey", text: variable.deviceValueKey.uuidString)
                    ]
                }
                node.setChild(variableNode)
            } else {
                node.removeChildren(named: "userVariable")
                node.removeChildren(named: "userVariableName")
                node.removeChildren(named: "variableName")
            }
        }
        if let parameterized = brick as? ParameterizedBrick {
            node.setChild(CatrobatXMLNode(name: "userLists", children: parameterized.userLists.map { list in
                CatrobatXMLNode(name: "userList",
                                attributes: ["iosSelectedListName": list.name,
                                             "iosSelectedListKey": list.deviceListKey.uuidString,
                                             "iosSelectedListInitialIndex": String(list.initialIndex)],
                                children: [
                    CatrobatXMLNode(name: "name", text: list.name),
                    CatrobatXMLNode(name: "initialIndex", text: String(list.initialIndex)),
                    CatrobatXMLNode(name: "deviceListKey", text: list.deviceListKey.uuidString)
                ])
            }))
        }
        if let parameterizedEnd = brick as? ParameterizedEndBrick {
            if let list = parameterizedEnd.userList {
                node.setChild(CatrobatXMLNode(name: "userList",
                                                    attributes: ["iosSelectedListName": list.name,
                                                                 "iosSelectedListKey": list.deviceListKey.uuidString,
                                                                 "iosSelectedListInitialIndex": String(list.initialIndex)],
                                                    children: [
                    CatrobatXMLNode(name: "name", text: list.name),
                    CatrobatXMLNode(name: "initialIndex", text: String(list.initialIndex)),
                    CatrobatXMLNode(name: "deviceListKey", text: list.deviceListKey.uuidString)
                ]))
            } else {
                node.removeChildren(named: "userList")
            }
        }
        // Native list selectors and UserDataBrick selectors must write the
        // current model selection, not merely preserve the XML from import.
        // Otherwise changing a list in the editor silently saves the old XStream
        // reference and the next import selects the wrong list.
        func userListNode(_ list: UserList) -> CatrobatXMLNode {
            CatrobatXMLNode(name: "userList",
                            attributes: ["iosSelectedListName": list.name,
                                         "iosSelectedListKey": list.deviceListKey.uuidString,
                                         "iosSelectedListInitialIndex": String(list.initialIndex)],
                            children: [
                CatrobatXMLNode(name: "name", text: list.name),
                CatrobatXMLNode(name: "initialIndex", text: String(list.initialIndex)),
                CatrobatXMLNode(name: "deviceListKey", text: list.deviceListKey.uuidString)
            ])
        }
        func userVariableNode(_ variable: UserVariable) -> CatrobatXMLNode {
            CatrobatXMLNode(name: "userVariable",
                            attributes: ["iosSelectedVariableName": variable.name,
                                         "iosSelectedVariableKey": variable.deviceValueKey.uuidString,
                                         "iosSelectedVariableInitialIndex": String(variable.initialIndex)],
                            children: [
                CatrobatXMLNode(name: "name", text: variable.name),
                CatrobatXMLNode(name: "initialIndex", text: String(variable.initialIndex)),
                CatrobatXMLNode(name: "deviceValueKey", text: variable.deviceValueKey.uuidString)
            ])
        }
        func setUserDataSelection(category: BrickData, selection: CatrobatXMLNode?) {
            let entry = node.children.first {
                $0.name == "userData" && $0.attributes["category"] == category.rawValue
            } ?? CatrobatXMLNode(name: "userData", attributes: ["category": category.rawValue])
            // XStream's aliases wrap convertAnother(UserList/UserVariable) in
            // <userList> / <userVariable>. Keep unknown archived fields on that
            // aliased object while replacing the fields edited by the iOS model.
            if let selection {
                let merged = entry.children.first?.name == selection.name
                    ? entry.children.first!.deepCopy() : selection.deepCopy()
                for child in selection.children {
                    merged.setChild(child.deepCopy())
                }
                for (key, value) in selection.attributes {
                    merged.attributes[key] = value
                }
                // A changed selection must not retain the previous XStream target.
                merged.attributes.removeValue(forKey: "reference")
                entry.children = [merged]
            } else {
                // The Android converter emits every initialized map key, even
                // when the selected UserData value is nil.
                entry.children = []
            }
            entry.text = ""
            if !node.children.contains(where: { $0 === entry }) {
                node.children.append(entry)
            }
            // A category is a singular UserData map key. Remove duplicate archived
            // entries so an older selection cannot win during the next XStream import.
            var keptCategory = false
            node.children.removeAll { candidate in
                guard candidate.name == "userData",
                      candidate.attributes["category"] == category.rawValue else { return false }
                if !keptCategory {
                    keptCategory = true
                    return false
                }
                return true
            }
        }

        if let itemLoop = brick as? ForItemInUserListBrick {
            node.removeChildren(named: "userVariable")
            node.removeChildren(named: "userVariableName")
            node.removeChildren(named: "variableName")
            setUserDataSelection(category: .forItemInUserlistList,
                                 selection: itemLoop.selectedUserList.map(userListNode))
            setUserDataSelection(category: .forItemInUserlistVariable,
                                 selection: itemLoop.userVariable.map(userVariableNode))
        } else if let selectable = brick as? UserListSelectableBrick {
            if let list = selectable.selectedUserList {
                node.setChild(userListNode(list))
            } else {
                node.removeChildren(named: "userList")
            }
        }

        if let compatible = brick as? AndroidCompatibleBrick {
            for category in [BrickData.assertListsActual, .assertListsExpected] {
                setUserDataSelection(category: category,
                                     selection: compatible.selectedUserDataLists[category].map(userListNode))
            }
        }

        if let userBrick = brick as? UserDefinedBrick {
            let oldData = node[child: "userDefinedBrickDataList"]
            let oldEntries = oldData?.children ?? []
            var usedOldEntries = Set<Int>()

            func archivedInputName(_ entry: CatrobatXMLNode) -> String {
                let input = entry[child: "input"]
                return input?.text.isEmpty == false
                    ? input?.text ?? ""
                    : input?[child: "input"]?.text ?? ""
            }
            func mergePreservingUnknown(_ old: CatrobatXMLNode,
                                        with new: CatrobatXMLNode) -> CatrobatXMLNode {
                let merged = old.deepCopy()
                merged.text = new.text
                for (key, value) in new.attributes { merged.attributes[key] = value }
                for child in new.children {
                    if let previous = merged[child: child.name] {
                        merged.setChild(mergePreservingUnknown(previous, with: child))
                    } else {
                        merged.setChild(child.deepCopy())
                    }
                }
                return merged
            }

            var dataNodes = userBrick.userDefinedBrickDataList.compactMap { item -> CatrobatXMLNode? in
                let fresh: CatrobatXMLNode
                let matches: (CatrobatXMLNode) -> Bool
                if let input = item as? UserDefinedBrickInput {
                    fresh = CatrobatXMLNode(name: "userDefinedBrickInput", children: [
                        CatrobatXMLNode(name: "input", children: [
                            CatrobatXMLNode(name: "input", text: input.inputName.input)
                        ]),
                        CatrobatXMLNode(name: "type", text: "INPUT"),
                        CatrobatXMLNode(name: "initialIndex", text: String(input.initialIndex))
                    ])
                    matches = { $0.name == "userDefinedBrickInput" && archivedInputName($0) == input.inputName.input }
                } else if let label = item as? UserDefinedBrickLabel {
                    fresh = CatrobatXMLNode(name: "userDefinedBrickLabel", children: [
                        CatrobatXMLNode(name: "label", text: label.label),
                        CatrobatXMLNode(name: "type", text: "LABEL")
                    ])
                    matches = { $0.name == "userDefinedBrickLabel" && $0[child: "label"]?.text == label.label }
                } else {
                    // Unknown archived data is preserved from oldEntries below.
                    // Do not invent a synthetic node for an unrecognized model item.
                    return nil
                }

                if let oldIndex = oldEntries.indices.first(where: {
                    !usedOldEntries.contains($0) && matches(oldEntries[$0])
                }) {
                    usedOldEntries.insert(oldIndex)
                    return mergePreservingUnknown(oldEntries[oldIndex], with: fresh)
                }
                return fresh
            }
            let knownNames: Set<String> = ["userDefinedBrickInput", "userDefinedBrickLabel"]
            dataNodes.append(contentsOf: oldEntries.enumerated().compactMap { index, entry in
                !knownNames.contains(entry.name) && !usedOldEntries.contains(index) ? entry.deepCopy() : nil
            })
            let dataListNode = oldData?.deepCopy()
                ?? CatrobatXMLNode(name: "userDefinedBrickDataList")
            dataListNode.children = dataNodes
            node.setChild(dataListNode)
            node.setText(userBrick.userDefinedBrickID.uuidString, forChild: "userDefinedBrickID")
            node.setText(String(userBrick.isCallingBrick), forChild: "callingBrick")
        }
        if let rotationBrick = brick as? SetRotationStyleBrick {
            node.setText(String(rotationBrick.rotationStyle), forChild: "selection")
        }
        if let physicsBrick = brick as? SetPhysicsObjectTypeBrick {
            let value: String
            switch physicsBrick.physicsType {
            case .dynamic: value = "DYNAMIC"
            case .fixed: value = "FIXED"
            case .none: value = "NONE"
            }
            node.setText(value, forChild: "type")
        }
        if let motorBrick = brick as? LegoEv3MotorTurnAngleBrick {
            node.setText(motorBrick.motor.rawValue, forChild: "motor")
        }
        if let broadcastBrick = brick as? BroadcastBrick {
            node.setText(broadcastBrick.broadcastMessage, forChild: "broadcastMessage")
        }
        if let soundBrick = brick as? PlaySoundBrick {
            if let sound = soundBrick.sound {
                let soundNode = node[child: "sound"]?.deepCopy() ?? CatrobatXMLNode(name: "sound")
                if let sprite, sprite.soundList.contains(where: { $0 === sound }) {
                    updateArchivedSoundReference(soundNode, selectedSound: sound, in: sprite)
                } else {
                    soundNode.attributes.removeValue(forKey: "reference")
                    soundNode.attributes["name"] = sound.name
                    if let fileName = sound.fileName {
                        soundNode.attributes["fileName"] = fileName
                    } else {
                        soundNode.attributes.removeValue(forKey: "fileName")
                    }
                }
                node.setChild(soundNode)
            } else {
                node.removeChildren(named: "sound")
            }
        }
        if let formulaBrick = brick as? FormulaBrick {
            node.setChild(encodeFormulaList(formulaBrick, archived: node[child: "formulaList"],
                                            preserveUnparsed: archived?.catrobatXMLArchive != nil))
        }
        if let composite = brick as? CompositeBrick {
            // Android XStream uses type-specific containers. In particular, loops
            // store their body in <loopBricks>, not the iOS model's <nestedBricks>.
            let fallbackPrimary: String
            if brick is RepeatBrick || brick is ForeverBrick || brick is RepeatUntilBrick
                || brick is ForItemInUserListBrick || brick is ForVariableFromToBrick
                || brick is ParameterizedBrick {
                // Counted loops implement CompositeBrick directly rather than
                // inheriting RepeatBrick, but Android still stores their body in
                // <loopBricks>.
                fallbackPrimary = "loopBricks"
            } else if brick is IfLogicBeginBrick || brick is IfThenLogicBeginBrick
                || brick is PhiroIfLogicBeginBrick {
                fallbackPrimary = "ifBranchBricks"
            } else {
                fallbackPrimary = "nestedBricks"
            }
            let legacyPrimary = node[child: "nestedBricks"] != nil ? "nestedBricks" : fallbackPrimary
            let primaryContainer = node[child: fallbackPrimary] != nil
                ? fallbackPrimary : legacyPrimary
            let primaryNode = node[child: primaryContainer]?.deepCopy()
                ?? CatrobatXMLNode(name: primaryContainer)
            let primaryExtensions = primaryNode.children.filter { $0.name != "brick" }
                .map { $0.deepCopy() }
            primaryNode.children = composite.nestedBricks.map { encodeBrick($0, sprite: sprite) }
                + primaryExtensions
            node.setChild(primaryNode)
            // A block must have exactly one primary body container. Leaving an
            // alternate archived container behind lets stale blocks win on import.
            for containerName in ["loopBricks", "ifBranchBricks", "nestedBricks"]
                where containerName != primaryContainer {
                node.removeChildren(named: containerName)
            }
            if composite.hasSecondaryList {
                let fallbackSecondary = (brick is IfLogicBeginBrick || brick is PhiroIfLogicBeginBrick)
                    ? "elseBranchBricks" : "secondaryNestedBricks"
                let legacySecondary = node[child: "secondaryNestedBricks"] != nil
                    ? "secondaryNestedBricks" : fallbackSecondary
                let secondaryContainer = node[child: fallbackSecondary] != nil
                    ? fallbackSecondary : legacySecondary
                let secondaryNode = node[child: secondaryContainer]?.deepCopy()
                    ?? CatrobatXMLNode(name: secondaryContainer)
                let secondaryExtensions = secondaryNode.children.filter { $0.name != "brick" }
                    .map { $0.deepCopy() }
                secondaryNode.children = composite.secondaryNestedBricks.map { encodeBrick($0, sprite: sprite) }
                    + secondaryExtensions
                node.setChild(secondaryNode)
                if secondaryContainer != "secondaryNestedBricks" {
                    node.removeChildren(named: "secondaryNestedBricks")
                }
                if secondaryContainer != "elseBranchBricks" {
                    node.removeChildren(named: "elseBranchBricks")
                }
            } else {
                // If an else/secondary branch was removed in the editor, do not
                // resurrect its archived XML during the next import.
                node.removeChildren(named: "elseBranchBricks")
                node.removeChildren(named: "secondaryNestedBricks")
            }
        }
        archived?.catrobatXMLArchive = node
        return node
    }

    private static func decodeScriptInput(_ node: CatrobatXMLNode) -> Any? {
        switch node.name {
        case "userVariable":
            let value = UserVariable(name: node[child: "name"]?.text ?? node.attributes["name"] ?? node.text)
            value.initialIndex = Int(node[child: "initialIndex"]?.text ?? "") ?? -1
            if let key = UUID(uuidString: node[child: "deviceValueKey"]?.text
                ?? node.attributes["deviceValueKey"] ?? "") {
                value.setDeviceValueKey(key)
            }
            return value
        case "userList":
            let value = UserList(name: node[child: "name"]?.text ?? node.attributes["name"] ?? node.text)
            value.initialIndex = Int(node[child: "initialIndex"]?.text ?? "") ?? -1
            if let key = UUID(uuidString: node[child: "deviceListKey"]?.text
                ?? node.attributes["deviceListKey"] ?? "") {
                value.setDeviceListKey(key)
            }
            return value
        case "userDefinedBrickInput":
            let inputName = node[child: "input"]?.text.isEmpty == false
                ? node[child: "input"]?.text ?? ""
                : node[child: "input"]?[child: "input"]?.text ?? ""
            let value = UserDefinedBrickInput(inputName)
            value.initialIndex = Int(node[child: "initialIndex"]?.text ?? "") ?? -1
            return value
        default:
            return nil
        }
    }

    private static func sameScriptInputIdentity(_ lhs: CatrobatXMLNode,
                                                  _ rhs: CatrobatXMLNode) -> Bool {
        guard lhs.name == rhs.name else { return false }
        switch lhs.name {
        case "userVariable", "userList":
            let keyName = lhs.name == "userVariable" ? "deviceValueKey" : "deviceListKey"
            let leftKey = lhs[child: keyName]?.text ?? lhs.attributes[keyName] ?? ""
            let rightKey = rhs[child: keyName]?.text ?? rhs.attributes[keyName] ?? ""
            if !leftKey.isEmpty && !rightKey.isEmpty {
                return leftKey.caseInsensitiveCompare(rightKey) == .orderedSame
            }
            // Legacy entries without stable keys can still be matched by name.
            // If both keys exist, a same-name but different object is not a match.
            return (lhs[child: "name"]?.text ?? lhs.attributes["name"] ?? lhs.text)
                == (rhs[child: "name"]?.text ?? rhs.attributes["name"] ?? rhs.text)
        case "userDefinedBrickInput":
            let leftName = lhs[child: "input"]?.text.isEmpty == false
                ? lhs[child: "input"]?.text ?? ""
                : lhs[child: "input"]?[child: "input"]?.text ?? ""
            let rightName = rhs[child: "input"]?.text.isEmpty == false
                ? rhs[child: "input"]?.text ?? ""
                : rhs[child: "input"]?[child: "input"]?.text ?? ""
            let leftIndex = lhs[child: "initialIndex"]?.text
            let rightIndex = rhs[child: "initialIndex"]?.text
            return leftName == rightName
                && (leftIndex == nil || rightIndex == nil || leftIndex == rightIndex)
        default:
            return false
        }
    }

    private static func encodeScriptInput(_ value: Any) -> CatrobatXMLNode? {
        if let variable = value as? UserVariable {
            return CatrobatXMLNode(name: "userVariable", attributes: [
                "iosSelectedVariableName": variable.name,
                "iosSelectedVariableKey": variable.deviceValueKey.uuidString,
                "iosSelectedVariableInitialIndex": String(variable.initialIndex)
            ], children: [
                CatrobatXMLNode(name: "name", text: variable.name),
                CatrobatXMLNode(name: "initialIndex", text: String(variable.initialIndex)),
                CatrobatXMLNode(name: "deviceValueKey", text: variable.deviceValueKey.uuidString)
            ])
        }
        if let list = value as? UserList {
            return CatrobatXMLNode(name: "userList", attributes: [
                "iosSelectedListName": list.name,
                "iosSelectedListKey": list.deviceListKey.uuidString,
                "iosSelectedListInitialIndex": String(list.initialIndex)
            ], children: [
                CatrobatXMLNode(name: "name", text: list.name),
                CatrobatXMLNode(name: "initialIndex", text: String(list.initialIndex)),
                CatrobatXMLNode(name: "deviceListKey", text: list.deviceListKey.uuidString)
            ])
        }
        if let input = value as? UserDefinedBrickInput {
            return CatrobatXMLNode(name: "userDefinedBrickInput", children: [
                CatrobatXMLNode(name: "input", children: [
                    CatrobatXMLNode(name: "input", text: input.inputName.input)
                ]),
                CatrobatXMLNode(name: "type", text: "INPUT"),
                CatrobatXMLNode(name: "initialIndex", text: String(input.initialIndex))
            ])
        }
        return nil
    }

    private static func decodeScript(_ node: CatrobatXMLNode, sprite: Sprite?) -> Script {
        let typeName = node.attributes["type"] ?? ""
        let script = makeScript(typeName) ?? ArchivedScript()
        if let archived = script as? ArchivedScript { archived.archivedTypeName = typeName }
        script.catrobatXMLArchive = node
        script.posX = Float((node.attributes["posX"] ?? node[child: "posX"]?.text ?? "0")
            .trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        script.posY = Float((node.attributes["posY"] ?? node[child: "posY"]?.text ?? "0")
            .trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        if let broadcast = script as? BroadcastScript {
            broadcast.broadcastMessage = node[child: "receivedMessage"]?.text
                ?? node[child: "broadcastMessage"]?.text
                ?? node[child: "message"]?.text
                ?? node.attributes["receivedMessage"]
                ?? node.attributes["broadcastMessage"]
                ?? node.attributes["message"]
        }
        if let gamepad = script as? WhenGamepadButtonScript {
            gamepad.action = node[child: "action"]?.text
        }
        if let raspi = script as? RaspiInterruptScript {
            raspi.pin = node[child: "pin"]?.text
            raspi.eventValue = node[child: "eventValue"]?.text
        }
        if let bounce = script as? WhenBounceOffScript {
            bounce.restoreSpriteToBounceOffName(node[child: "spriteToBounceOffName"]?.text)
        }
        if let userScript = script as? UserDefinedScript {
            let id = UUID(uuidString: node[child: "userDefinedBrickID"]?.text ?? "")
            let refresh = node[child: "screenRefresh"]?.text
            userScript.restoreArchiveMetadata(id: id,
                                              screenRefresh: refresh.map { $0 == "true" || $0 == "1" } ?? true)
            if let inputs = node[child: "userDefinedBrickInputs"] {
                userScript.userDefinedBrickInputs = inputs.children.compactMap(decodeScriptInput)
            }
        }
        if let nfcScript = script as? WhenNfcScript {
            if let rawMatchAll = node[child: "matchAll"]?.text {
                nfcScript.matchAll = rawMatchAll == "true" || rawMatchAll == "1"
            }
            if let tagNode = node[child: "nfcTag"] {
                let target = resolveArchivedReference(tagNode, in: sprite?.catrobatXMLArchive) ?? tagNode
                let uid = target[child: "uid"]?.text ?? target[child: "nfcTagUid"]?.text
                    ?? target.attributes["uid"] ?? ""
                nfcScript.nfcTag = (uid.isEmpty ? nil : sprite?.nfcTagList.first { $0.nfcTagUid == uid }) ?? {
                    let tag = NfcTagData()
                    tag.name = target[child: "name"]?.text ?? target.attributes["name"] ?? ""
                    tag.nfcTagUid = uid
                    return tag
                }()
            }
        }
        if let backgroundScript = script as? WhenBackgroundChangesScript,
           let lookNode = node[child: "look"] {
            let target = resolveArchivedReference(lookNode, in: sprite?.catrobatXMLArchive) ?? lookNode
            let fileName = target.attributes["fileName"] ?? target[child: "fileName"]?.text ?? ""
            let name = target.attributes["name"] ?? target[child: "name"]?.text ?? ""
            let looks = sprite?.lookList ?? []
            backgroundScript.look = !fileName.isEmpty
                ? looks.first { $0.fileName?.caseInsensitiveCompare(fileName) == .orderedSame }
                : nil
            if backgroundScript.look == nil, !name.isEmpty {
                let namedLooks = looks.filter { $0.name == name }
                if namedLooks.count == 1 { backgroundScript.look = namedLooks[0] }
            }
        }
        if let condition = script as? WhenConditionScript {
            decodeFormulaMap(node[child: "formulaMap"], into: condition.formulaMap,
                             decodedFields: &condition.decodedArchiveFormulaFields)
        }
        let isCommentedOut = node[child: "commentedOut"]?.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let brickList = node[child: "brickList"] {
            var decodedBricks: [Brick] = []
            for brickNode in brickList.children where brickNode.name == "brick" {
                let brickType = brickNode.attributes["type"] ?? ""
                // Migrate legacy duplicate event-trigger blocks back to their native
                // Script type. Their real trigger already lives in the script header.
                guard !isScriptTriggerBrickType(brickType) else { continue }
                decodedBricks.append(decodeBrick(brickNode, sprite: sprite))
            }
            // Native Catrobat archives already store composite bodies recursively.
            // Rebuilding those as a legacy flat stream would absorb following root
            // blocks into the preceding loop/if. Only legacy marker streams need it.
            script.replaceBrickList(decodedBricks)
            rebuildScriptTreeIfNeeded(script)
        }
        // Do not call Script.setCommentedOut here: that API intentionally propagates
        // the state to every brick for an interactive bulk action. During decoding,
        // each brick's own commentedOut flag must remain independent.
        if let value = isCommentedOut {
            script.commentedOut = value == "true" || value == "1"
        }
        script.catrobatXMLArchive = node
        script.setParents()
        return script
    }

    /// Updates an existing XStream reference to point at the newly selected sound.
    /// Keeping the relative prefix preserves the reference depth for nested bricks.
    public static func updateArchivedSoundReference(_ soundNode: CatrobatXMLNode,
                                                     selectedSound: SoundInfo,
                                                     in sprite: Sprite) {
        let fileName = selectedSound.fileName ?? selectedSound.file.lastPathComponent
        if let index = sprite.soundList.firstIndex(where: { $0 === selectedSound }),
           let reference = soundNode.attributes["reference"],
           let marker = reference.range(of: "soundList/sound", options: .backwards) {
            let prefix = String(reference[..<marker.upperBound])
            // XStream reference nodes must not also carry stale inline object data.
            soundNode.attributes = ["reference": prefix + (index == 0 ? "" : "[\(index + 1)]")]
            soundNode.text = ""
            soundNode.children.removeAll()
        } else {
            // The previous reference may point at a different object shape or
            // another archive version. Fall back to the selected sound inline.
            soundNode.attributes.removeValue(forKey: "reference")
            soundNode.attributes["name"] = selectedSound.name
            soundNode.attributes["fileName"] = fileName
        }
    }

    /// Update a retained XStream reference when a background-change script selects
    /// another look from the owning sprite's canonical lookList.
    public static func updateArchivedLookReference(_ lookNode: CatrobatXMLNode,
                                                   selectedLook: LookData,
                                                   in sprite: Sprite) {
        if let index = sprite.lookList.firstIndex(where: { $0 === selectedLook }),
           let reference = lookNode.attributes["reference"],
           let marker = reference.range(of: "lookList/look", options: .backwards) {
            let prefix = String(reference[..<marker.upperBound])
            lookNode.attributes.removeValue(forKey: "name")
            lookNode.attributes.removeValue(forKey: "fileName")
            lookNode.attributes["reference"] = prefix + (index == 0 ? "" : "[\(index + 1)]")
            lookNode.text = ""
            lookNode.children.removeAll()
        } else {
            lookNode.attributes.removeValue(forKey: "reference")
            lookNode.attributes["name"] = selectedLook.name
            if let fileName = selectedLook.fileName {
                lookNode.attributes["fileName"] = fileName
            } else {
                lookNode.attributes.removeValue(forKey: "fileName")
            }
        }
    }

    /// Keep NFC script selections attached to the canonical tag in nfcTagList.
    public static func updateArchivedNfcTagReference(_ tagNode: CatrobatXMLNode,
                                                     selectedTag: NfcTagData,
                                                     in sprite: Sprite) {
        if let index = sprite.nfcTagList.firstIndex(where: { $0 === selectedTag }),
           let reference = tagNode.attributes["reference"],
           let marker = reference.range(of: "nfcTagList/nfcTag", options: .backwards) {
            let prefix = String(reference[..<marker.upperBound])
            tagNode.attributes["reference"] = prefix + (index == 0 ? "" : "[\(index + 1)]")
            tagNode.text = ""
            tagNode.children.removeAll()
        } else {
            tagNode.attributes.removeValue(forKey: "reference")
            tagNode.setText(selectedTag.name, forChild: "name")
            tagNode.setText(selectedTag.nfcTagUid, forChild: "uid")
        }
    }

    /// Resolves Android/XStream sound references such as
    /// ../../../../../soundList/sound[3] against the owning object's soundList.
    /// XStream uses one-based indices and omits [1] for the first entry.
    public static func resolveArchivedSound(_ soundNode: CatrobatXMLNode?, in sprite: Sprite?) -> SoundInfo? {
        guard let soundNode = soundNode, let sprite = sprite else { return nil }
        let reference = soundNode.attributes["reference"] ?? ""
        if let marker = reference.range(of: "soundList/sound", options: .backwards) {
            let suffix = String(reference[marker.upperBound...])
            let oneBasedIndex: Int
            if suffix.hasPrefix("[") {
                let digits = suffix.dropFirst().prefix { $0.isNumber }
                oneBasedIndex = Int(digits) ?? 0
            } else {
                oneBasedIndex = 1
            }
            if oneBasedIndex > 0, sprite.soundList.indices.contains(oneBasedIndex - 1) {
                return sprite.soundList[oneBasedIndex - 1]
            }
        }
        let name = soundNode.attributes["name"] ?? soundNode[child: "name"]?.text ?? ""
        let rawFileName = soundNode.attributes["fileName"] ?? soundNode[child: "fileName"]?.text ?? ""
        let fileName = rawFileName.isEmpty ? "" : URL(fileURLWithPath: rawFileName).lastPathComponent
        if !fileName.isEmpty,
           let exact = sprite.soundList.first(where: {
               $0.fileName?.caseInsensitiveCompare(fileName) == .orderedSame
           }) {
            return exact
        }
        guard !name.isEmpty else { return nil }
        let named = sprite.soundList.filter {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
        return named.count == 1 ? named[0] : nil
    }

    /// Resolve the Android archive class name without allowing an empty fallback
    /// marker to hide the concrete Swift type.
    private static func brickTypeName(_ brick: Brick) -> String {
        let archived = (brick as? ArchivedBrick)?.archivedTypeName
        if let archived, !archived.isEmpty { return archived }
        let compatible = (brick as? AndroidCompatibleBrick)?.androidTypeName
        if let compatible, !compatible.isEmpty { return compatible }
        return String(describing: type(of: brick))
    }

    /// Migrates projects whose script brickList still contains Android's flat
    /// begin/body/else/end sequence. Already-tree-shaped scripts are left untouched.
    public static func rebuildScriptTreeIfNeeded(_ script: Script) {
        let structuralNames: Set<String> = [
            "IfLogicElseBrick", "ElseBrick", "IfLogicEndBrick",
            "IfThenLogicEndBrick", "LoopEndBrick", "EndBrick"
        ]
        let hasFlatMarkers = script.brickList.contains { brick in
            let name = brickTypeName(brick)
            return structuralNames.contains(name)
        }
        guard hasFlatMarkers else { return }
        script.replaceBrickList(buildBrickTree(from: script.brickList))
        script.setParents()
    }

    /// Rebuilds Android's flat brick stream into the composite tree used by the
    /// runtime/editor. Android's BrickTreeBuilder performs this step after XStream
    /// deserialization; skipping it makes loop bodies and if/else branches appear
    /// as unrelated root-level blocks on iOS.
    private static func buildBrickTree(from flatBricks: [Brick]) -> [Brick] {
        var index = 0

        func typeName(_ brick: Brick) -> String {
            brickTypeName(brick)
        }

        func parse(until terminators: Set<String>) -> ([Brick], String?) {
            var result: [Brick] = []
            while index < flatBricks.count {
                let brick = flatBricks[index]
                let name = typeName(brick)
                if terminators.contains(name) { return (result, name) }

                // Android archives contain both legacy and current marker names.
                // These markers delimit branches/loops and must never become visible
                // root-level executable blocks.
                if ["IfLogicElseBrick", "ElseBrick", "IfLogicEndBrick",
                    "IfThenLogicEndBrick", "LoopEndBrick", "EndBrick"].contains(name) {
                    index += 1
                    continue
                }

                guard let composite = brick as? CompositeBrick else {
                    result.append(brick)
                    index += 1
                    continue
                }

                result.append(brick)
                index += 1

                if composite.hasSecondaryList {
                    let elseMarkers: Set<String> = ["IfLogicElseBrick", "ElseBrick"]
                    let endMarkers: Set<String> = ["IfLogicEndBrick", "IfThenLogicEndBrick", "EndBrick"]
                    let (ifBranch, stop) = parse(until: elseMarkers.union(endMarkers))
                    composite.nestedBricks = ifBranch
                    if let stop, elseMarkers.contains(stop) {
                        index += 1
                        let (elseBranch, end) = parse(until: endMarkers)
                        composite.secondaryNestedBricks = elseBranch
                        if let end, endMarkers.contains(end) { index += 1 }
                    } else if let stop, endMarkers.contains(stop) {
                        index += 1
                    }
                } else {
                    let endMarkers: Set<String> = name == "IfThenLogicBeginBrick"
                        ? ["IfThenLogicEndBrick", "EndBrick"]
                        : ["LoopEndBrick", "EndBrick"]
                    let (body, stop) = parse(until: endMarkers)
                    composite.nestedBricks = body
                    if let stop, endMarkers.contains(stop) { index += 1 }
                }
                for child in composite.nestedBricks + composite.secondaryNestedBricks {
                    child.setParent(brick)
                }
            }
            return (result, nil)
        }

        return parse(until: []).0
    }

    private static func decodeBrick(_ node: CatrobatXMLNode, sprite: Sprite?) -> Brick {
        let typeName = node.attributes["type"] ?? ""
        let brick = makeBrick(typeName) ?? ArchivedBrick()
        if let archived = brick as? ArchivedBrick { archived.archivedTypeName = typeName }
        let base = brick
        base.catrobatXMLArchive = node
        if let value = node[child: "commentedOut"]?.text.trimmingCharacters(in: .whitespacesAndNewlines) {
            base.setCommentedOut(value == "true" || value == "1")
        }
        if let variableBrick = brick as? UserVariableSelectableBrick {
            // Bind only to this sprite during decoding. Project-level and legacy
            // sprite variables may be restored later by the archive serializer;
            // resolve all references once the complete project model exists.
            let variableNode = node[child: "userVariable"]
            let name = variableNode?[child: "name"]?.text
                ?? variableNode?.attributes["name"]
                ?? variableNode?.text
                ?? node[child: "userVariableName"]?.text
                ?? node[child: "variableName"]?.text
                ?? ""
            variableBrick.userVariable = name.isEmpty
                ? nil
                : sprite?.userVariables.first(where: { $0.name == name })
        }
        if let parameterized = brick as? ParameterizedBrick,
           let listNode = node[child: "userLists"] {
            let names = listNode.children.compactMap { child -> String? in
                child[child: "name"]?.text ?? (child.name == "userList" ? child.text : nil)
            }
            let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
            parameterized.userLists = names.compactMap { name in
                sprite?.userLists.first(where: { $0.name == name })
                    ?? projectLists.first(where: { $0.name == name })
            }
        }
        if let parameterizedEnd = brick as? ParameterizedEndBrick,
           let name = node[child: "userList"]?[child: "name"]?.text {
            let projectLists = ProjectManager.shared.currentProject?.userLists ?? []
            parameterizedEnd.userList = sprite?.userLists.first(where: { $0.name == name })
                ?? projectLists.first(where: { $0.name == name })
        }
        if let broadcastBrick = brick as? BroadcastBrick {
            broadcastBrick.broadcastMessage = node[child: "broadcastMessage"]?.text
                ?? node[child: "message"]?.text
                ?? node.attributes["broadcastMessage"]
                ?? node.attributes["message"]
                ?? broadcastBrick.broadcastMessage
         }
        if let soundBrick = brick as? PlaySoundBrick {
            soundBrick.sound = resolveArchivedSound(node[child: "sound"], in: sprite)
        }
        if let userBrick = brick as? UserDefinedBrick {
            var dataList: [UserDefinedBrickData] = []
            if let archivedData = node[child: "userDefinedBrickDataList"] {
                for item in archivedData.children {
                    switch item.name {
                    case "userDefinedBrickInput":
                        let inputName = item[child: "input"]?.text.isEmpty == false
                            ? item[child: "input"]?.text ?? ""
                            : item[child: "input"]?[child: "input"]?.text ?? ""
                        let input = UserDefinedBrickInput(inputName)
                        input.initialIndex = Int(item[child: "initialIndex"]?.text ?? "") ?? -1
                        dataList.append(input)
                    case "userDefinedBrickLabel":
                        dataList.append(UserDefinedBrickLabel(item[child: "label"]?.text ?? ""))
                    default:
                        continue
                    }
                }
            }
            let id = UUID(uuidString: node[child: "userDefinedBrickID"]?.text ?? "")
            let calling = node[child: "callingBrick"]?.text.trimmingCharacters(in: .whitespacesAndNewlines)
            userBrick.restoreArchiveData(dataList, id: id,
                                         callingBrick: calling == "true" || calling == "1")
        }
        if let rotationBrick = brick as? SetRotationStyleBrick {
            let raw = Int(node[child: "selection"]?.text
                ?? node[child: "rotationStyle"]?.text ?? "") ?? Look.rotationStyleAllAround
            rotationBrick.rotationStyle = min(max(raw, Look.rotationStyleLeftRightOnly), Look.rotationStyleNone)
        }
        if let physicsBrick = brick as? SetPhysicsObjectTypeBrick {
            switch (node[child: "type"]?.text ?? node[child: "physicsType"]?.text ?? "NONE")
                .trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
            case "DYNAMIC": physicsBrick.physicsType = .dynamic
            case "FIXED": physicsBrick.physicsType = .fixed
            default: physicsBrick.physicsType = .none
            }
        }
        if let motorBrick = brick as? LegoEv3MotorTurnAngleBrick {
            motorBrick.motor = LegoEv3MotorTurnAngleBrick.Motor(
                rawValue: node[child: "motor"]?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            ) ?? .MOTOR_A
        }
        if let compatibleBrick = brick as? AndroidCompatibleBrick {
            compatibleBrick.registerArchivedFormulaFields(node[child: "formulaList"])
        }
        if let formulaBrick = brick as? FormulaBrick {
            decodeFormulaList(node[child: "formulaList"], into: formulaBrick)
        }
        if let composite = brick as? CompositeBrick {
            // Read Android's native containers first, retaining compatibility with
            // archives previously written by this iOS port.
            let primaryContainer: String
            if brick is RepeatBrick || brick is ForeverBrick || brick is RepeatUntilBrick
                || brick is ForItemInUserListBrick || brick is ForVariableFromToBrick
                || brick is ParameterizedBrick {
                primaryContainer = "loopBricks"
            } else if brick is IfLogicBeginBrick || brick is IfThenLogicBeginBrick
                || brick is PhiroIfLogicBeginBrick {
                primaryContainer = "ifBranchBricks"
            } else {
                primaryContainer = "nestedBricks"
            }
            let primary = node[child: primaryContainer]
                ?? node[child: "nestedBricks"]
                ?? node[child: "loopBricks"]
                ?? node[child: "ifBranchBricks"]
            if let primary {
                composite.nestedBricks = primary.children
                    .filter { $0.name == "brick" }
                    .map { decodeBrick($0, sprite: sprite) }
            }
            let secondaryContainer = (brick is IfLogicBeginBrick || brick is PhiroIfLogicBeginBrick)
                ? "elseBranchBricks" : "secondaryNestedBricks"
            let secondary = node[child: secondaryContainer]
                ?? node[child: "secondaryNestedBricks"]
                ?? node[child: "elseBranchBricks"]
            if let secondary {
                composite.secondaryNestedBricks = secondary.children
                    .filter { $0.name == "brick" }
                    .map { decodeBrick($0, sprite: sprite) }
            }
            for child in composite.nestedBricks + composite.secondaryNestedBricks {
                child.setParent(brick)
            }
        }
        return brick
    }

    /// Resolve an XStream relative reference against the original program tree.
    /// References are paths from the referencing element and use one-based sibling indices.
    public static func resolveArchivedReference(_ node: CatrobatXMLNode?,
                                                in root: CatrobatXMLNode?) -> CatrobatXMLNode? {
        guard let node, let root, let reference = node.attributes["reference"], !reference.isEmpty else {
            return nil
        }
        var parents: [ObjectIdentifier: CatrobatXMLNode] = [:]
        func indexParents(_ current: CatrobatXMLNode) {
            for child in current.children {
                parents[ObjectIdentifier(child)] = current
                indexParents(child)
            }
        }
        indexParents(root)
        var current = node
        for rawPart in reference.split(separator: "/", omittingEmptySubsequences: true) {
            let part = String(rawPart)
            if part == "." { continue }
            if part == ".." {
                guard let parent = parents[ObjectIdentifier(current)] else { return nil }
                current = parent
                continue
            }
            let name: String
            let oneBasedIndex: Int
            if let open = part.firstIndex(of: "["), part.last == "]" {
                name = String(part[..<open])
                let digits = part[part.index(after: open)..<part.index(before: part.endIndex)]
                guard let parsed = Int(digits), parsed > 0 else { return nil }
                oneBasedIndex = parsed
            } else {
                name = part
                oneBasedIndex = 1
            }
            let matches = current.children.filter { $0.name == name }
            guard matches.indices.contains(oneBasedIndex - 1) else { return nil }
            current = matches[oneBasedIndex - 1]
        }
        return current
    }

    private static func archivedUserDataText(_ node: CatrobatXMLNode?,
                                             keys: [String]) -> String? {
        guard let node else { return nil }
        for key in keys {
            if let direct = node[child: key]?.text, !direct.isEmpty { return direct }
            if let nested = node.descendants(named: key).first?.text, !nested.isEmpty { return nested }
            if let attribute = node.attributes[key], !attribute.isEmpty { return attribute }
        }
        return nil
    }

    /// Rebind variable-selecting bricks after every object and project data container
    /// has been decoded. Android XStream often stores the selected variable as a
    /// relative reference to a custom-serialized UserVariable nested under default.
    public static func resolveUserVariableReferences(in project: Project) {
        let root = project.catrobatXMLArchive
        for scene in project.sceneList {
            for sprite in scene.spriteList {
                func resolve(_ brick: Brick) {
                    if let selectable = brick as? UserVariableSelectableBrick,
                       let base = brick as? BrickBaseType,
                       let archived = base.catrobatXMLArchive {
                        let variableNode = archived[child: "userVariable"]
                        let target = resolveArchivedReference(variableNode, in: root) ?? variableNode
                        let name = variableNode?.attributes["iosSelectedVariableName"]
                            ?? archivedUserDataText(target, keys: ["name"]) ?? ""
                        let keyText = variableNode?.attributes["iosSelectedVariableKey"]
                            ?? archivedUserDataText(target, keys: ["deviceValueKey"]) ?? ""
                        let key = UUID(uuidString: keyText)
                        if let key {
                            // A stable key is authoritative. Falling back to a same-name
                            // variable when the key is present can bind the wrong object
                            // after a rename or when project/sprite scopes share a name.
                            selectable.userVariable = sprite.userVariables.first {
                                $0.deviceValueKey == key
                            } ?? project.userVariables.first {
                                $0.deviceValueKey == key
                            } ?? project.multiplayerVariables.first {
                                $0.deviceValueKey == key
                            }
                        } else if !name.isEmpty {
                            selectable.userVariable = sprite.userVariables.first {
                                $0.name == name
                            } ?? project.userVariables.first {
                                $0.name == name
                            } ?? project.multiplayerVariables.first {
                                $0.name == name
                            }
                        }
                    }
                    if let composite = brick as? CompositeBrick {
                        composite.nestedBricks.forEach(resolve)
                        composite.secondaryNestedBricks.forEach(resolve)
                    }
                }
                for script in sprite.scriptList { script.brickList.forEach(resolve) }

                // User-defined receiver inputs can themselves be XStream references
                // to canonical variables. Rebind them after every project/sprite scope
                // has been restored, just like variable-selecting bricks.
                for script in sprite.scriptList {
                    guard let userScript = script as? UserDefinedScript,
                          let archivedInputs = script.catrobatXMLArchive?[child: "userDefinedBrickInputs"] else {
                        continue
                    }
                    let inputNodes = archivedInputs.children.filter {
                        ["userVariable", "userList", "userDefinedBrickInput"].contains($0.name)
                    }
                    for index in userScript.userDefinedBrickInputs.indices
                        where inputNodes.indices.contains(index) {
                        guard inputNodes[index].name == "userVariable",
                              userScript.userDefinedBrickInputs[index] is UserVariable else { continue }
                        let target = resolveArchivedReference(inputNodes[index], in: root) ?? inputNodes[index]
                        let name = archivedUserDataText(target, keys: ["name"]) ?? ""
                        let keyText = archivedUserDataText(target, keys: ["deviceValueKey"]) ?? ""
                        let key = UUID(uuidString: keyText)
                        let canonical: UserVariable?
                        if let key {
                            canonical = sprite.userVariables.first { $0.deviceValueKey == key }
                                ?? project.userVariables.first { $0.deviceValueKey == key }
                                ?? project.multiplayerVariables.first { $0.deviceValueKey == key }
                        } else {
                            canonical = name.isEmpty ? nil : (sprite.userVariables.first { $0.name == name }
                                ?? project.userVariables.first { $0.name == name }
                                ?? project.multiplayerVariables.first { $0.name == name })
                        }
                        if let canonical { userScript.userDefinedBrickInputs[index] = canonical }
                    }
                }
            }
        }
    }

    /// Rewrite iOS selection markers to real XStream object references before saving.
    /// This is necessary when a user changes the variable selected by an imported brick.
    public static func rebindSelectedVariableReferences(in root: CatrobatXMLNode) {
        var parents: [ObjectIdentifier: CatrobatXMLNode] = [:]
        func indexParents(_ current: CatrobatXMLNode) {
            for child in current.children {
                parents[ObjectIdentifier(child)] = current
                indexParents(child)
            }
        }
        indexParents(root)

        func targetValue(_ node: CatrobatXMLNode, _ key: String) -> String? {
            if let direct = node[child: key]?.text, !direct.isEmpty { return direct }
            if let nested = node.descendants(named: key).first?.text, !nested.isEmpty { return nested }
            return node.attributes[key]
        }

        func relativePath(from source: CatrobatXMLNode, to target: CatrobatXMLNode) -> String? {
            var sourceAncestors: [CatrobatXMLNode] = [source]
            while let parent = parents[ObjectIdentifier(sourceAncestors.last!)] {
                sourceAncestors.append(parent)
            }
            var targetAncestors: [CatrobatXMLNode] = [target]
            while let parent = parents[ObjectIdentifier(targetAncestors.last!)] {
                targetAncestors.append(parent)
            }
            guard let common = sourceAncestors.first(where: { candidate in
                targetAncestors.contains(where: { $0 === candidate })
            }) else { return nil }
            let upwardCount = sourceAncestors.firstIndex(where: { $0 === common }) ?? 0
            var parts = Array(repeating: "..", count: upwardCount)
            let downward = Array(targetAncestors.prefix(while: { $0 !== common }).reversed())
            var current = common
            for child in downward {
                let siblings = current.children.filter { $0.name == child.name }
                guard let index = siblings.firstIndex(where: { $0 === child }) else { return nil }
                parts.append(child.name + (index == 0 ? "" : "[\(index + 1)]"))
                current = child
            }
            return parts.joined(separator: "/")
        }

        func canonicalCandidates() -> [CatrobatXMLNode] {
            var result: [CatrobatXMLNode] = []
            for containerName in ["programVariableList", "programMultiplayerVariableList", "userVariables"] {
                for container in root.descendants(named: containerName) {
                    for entry in container.children where entry.name == "userVariable" {
                        let target = resolveArchivedReference(entry, in: root) ?? entry
                        if !result.contains(where: { $0 === target }) { result.append(target) }
                    }
                }
            }
            for node in root.descendants(named: "userVariable") where node.attributes["reference"] == nil && node.attributes["iosSelectedVariableKey"] == nil && node.attributes["iosSelectedVariableName"] == nil {
                if !result.contains(where: { $0 === node }) { result.append(node) }
            }
            return result
        }

        let candidates = canonicalCandidates()
        // Covers ordinary selectors, UserData-backed loop variables, and
        // UserDefinedScript input values: all are marked at serialization time.
        let selectedNodes = root.descendants(named: "userVariable").filter {
            $0.attributes["iosSelectedVariableName"] != nil
        }
        for selectedNode in selectedNodes {
            guard let selectedName = selectedNode.attributes["iosSelectedVariableName"] else { continue }
            let selectedKey = selectedNode.attributes["iosSelectedVariableKey"]
            let target = candidates.first { candidate in
                if let selectedKey, !selectedKey.isEmpty {
                    guard let candidateKey = targetValue(candidate, "deviceValueKey") else { return false }
                    return candidateKey.caseInsensitiveCompare(selectedKey) == .orderedSame
                }
                return targetValue(candidate, "name") == selectedName
            }
            if let target, target !== selectedNode,
               let path = relativePath(from: selectedNode, to: target) {
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableName")
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableKey")
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableInitialIndex")
                selectedNode.attributes["reference"] = path
                selectedNode.text = ""
                selectedNode.children.removeAll()
            } else {
                // If the selected object is no longer present in a canonical
                // project/sprite table, emit its current inline value. Never keep
                // the archived reference to the previously selected variable.
                let initialIndex = selectedNode.attributes["iosSelectedVariableInitialIndex"]
                    ?? selectedNode[child: "initialIndex"]?.text ?? "-1"
                selectedNode.attributes.removeValue(forKey: "reference")
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableName")
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableKey")
                selectedNode.attributes.removeValue(forKey: "iosSelectedVariableInitialIndex")
                selectedNode.setText(selectedName, forChild: "name")
                selectedNode.setText(initialIndex, forChild: "initialIndex")
                if let selectedKey, !selectedKey.isEmpty {
                    selectedNode.setText(selectedKey, forChild: "deviceValueKey")
                }
            }
        }
    }

    /// Replace iOS list-selection markers with XStream object references.
    /// Selected lists must point to the canonical project/sprite UserList instance;
    /// serializing a second inline copy can break identity-sensitive list operations.
    public static func rebindSelectedUserListReferences(in root: CatrobatXMLNode) {
        var parents: [ObjectIdentifier: CatrobatXMLNode] = [:]
        func indexParents(_ current: CatrobatXMLNode) {
            for child in current.children {
                parents[ObjectIdentifier(child)] = current
                indexParents(child)
            }
        }
        indexParents(root)

        func value(_ node: CatrobatXMLNode, _ key: String) -> String? {
            if let direct = node[child: key]?.text, !direct.isEmpty { return direct }
            if let nested = node.descendants(named: key).first?.text, !nested.isEmpty { return nested }
            return node.attributes[key]
        }
        func relativePath(from source: CatrobatXMLNode, to target: CatrobatXMLNode) -> String? {
            var sourceAncestors: [CatrobatXMLNode] = [source]
            while let parent = parents[ObjectIdentifier(sourceAncestors.last!)] {
                sourceAncestors.append(parent)
            }
            var targetAncestors: [CatrobatXMLNode] = [target]
            while let parent = parents[ObjectIdentifier(targetAncestors.last!)] {
                targetAncestors.append(parent)
            }
            guard let common = sourceAncestors.first(where: { candidate in
                targetAncestors.contains(where: { $0 === candidate })
            }) else { return nil }
            let upwardCount = sourceAncestors.firstIndex(where: { $0 === common }) ?? 0
            var parts = Array(repeating: "..", count: upwardCount)
            let downward = Array(targetAncestors.prefix(while: { $0 !== common }).reversed())
            var current = common
            for child in downward {
                let siblings = current.children.filter { $0.name == child.name }
                guard let index = siblings.firstIndex(where: { $0 === child }) else { return nil }
                parts.append(child.name + (index == 0 ? "" : "[\(index + 1)]"))
                current = child
            }
            return parts.joined(separator: "/")
        }

        var candidates: [CatrobatXMLNode] = []
        let containers = root.descendants(named: "programListOfLists")
            + root.descendants(named: "userLists").filter { container in
                guard let parent = parents[ObjectIdentifier(container)] else { return false }
                return parent.name == "object"
            }
        for container in containers {
            for entry in container.children where entry.name == "userList" {
                let target = resolveArchivedReference(entry, in: root) ?? entry
                if !candidates.contains(where: { $0 === target }) { candidates.append(target) }
            }
        }

        for selected in root.descendants(named: "userList") {
            guard let selectedName = selected.attributes["iosSelectedListName"] else { continue }
            let selectedKey = selected.attributes["iosSelectedListKey"]
            let target = candidates.first { candidate in
                if let selectedKey, !selectedKey.isEmpty {
                    guard let candidateKey = value(candidate, "deviceListKey") else { return false }
                    return candidateKey.caseInsensitiveCompare(selectedKey) == .orderedSame
                }
                return value(candidate, "name") == selectedName
            }
            if let target, target !== selected, let path = relativePath(from: selected, to: target) {
                selected.attributes.removeValue(forKey: "iosSelectedListName")
                selected.attributes.removeValue(forKey: "iosSelectedListKey")
                selected.attributes.removeValue(forKey: "iosSelectedListInitialIndex")
                selected.attributes["reference"] = path
                selected.text = ""
                selected.children.removeAll()
            } else {
                // If no canonical project/sprite list exists, write the selected
                // list inline instead of retaining a stale reference to another list.
                let initialIndex = selected.attributes["iosSelectedListInitialIndex"]
                    ?? selected[child: "initialIndex"]?.text ?? "-1"
                selected.attributes.removeValue(forKey: "reference")
                selected.attributes.removeValue(forKey: "iosSelectedListName")
                selected.attributes.removeValue(forKey: "iosSelectedListKey")
                selected.attributes.removeValue(forKey: "iosSelectedListInitialIndex")
                selected.setText(selectedName, forChild: "name")
                selected.setText(initialIndex, forChild: "initialIndex")
                if let selectedKey, !selectedKey.isEmpty {
                    selected.setText(selectedKey, forChild: "deviceListKey")
                }
            }
        }
    }

    /// Rebind every Android list selector after project- and sprite-level lists exist.
    /// UserListBrick stores a singular <userList>; UserDataBrick stores selections as
    /// <userData category="..."><userList reference="..."/></userData>.
    public static func resolveUserListReferences(in project: Project) {
        let root = project.catrobatXMLArchive
        for scene in project.sceneList {
            for sprite in scene.spriteList {
                func resolveList(_ node: CatrobatXMLNode?) -> UserList? {
                    guard let node else { return nil }
                    let target = resolveArchivedReference(node, in: root) ?? node
                    let name = archivedUserDataText(target, keys: ["name"]) ?? ""
                    let key = UUID(uuidString: archivedUserDataText(target, keys: ["deviceListKey"]) ?? "")
                    if let key {
                        return sprite.userLists.first { $0.deviceListKey == key }
                            ?? project.userLists.first { $0.deviceListKey == key }
                    }
                    guard !name.isEmpty else { return nil }
                    return sprite.userLists.first { $0.name == name }
                        ?? project.userLists.first { $0.name == name }
                }

                func resolveVariable(_ node: CatrobatXMLNode?) -> UserVariable? {
                    guard let node else { return nil }
                    let target = resolveArchivedReference(node, in: root) ?? node
                    let name = archivedUserDataText(target, keys: ["name"]) ?? ""
                    let key = UUID(uuidString: archivedUserDataText(target, keys: ["deviceValueKey"]) ?? "")
                    if let key {
                        return sprite.userVariables.first { $0.deviceValueKey == key }
                            ?? project.userVariables.first { $0.deviceValueKey == key }
                            ?? project.multiplayerVariables.first { $0.deviceValueKey == key }
                    }
                    guard !name.isEmpty else { return nil }
                    return sprite.userVariables.first { $0.name == name }
                        ?? project.userVariables.first { $0.name == name }
                        ?? project.multiplayerVariables.first { $0.name == name }
                }

                func resolve(_ brick: Brick) {
                    guard let base = brick as? BrickBaseType,
                          let archived = base.catrobatXMLArchive else {
                        if let composite = brick as? CompositeBrick {
                            composite.nestedBricks.forEach(resolve)
                            composite.secondaryNestedBricks.forEach(resolve)
                        }
                        return
                    }

                    func userDataValue(_ category: BrickData) -> CatrobatXMLNode? {
                        guard let entry = archived.children.first(where: {
                            $0.name == "userData" && $0.attributes["category"] == category.rawValue
                        }) else { return nil }
                        return entry.children.first ?? entry
                    }

                    let selected = resolveList(archived[child: "userList"])
                    if let selectable = brick as? UserListSelectableBrick {
                        selectable.selectedUserList = selected
                    }
                    if let parameterizedEnd = brick as? ParameterizedEndBrick {
                        parameterizedEnd.userList = selected
                    }
                    if let parameterized = brick as? ParameterizedBrick,
                       let listNodes = archived[child: "userLists"] {
                        parameterized.userLists = listNodes.children.compactMap(resolveList)
                    }

                    if let compatible = brick as? AndroidCompatibleBrick {
                        var selectedLists: [BrickData: UserList] = [:]
                        for field in [BrickData.assertListsActual, .assertListsExpected] {
                            if let list = resolveList(userDataValue(field)) {
                                selectedLists[field] = list
                            }
                        }
                        compatible.selectedUserDataLists = selectedLists
                    }

                    if let itemLoop = brick as? ForItemInUserListBrick {
                        itemLoop.selectedUserList = resolveList(userDataValue(.forItemInUserlistList))
                        itemLoop.userVariable = resolveVariable(userDataValue(.forItemInUserlistVariable))
                    }

                    if let composite = brick as? CompositeBrick {
                        composite.nestedBricks.forEach(resolve)
                        composite.secondaryNestedBricks.forEach(resolve)
                    }
                }
                for script in sprite.scriptList { script.brickList.forEach(resolve) }

                // Receiver inputs that reference lists must share the canonical
                // UserList instance so their values and deviceListKey stay intact.
                for script in sprite.scriptList {
                    guard let userScript = script as? UserDefinedScript,
                          let archivedInputs = script.catrobatXMLArchive?[child: "userDefinedBrickInputs"] else {
                        continue
                    }
                    let inputNodes = archivedInputs.children.filter {
                        ["userVariable", "userList", "userDefinedBrickInput"].contains($0.name)
                    }
                    for index in userScript.userDefinedBrickInputs.indices
                        where inputNodes.indices.contains(index) {
                        guard inputNodes[index].name == "userList",
                              userScript.userDefinedBrickInputs[index] is UserList else { continue }
                        let target = resolveArchivedReference(inputNodes[index], in: root) ?? inputNodes[index]
                        let name = archivedUserDataText(target, keys: ["name"]) ?? ""
                        let keyText = archivedUserDataText(target, keys: ["deviceListKey"]) ?? ""
                        let key = UUID(uuidString: keyText)
                        let canonical: UserList?
                        if let key {
                            canonical = sprite.userLists.first { $0.deviceListKey == key }
                                ?? project.userLists.first { $0.deviceListKey == key }
                        } else {
                            canonical = name.isEmpty ? nil : (sprite.userLists.first { $0.name == name }
                                ?? project.userLists.first { $0.name == name })
                        }
                        if let canonical { userScript.userDefinedBrickInputs[index] = canonical }
                    }
                }
            }
        }
    }

    // MARK: - Formula XML

    /// XStreamConcurrentFormulaHashMapConverter writes one <formula> node per field.
    /// Native fields use the "category" attribute; custom brick inputs use "input".
    private static func decodeFormulaList(_ list: CatrobatXMLNode?, into brick: FormulaBrick) {
        decodeFormulaMap(list, into: brick.formulaMap,
                         decodedFields: &brick.decodedArchiveFormulaFields)
    }

    private static func decodeFormulaMap(_ list: CatrobatXMLNode?,
                                         into map: ConcurrentFormulaHashMap,
                                         decodedFields: inout Set<FormulaField>) {
        guard let list = list else { return }
        for formulaNode in list.children where formulaNode.name == "formula" {
            let field: FormulaField
            if let rawField = formulaNode.attributes["category"] {
                if let nativeField = BrickField(rawValue: rawField) {
                    field = nativeField
                } else if let archivedField = map.keys.first(where: {
                    ($0 as? AndroidBrickFormulaField)?.rawValue == rawField
                }) {
                    field = archivedField
                } else {
                    continue
                }
            } else if let inputName = formulaNode.attributes["input"], !inputName.isEmpty {
                field = InputFormulaField(inputName)
            } else {
                continue
            }
            guard map.containsKey(field), let formula = decodeFormula(formulaNode) else { continue }
            map.replace(field, formula)
            decodedFields.insert(field)
        }
    }

    /// A formula node is itself the serialized FormulaElement root (there is no
    /// intermediate <value> or <formulaTree> wrapper in the Catrobat archive).
    private static func decodeFormula(_ node: CatrobatXMLNode) -> Formula? {
        guard let root = decodeFormulaElement(node) else { return nil }
        let formula = Formula(root)
        // Match Android ProjectManager.flattenAllLists(): raw list values used
        // outside list-aware functions must be wrapped in FLATTEN.
        formula.flattenAllLists()
        return formula
    }

    private static func decodeFormulaElement(_ node: CatrobatXMLNode) -> FormulaElement? {
        guard let rawType = node[child: "type"]?.text.trimmingCharacters(in: .whitespacesAndNewlines),
              let type = FormulaElement.ElementType(rawValue: rawType) else { return nil }
        var value = node[child: "value"]?.text
        if type == .sensor, let legacy = value {
            value = Self.compatibleSensorName(legacy)
        }
        let element = FormulaElement(type, value, nil)

        if let leftNode = node[child: "leftChild"], let left = decodeFormulaElement(leftNode) {
            element.setLeftChild(left)
        }
        if let rightNode = node[child: "rightChild"], let right = decodeFormulaElement(rightNode) {
            element.setRightChild(right)
        }
        if let additional = node[child: "additionalChildren"] {
            for child in additional.children {
                if let decoded = decodeFormulaElement(child) {
                    element.addAdditionalChild(decoded)
                }
            }
        }
        return element
    }

    private static func compatibleSensorName(_ value: String) -> String {
        let legacyNames: [String: String] = [
            "LEFT_PINKY_KNUCKLE_X": "LEFT_PINKY_X",
            "LEFT_PINKY_KNUCKLE_Y": "LEFT_PINKY_Y",
            "RIGHT_PINKY_KNUCKLE_X": "RIGHT_PINKY_X",
            "RIGHT_PINKY_KNUCKLE_Y": "RIGHT_PINKY_Y",
            "LEFT_INDEX_KNUCKLE_X": "LEFT_INDEX_X",
            "LEFT_INDEX_KNUCKLE_Y": "LEFT_INDEX_Y",
            "RIGHT_INDEX_KNUCKLE_X": "RIGHT_INDEX_X",
            "RIGHT_INDEX_KNUCKLE_Y": "RIGHT_INDEX_Y",
            "LEFT_THUMB_KNUCKLE_X": "LEFT_THUMB_X",
            "LEFT_THUMB_KNUCKLE_Y": "LEFT_THUMB_Y",
            "RIGHT_THUMB_KNUCKLE_X": "RIGHT_THUMB_X",
            "RIGHT_THUMB_KNUCKLE_Y": "RIGHT_THUMB_Y",
            "FACE_X_POSITION": "FACE_X",
            "FACE_Y_POSITION": "FACE_Y",
            "SECOND_FACE_X_POSITION": "SECOND_FACE_X",
            "SECOND_FACE_Y_POSITION": "SECOND_FACE_Y"
        ]
        return legacyNames[value] ?? value
    }

    private static func encodeFormulaList(_ brick: FormulaBrick,
                                          archived: CatrobatXMLNode?,
                                          preserveUnparsed: Bool) -> CatrobatXMLNode {
        return encodeFormulaMap(brick.formulaMap, archived: archived,
                                elementName: "formulaList",
                                preserveUnparsed: preserveUnparsed,
                                decodedFields: brick.decodedArchiveFormulaFields)
    }

    private static func encodeFormulaMap(_ map: ConcurrentFormulaHashMap,
                                         archived: CatrobatXMLNode?,
                                         elementName: String,
                                         preserveUnparsed: Bool,
                                         decodedFields: Set<FormulaField>) -> CatrobatXMLNode {
        let list = archived?.deepCopy() ?? CatrobatXMLNode(name: elementName)
        for key in map.keys {
            guard let formula = map.get(key) else { continue }
            let attributeName: String
            let attributeValue: String
            if let field = key as? BrickField {
                attributeName = "category"
                attributeValue = field.rawValue
            } else if let input = key as? InputFormulaField {
                attributeName = "input"
                attributeValue = input.input
            } else if let archivedField = key as? AndroidBrickFormulaField {
                attributeName = "category"
                attributeValue = archivedField.rawValue
            } else {
                continue
            }
            let matchingFormula = list.children.first {
                $0.name == "formula" && $0.attributes[attributeName] == attributeValue
            }
            if preserveUnparsed && matchingFormula != nil && !decodedFields.contains(key) {
                continue
            }
            let formulaNode = matchingFormula ?? CatrobatXMLNode(
                name: "formula", attributes: [attributeName: attributeValue]
            )
            let encodedRoot = encodeFormulaElement(formula.getFormulaTree())
            mergeFormulaElementChildren(encodedRoot.children, into: formulaNode)
            formulaNode.text = encodedRoot.text
            if matchingFormula == nil { list.children.append(formulaNode) }
        }

        // XStream expects one formula entry per map key. Older exports and
        // interrupted edits can leave duplicate <formula category/input> nodes;
        // keep the first (which is the one updated above) and discard stale copies.
        var seenFormulaKeys = Set<String>()
        list.children = list.children.filter { child in
            guard child.name == "formula" else { return true }
            let key: String
            if let category = child.attributes["category"], !category.isEmpty {
                key = "category:\(category)"
            } else if let input = child.attributes["input"], !input.isEmpty {
                key = "input:\(input)"
            } else {
                // Preserve malformed/unknown formula entries losslessly.
                return true
            }
            return seenFormulaKeys.insert(key).inserted
        }
        return list
    }

    /// Whether an archived FormulaElement uses a type understood by this build.
    /// Unknown types must remain opaque so a newer Android block can survive an iOS save.
    private static func isKnownFormulaElementNode(_ node: CatrobatXMLNode) -> Bool {
        guard let rawType = node[child: "type"]?.text
            .trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return FormulaElement.ElementType(rawValue: rawType) != nil
    }

    /// Update known FormulaElement fields without discarding fields introduced by
    /// newer Catrobat versions. Unknown children survive at every tree depth.
    private static func mergeFormulaElementChildren(_ encodedChildren: [CatrobatXMLNode],
                                                    into archived: CatrobatXMLNode) {
        let knownNames: Set<String> = ["type", "value", "leftChild", "rightChild", "additionalChildren"]
        let oldChildren = archived.children
        let merged = encodedChildren.map { encoded in
            let old = oldChildren.first { $0.name == encoded.name }
            return mergeFormulaElementNode(encoded, archived: old)
        }

        // decodeFormulaElement intentionally returns nil for future element types.
        // If a known parent is edited, those opaque operands still must not vanish.
        var opaqueOperands: [CatrobatXMLNode] = []
        for old in oldChildren where !encodedChildren.contains(where: { $0.name == old.name }) {
            if old.name == "leftChild" || old.name == "rightChild" {
                if !isKnownFormulaElementNode(old) { opaqueOperands.append(old.deepCopy()) }
            } else if old.name == "additionalChildren" {
                let preserved = old.deepCopy()
                preserved.children = preserved.children.filter {
                    $0.name != "FormulaElement" || !isKnownFormulaElementNode($0)
                }
                if !preserved.children.isEmpty { opaqueOperands.append(preserved) }
            }
        }
        let unknown = oldChildren.filter { !knownNames.contains($0.name) }.map { $0.deepCopy() }
        archived.children = merged + opaqueOperands + unknown
    }

    private static func mergeFormulaElementNode(_ encoded: CatrobatXMLNode,
                                                archived: CatrobatXMLNode?) -> CatrobatXMLNode {
        let result = archived?.deepCopy() ?? CatrobatXMLNode(name: encoded.name)
        result.name = encoded.name
        result.text = encoded.text

        if encoded.name == "additionalChildren" {
            let oldChildren = result.children
            let oldFormulaChildren = oldChildren.filter { $0.name == "FormulaElement" }
            let formulaChildren = encoded.children.enumerated().map { index, child in
                let old = oldFormulaChildren.indices.contains(index) ? oldFormulaChildren[index] : nil
                // Do not merge extension fields from a different/future element type
                // into a newly edited argument merely because it occupies the same slot.
                let matchingOld = old.flatMap {
                    $0[child: "type"]?.text == child[child: "type"]?.text ? $0 : nil
                }
                return mergeFormulaElementNode(child, archived: matchingOld)
            }
            // Known old arguments removed by an edit are stale; future/unknown
            // FormulaElement types and non-formula extension nodes remain lossless.
            let unknownChildren = oldChildren.filter {
                $0.name != "FormulaElement" || !isKnownFormulaElementNode($0)
            }.map { $0.deepCopy() }
            result.children = formulaChildren + unknownChildren
            return result
        }

        let knownNames: Set<String> = ["type", "value", "leftChild", "rightChild", "additionalChildren"]
        let oldChildren = result.children
        let merged = encoded.children.map { child in
            let old = oldChildren.first { $0.name == child.name }
            return mergeFormulaElementNode(child, archived: old)
        }
        let unknown = oldChildren.filter { !knownNames.contains($0.name) }.map { $0.deepCopy() }
        result.children = merged + unknown
        return result
    }

    private static func encodeFormulaElement(_ element: FormulaElement,
                                             name: String = "FormulaElement") -> CatrobatXMLNode {
        var children = [
            CatrobatXMLNode(name: "type", text: element.elementType.rawValue),
            CatrobatXMLNode(name: "value", text: element.rawValue ?? "")
        ]
        if let left = element.leftChild {
            children.append(encodeFormulaElement(left, name: "leftChild"))
        }
        if let right = element.rightChild {
            children.append(encodeFormulaElement(right, name: "rightChild"))
        }
        if !element.additionalChildren.isEmpty {
            children.append(CatrobatXMLNode(name: "additionalChildren", children:
                element.additionalChildren.compactMap { $0 }.map { encodeFormulaElement($0) }))
        }
        return CatrobatXMLNode(name: name, children: children)
    }

    private static let scriptTriggerBrickTypeNames: Set<String> = [
        "BroadcastReceiverBrick",
        "WhenBrick",
        "WhenConditionBrick",
        "WhenBackgroundChangesBrick",
        "WhenStartedBrick",
        "WhenClonedBrick",
        "EmptyEventBrick",
        "WhenNfcBrick",
        "WhenGamepadButtonBrick",
        "WhenRaspiPinChangedBrick",
        "WhenTouchDownBrick",
        "WhenBounceOffBrick",
        "UserDefinedReceiverBrick"
    ]

    private static func isScriptTriggerBrickType(_ name: String) -> Bool {
        scriptTriggerBrickTypeNames.contains(name)
    }

    private static func isScriptTriggerBrick(_ brick: Brick) -> Bool {
        let typeName = brickTypeName(brick)
        return isScriptTriggerBrickType(typeName)
    }

    private static func makeScript(_ name: String) -> Script? {
        switch name {
        case "StartScript": return StartScript()
        case "WhenScript": return WhenScript()
        case "WhenConditionScript": return WhenConditionScript()
        case "WhenClonedScript": return WhenClonedScript()
        case "WhenTouchDownScript": return WhenTouchDownScript()
        case "WhenBackgroundChangesScript": return WhenBackgroundChangesScript()
        case "WhenBounceOffScript": return WhenBounceOffScript()
        case "WhenNfcScript": return WhenNfcScript()
        case "WhenGamepadButtonScript": return WhenGamepadButtonScript()
        case "BroadcastScript": return BroadcastScript()
        case "RaspiInterruptScript": return RaspiInterruptScript()
        case "UserDefinedScript": return UserDefinedScript()
        case "EmptyScript": return EmptyScript()
        default: return nil
        }
    }

    /// Known Swift brick implementations are instantiated as their real model classes.
    /// All other aliases are retained as ArchivedBrick instead of being discarded.
    private static func makeBrick(_ name: String) -> BrickBaseType? {
        switch name {
        case "MoveNStepsBrick": return MoveNStepsBrick()
        case "GlideToBrick": return GlideToBrick()
        case "PlaceAtBrick": return PlaceAtBrick()
        case "GoNStepsBackBrick": return GoNStepsBackBrick()
        case "TurnLeftBrick": return TurnLeftBrick()
        case "TurnRightBrick": return TurnRightBrick()
        case "SetXBrick": return SetXBrick()
        case "SetYBrick": return SetYBrick()
        case "ChangeXByNBrick": return ChangeXByNBrick()
        case "ChangeYByNBrick": return ChangeYByNBrick()
        case "SetSizeToBrick": return SetSizeToBrick()
        case "ChangeSizeByNBrick": return ChangeSizeByNBrick()
        case "SetRotationStyleBrick": return SetRotationStyleBrick()
        case "SetPhysicsObjectTypeBrick": return SetPhysicsObjectTypeBrick()
        case "SetVariableBrick": return SetVariableBrick()
        case "ChangeVariableBrick": return ChangeVariableBrick()
        case "ReadVariableFromDeviceBrick": return ReadVariableFromDeviceBrick()
        case "WriteVariableOnDeviceBrick": return WriteVariableOnDeviceBrick()
        case "SetLookByIndexBrick": return SetLookByIndexBrick()
        case "WaitBrick": return WaitBrick()
        case "LoopEndBrick": return LoopEndBrick()
        case "LoopEndlessBrick": return LoopEndlessBrick()
        case "ElseBrick": return ElseBrick()
        case "EndBrick": return EndBrick()
        case "NoteBrick": return NoteBrick()
        case "BroadcastReceiverBrick": return BroadcastReceiverBrick()
        case "BroadcastBrick": return BroadcastBrick()
        case "BroadcastWaitBrick": return BroadcastWaitBrick()
        case "UserDefinedBrick": return UserDefinedBrick()
        case "UserDefinedReceiverBrick": return UserDefinedReceiverBrick()
        case "WhenBrick": return WhenBrick()
        case "WhenConditionBrick": return WhenConditionBrick()
        case "WhenBackgroundChangesBrick": return WhenBackgroundChangesBrick()
        case "WhenStartedBrick": return WhenStartedBrick()
        case "WhenClonedBrick": return WhenClonedBrick()
        case "EmptyEventBrick": return EmptyEventBrick()
        case "WhenNfcBrick": return WhenNfcBrick()
        case "WhenGamepadButtonBrick": return WhenGamepadButtonBrick()
        case "WhenRaspiPinChangedBrick": return WhenRaspiPinChangedBrick()
        case "WhenTouchDownBrick": return WhenTouchDownBrick()
        case "WhenBounceOffBrick": return WhenBounceOffBrick()
        case "RaspiSendDigitalValueBrick": return RaspiSendDigitalValueBrick()
        case "RaspiIfLogicBeginBrick": return RaspiIfLogicBeginBrick()
        case "RaspiPwmBrick": return RaspiPwmBrick()
        case "AssertEqualsBrick": return AssertEqualsBrick()
        case "DroneFlipBrick": return DroneFlipBrick()
        case "JumpingSumoJumpHighBrick": return JumpingSumoJumpHighBrick()
        case "JumpingSumoJumpLongBrick": return JumpingSumoJumpLongBrick()
        case "JumpingSumoMoveBackwardBrick": return JumpingSumoMoveBackwardBrick()
        case "JumpingSumoMoveForwardBrick": return JumpingSumoMoveForwardBrick()
        case "JumpingSumoNoSoundBrick": return JumpingSumoNoSoundBrick()
        case "JumpingSumoRotateLeftBrick": return JumpingSumoRotateLeftBrick()
        case "JumpingSumoRotateRightBrick": return JumpingSumoRotateRightBrick()
        case "JumpingSumoTakingPictureBrick": return JumpingSumoTakingPictureBrick()
        case "JumpingSumoTurnBrick": return JumpingSumoTurnBrick()
        case "StitchBrick": return StitchBrick()
        case "RunningStitchBrick": return RunningStitchBrick()
        case "StopRunningStitchBrick": return StopRunningStitchBrick()
        case "ZigZagStitchBrick": return ZigZagStitchBrick()
        case "TripleStitchBrick": return TripleStitchBrick()
        case "SewUpBrick": return SewUpBrick()
        case "LegoNxtPlayToneBrick": return LegoNxtPlayToneBrick()
        case "LegoEv3PlayToneBrick": return LegoEv3PlayToneBrick()
        case "LegoEv3MotorTurnAngleBrick": return LegoEv3MotorTurnAngleBrick()
        case "ArduinoSendDigitalValueBrick": return ArduinoSendDigitalValueBrick()
        case "DroneMoveForwardBrick": return DroneMoveForwardBrick()
        case "DroneMoveBackwardBrick": return DroneMoveBackwardBrick()
        case "DroneMoveUpBrick": return DroneMoveUpBrick()
        case "DroneMoveDownBrick": return DroneMoveDownBrick()
        case "DroneMoveLeftBrick": return DroneMoveLeftBrick()
        case "DroneMoveRightBrick": return DroneMoveRightBrick()
        case "DroneTurnLeftBrick": return DroneTurnLeftBrick()
        case "DroneTurnRightBrick": return DroneTurnRightBrick()
        case "DroneTakeOffLandBrick": return DroneTakeOffLandBrick()
        case "DroneSwitchCameraBrick": return DroneSwitchCameraBrick()
        case "DroneEmergencyBrick": return DroneEmergencyBrick()
        case "DronePlayLedAnimationBrick": return DronePlayLedAnimationBrick()
        case "PhiroIfLogicBeginBrick": return PhiroIfLogicBeginBrick()
        case "RepeatBrick": return RepeatBrick()
        case "RepeatUntilBrick": return RepeatUntilBrick()
        case "ReplaceItemInUserListBrick": return ReplaceItemInUserListBrick()
        case "ForeverBrick": return ForeverBrick()
        case "IfLogicBeginBrick": return IfLogicBeginBrick()
        case "IfThenLogicBeginBrick": return IfThenLogicBeginBrick()
        case "IfLogicElseBrick": return IfLogicElseBrick()
        case "IfLogicEndBrick": return IfLogicEndBrick()
        case "IfThenLogicEndBrick": return IfThenLogicEndBrick()
        case "ShowBrick": return ShowBrick()
        case "HideBrick": return HideBrick()
        case "ComeToFrontBrick": return ComeToFrontBrick()
        case "ClearBackgroundBrick": return ClearBackgroundBrick()
        case "PenDownBrick": return PenDownBrick()
        case "PenUpBrick": return PenUpBrick()
        case "SetPenSizeBrick": return SetPenSizeBrick()
        case "SetBrightnessBrick": return SetBrightnessBrick()
        case "SetTextBrick": return SetTextBrick()
        case "WaitUntilBrick": return WaitUntilBrick()
        case "WaitTillIdleBrick": return WaitTillIdleBrick()
        case "PauseForBeatsBrick": return PauseForBeatsBrick()
        case "ReportBrick": return ReportBrick()
        case "SetBounceBrick": return SetBounceBrick()
        case "SetFrictionBrick": return SetFrictionBrick()
        case "SetMassBrick": return SetMassBrick()
        case "SetTempoBrick": return SetTempoBrick()
        case "ChangeTempoByNBrick": return ChangeTempoByNBrick()
        case "ResetTimerBrick": return ResetTimerBrick()
        case "StopAllSoundsBrick": return StopAllSoundsBrick()
        case "PlaySoundBrick": return PlaySoundBrick()
        case "SpeakBrick": return SpeakBrick()
        case "SpeakAndWaitBrick": return SpeakAndWaitBrick()
        case "ThinkBubbleBrick": return ThinkBubbleBrick()
        case "ThinkForBubbleBrick": return ThinkForBubbleBrick()
        case "SetVolumeToBrick": return SetVolumeToBrick()
        case "ChangeVolumeByNBrick": return ChangeVolumeByNBrick()

        case "ChangeBrightnessByNBrick": return ChangeBrightnessByNBrick()
        case "SetTransparencyBrick": return SetTransparencyBrick()
        case "ChangeTransparencyByNBrick": return ChangeTransparencyByNBrick()
        case "SetColorBrick": return SetColorBrick()
        case "ChangeColorByNBrick": return ChangeColorByNBrick()
        case "PointInDirectionBrick": return PointInDirectionBrick()
        case "TurnLeftSpeedBrick": return TurnLeftSpeedBrick()
        case "TurnRightSpeedBrick": return TurnRightSpeedBrick()
        case "IfOnEdgeBounceBrick": return IfOnEdgeBounceBrick()
        case "InsertItemIntoUserListBrick": return InsertItemIntoUserListBrick()
        case "StampBrick": return StampBrick()
        case "DeleteThisCloneBrick": return DeleteThisCloneBrick()
        case "ClearGraphicEffectBrick": return ClearGraphicEffectBrick()
        case "ClearUserListBrick": return ClearUserListBrick()
        case "ExitStageBrick": return ExitStageBrick()
        case "FinishStageBrick": return FinishStageBrick()
        case "VibrationBrick": return VibrationBrick()
        case "ArduinoSendPWMValueBrick": return ArduinoSendPWMValueBrick()
        case "ArcBrick": return ArcBrick()
        case "AskBrick": return AskBrick()
        case "AskSpeechBrick": return AskSpeechBrick()
        case "AddItemToUserListBrick": return AddItemToUserListBrick()
        case "AssertUserListsBrick": return AssertUserListsBrick()
        case "BackgroundRequestBrick": return BackgroundRequestBrick()
        case "CameraBrick": return CameraBrick()
        case "ChooseCameraBrick": return ChooseCameraBrick()
        case "CloneBrick": return CloneBrick()
        case "CopyLookBrick": return CopyLookBrick()
        case "DeleteLookBrick": return DeleteLookBrick()
        case "DeleteItemOfUserListBrick": return DeleteItemOfUserListBrick()
        case "EditLookBrick": return EditLookBrick()
        case "FadeParticleEffectBrick": return FadeParticleEffectBrick()
        case "FlashBrick": return FlashBrick()
        case "ForItemInUserListBrick": return ForItemInUserListBrick()
        case "ForVariableFromToBrick": return ForVariableFromToBrick()
        case "GoToBrick": return GoToBrick()
        case "GoThroughBrick": return GoThroughBrick()
        case "HideTextBrick": return HideTextBrick()
        case "JumpingSumoAnimationsBrick": return JumpingSumoAnimationsBrick()
        case "JumpingSumoSoundBrick": return JumpingSumoSoundBrick()
        case "LegoEv3MotorMoveBrick": return LegoEv3MotorMoveBrick()
        case "LegoEv3MotorStopBrick": return LegoEv3MotorStopBrick()
        case "LegoEv3SetLedBrick": return LegoEv3SetLedBrick()
        case "LegoNxtMotorMoveBrick": return LegoNxtMotorMoveBrick()
        case "LegoNxtMotorStopBrick": return LegoNxtMotorStopBrick()
        case "LegoNxtMotorTurnAngleBrick": return LegoNxtMotorTurnAngleBrick()
        case "LookRequestBrick": return LookRequestBrick()
        case "NextLookBrick": return NextLookBrick()
        case "OpenUrlBrick": return OpenUrlBrick()
        case "PaintNewLookBrick": return PaintNewLookBrick()
        case "ParameterizedBrick": return ParameterizedBrick()
        case "ParameterizedEndBrick": return ParameterizedEndBrick()
        case "ParticleEffectAdditivityBrick": return ParticleEffectAdditivityBrick()
        case "PhiroMotorMoveBackwardBrick": return PhiroMotorMoveBackwardBrick()
        case "PhiroMotorMoveForwardBrick": return PhiroMotorMoveForwardBrick()
        case "PhiroMotorStopBrick": return PhiroMotorStopBrick()
        case "PhiroPlayToneBrick": return PhiroPlayToneBrick()
        case "PhiroRGBLightBrick": return PhiroRGBLightBrick()
        case "PlayDrumForBeatsBrick": return PlayDrumForBeatsBrick()
        case "PlayNoteForBeatsBrick": return PlayNoteForBeatsBrick()
        case "PlaySoundAndWaitBrick": return PlaySoundAndWaitBrick()
        case "PlaySoundAtBrick": return PlaySoundAtBrick()
        case "PointToBrick": return PointToBrick()
        case "PreviousLookBrick": return PreviousLookBrick()
        case "ReadVariableFromFileBrick": return ReadVariableFromFileBrick()
        case "ReadListFromDeviceBrick": return ReadListFromDeviceBrick()
        case "SaveLaserBrick": return SaveLaserBrick()
        case "SavePlotBrick": return SavePlotBrick()
        case "ShareLaserBrick": return ShareLaserBrick()
        case "SharePlotBrick": return SharePlotBrick()
        case "SayBubbleBrick": return SayBubbleBrick()
        case "SayForBubbleBrick": return SayForBubbleBrick()
        case "SceneStartBrick": return SceneStartBrick()
        case "SceneTransitionBrick": return SceneTransitionBrick()
        case "SetBackgroundAndWaitBrick": return SetBackgroundAndWaitBrick()
        case "SetBackgroundBrick": return SetBackgroundBrick()
        case "SetBackgroundByIndexAndWaitBrick": return SetBackgroundByIndexAndWaitBrick()
        case "SetBackgroundByIndexBrick": return SetBackgroundByIndexBrick()
        case "SetCameraFocusPointBrick": return SetCameraFocusPointBrick()
        case "SetGravityBrick": return SetGravityBrick()
        case "SetInstrumentBrick": return SetInstrumentBrick()
        case "SetListeningLanguageBrick": return SetListeningLanguageBrick()
        case "SetLookBrick": return SetLookBrick()
        case "SetNfcTagBrick": return SetNfcTagBrick()
        case "SetParticleColorBrick": return SetParticleColorBrick()
        case "SetPenColorBrick": return SetPenColorBrick()
        case "SetThreadColorBrick": return SetThreadColorBrick()
        case "SetVelocityBrick": return SetVelocityBrick()
        case "ShowTextBrick": return ShowTextBrick()
        case "ShowTextColorSizeAlignmentBrick": return ShowTextColorSizeAlignmentBrick()
        case "StartCutBrick": return StartCutBrick()
        case "StartEngraveBrick": return StartEngraveBrick()
        case "StartListeningBrick": return StartListeningBrick()
        case "StartPlotBrick": return StartPlotBrick()
        case "StopCutBrick": return StopCutBrick()
        case "StopEngraveBrick": return StopEngraveBrick()
        case "StopPlotBrick": return StopPlotBrick()
        case "StopScriptBrick": return StopScriptBrick()
        case "StopSoundBrick": return StopSoundBrick()
        case "StoreCSVIntoUserListBrick": return StoreCSVIntoUserListBrick()
        case "TapAtBrick": return TapAtBrick()
        case "TapForBrick": return TapForBrick()
        case "TouchAndSlideBrick": return TouchAndSlideBrick()
        case "WebRequestBrick": return WebRequestBrick()
        case "WriteEmbroideryToFileBrick": return WriteEmbroideryToFileBrick()
        case "WriteListOnDeviceBrick": return WriteListOnDeviceBrick()
        case "WriteVariableToFileBrick": return WriteVariableToFileBrick()
        default: return nil
        }
    }
}
