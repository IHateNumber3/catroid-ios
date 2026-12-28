import Foundation

/// Native Catrobat project serializer.
///
/// It builds the editable scene/object/script model while retaining the original
/// XML nodes at program, scene and object level. Unknown fields therefore survive
/// import/export even when this iOS build does not yet have a Swift model for them.
public final class CatrobatProjectArchiveSerializer: ProjectSerializing {

    public init() {}

    public func loadProject(_ projectDir: URL) throws -> Project {
        let xmlURL = projectDir.appendingPathComponent("code.xml")
        let data = try Data(contentsOf: xmlURL)
        let root = try CatrobatScriptArchiveCodec.parse(data)
        guard root.name == "program" else {
            throw ProjectError.loading("Unsupported Catrobat root element: \(root.name)")
        }

        let project = Project()
        project.directory = projectDir
        project.catrobatXMLArchive = root
        project.setXmlHeader(decodeHeader(root[child: "header"]))
        if let settings = root[child: "settings"] {
            project.setSettings(settings.children.filter { $0.name == "setting" }.map {
                ArchivedSetting($0.deepCopy()) as Setting
            })
        }

        if let variables = root[child: "programVariableList"] {
            for referenceNode in variables.children where referenceNode.name == "userVariable" {
                let definition = CatrobatScriptArchiveCodec.resolveArchivedReference(referenceNode, in: root)
                    ?? referenceNode
                project.addUserVariable(decodeVariable(definition))
            }
        }
        if let lists = root[child: "programListOfLists"] {
            for referenceNode in lists.children where referenceNode.name == "userList" {
                let definition = CatrobatScriptArchiveCodec.resolveArchivedReference(referenceNode, in: root)
                    ?? referenceNode
                project.addUserList(decodeUserList(definition))
            }
        }
        if let variables = root[child: "programMultiplayerVariableList"] {
            for referenceNode in variables.children where referenceNode.name == "userVariable" {
                let definition = CatrobatScriptArchiveCodec.resolveArchivedReference(referenceNode, in: root)
                    ?? referenceNode
                project.addMultiplayerVariable(decodeVariable(definition))
            }
        }

        if let scenes = root[child: "scenes"], scenes.children.contains(where: { $0.name == "scene" }) {
            for sceneNode in scenes.children where sceneNode.name == "scene" {
                let scene = Scene(name: sceneNode[child: "name"]?.text ?? "", project: project)
                scene.catrobatXMLArchive = sceneNode
                if let objects = sceneNode[child: "objectList"] {
                    var sprites: [Sprite] = []
                    for objectNode in objects.children where objectNode.name == "object" {
                        let sprite = try decodeSprite(objectNode, scene: scene)
                        sprites.append(sprite)
                    }
                    scene.setSpriteList(sprites)
                    // Language versions before 0.999 stored per-object variables
                    // and lists in a scene-level legacy data container.
                    restoreLegacySpriteData(sceneNode[child: "data"], sprites: sprites)
                    sceneNode.removeChildren(named: "data")
                    for sprite in sprites {
                        for script in sprite.scriptList {
                            (script as? WhenBounceOffScript)?.updateSpriteToCollideWith(scene: scene)
                        }
                    }
                }
                project.addScene(scene)
            }
        } else {
            // Before scenes were introduced, objects and project data lived directly
            // under <program>. Convert that layout into a single native scene.
            let legacyData = root[child: "data"]
            if let variables = legacyData?[child: "programVariableList"] {
                for node in variables.descendants(named: "userVariable") {
                    project.addUserVariable(decodeVariable(node))
                }
            }
            if let lists = legacyData?[child: "programListOfLists"] {
                for node in lists.descendants(named: "userList") {
                    project.addUserList(decodeUserList(node))
                }
            }

            let scene = Scene(name: NSLocalizedString("default_scene_name", value: "Scene", comment: ""),
                              project: project)
            try copyLegacyResources(from: projectDir, to: scene.directory)
            var sprites: [Sprite] = []
            if let objects = root[child: "objectList"] {
                for objectNode in objects.children where objectNode.name == "object" {
                    let sprite = try decodeSprite(objectNode, scene: scene)
                    sprites.append(sprite)
                }
            }
            scene.setSpriteList(sprites)
            restoreLegacySpriteData(legacyData, sprites: sprites)
            // These fields belong to the pre-scene schema. Their contents have
            // been moved into the new scene and project-level model collections.
            root.removeChildren(named: "objectList")
            root.removeChildren(named: "data")
            for sprite in sprites {
                for script in sprite.scriptList {
                    (script as? WhenBounceOffScript)?.updateSpriteToCollideWith(scene: scene)
                }
            }
            project.addScene(scene)
        }

        if project.sceneList.isEmpty {
            throw ProjectError.loading("The Catrobat project contains no scenes or objects.")
        }
        // Legacy scene-level variable maps are restored after object scripts.
        // Rebind every variable-selecting brick only after all scopes exist.
        CatrobatScriptArchiveCodec.resolveUserVariableReferences(in: project)
        CatrobatScriptArchiveCodec.resolveUserListReferences(in: project)
        restoreDeviceData(for: project)
        return project
    }

    public func saveProject(_ project: Project) throws {
        let root = project.catrobatXMLArchive?.deepCopy()
            ?? CatrobatXMLNode(name: "program")
        root.name = "program"

        let header = encodeHeader(project.xmlHeader, archived: root[child: "header"])
        root.setChild(header)

        let oldSettings = root[child: "settings"]
        let settingsNode = oldSettings?.deepCopy() ?? CatrobatXMLNode(name: "settings")
        let encodedSettings = project.settings.compactMap {
            ($0 as? ArchivedSetting)?.catrobatXMLArchive.deepCopy()
        }
        let settingExtensions = oldSettings?.children.filter { $0.name != "setting" }
            .map { $0.deepCopy() } ?? []
        settingsNode.children = encodedSettings + settingExtensions
        root.setChild(settingsNode)

        var sceneNodes: [CatrobatXMLNode] = []
        for scene in project.sceneList {
            let sceneNode = scene.catrobatXMLArchive?.deepCopy()
                ?? CatrobatXMLNode(name: "scene")
            sceneNode.name = "scene"
            sceneNode.setText(scene.name, forChild: "name")

            let oldObjects = sceneNode[child: "objectList"]
            var objectNodes: [CatrobatXMLNode] = []
            for sprite in scene.spriteList {
                let objectNode = try encodeSprite(sprite, scene: scene)
                objectNodes.append(objectNode)
            }
            let objectList = oldObjects?.deepCopy() ?? CatrobatXMLNode(name: "objectList")
            let objectExtensions = oldObjects?.children.filter { $0.name != "object" }
                .map { $0.deepCopy() } ?? []
            objectList.children = objectNodes + objectExtensions
            sceneNode.setChild(objectList)
            scene.catrobatXMLArchive = sceneNode
            sceneNodes.append(sceneNode)
        }
        let oldScenes = root[child: "scenes"]
        let scenes = oldScenes?.deepCopy() ?? CatrobatXMLNode(name: "scenes")
        let sceneExtensions = oldScenes?.children.filter { $0.name != "scene" }
            .map { $0.deepCopy() } ?? []
        scenes.children = sceneNodes + sceneExtensions
        root.setChild(scenes)

        // Project-level user data is updated while all unrelated XStream fields
        // (settings, multiplayer metadata, remix fields, future additions) remain.
        root.setChild(mergeVariables(project.userVariables, into: root[child: "programVariableList"],
                                     element: "programVariableList", referenceRoot: root))
        root.setChild(mergeLists(project.userLists, into: root[child: "programListOfLists"],
                                 element: "programListOfLists", referenceRoot: root))
        root.setChild(mergeVariables(project.multiplayerVariables,
                                     into: root[child: "programMultiplayerVariableList"],
                                     element: "programMultiplayerVariableList", referenceRoot: root))
        CatrobatScriptArchiveCodec.rebindSelectedVariableReferences(in: root)
        CatrobatScriptArchiveCodec.rebindSelectedUserListReferences(in: root)

        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\" ?>\n" + root.xmlString()
        let xmlData = Data(xml.utf8)
        // Validate the complete document before replacing the last good archive.
        _ = try CatrobatScriptArchiveCodec.parse(xmlData)
        let directory = project.directory
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        let temporaryURL = directory.appendingPathComponent("code.xml.tmp")
        let destinationURL = directory.appendingPathComponent("code.xml")
        try xmlData.write(to: temporaryURL, options: .atomic)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            _ = try FileManager.default.replaceItemAt(destinationURL, withItemAt: temporaryURL)
        } else {
            try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
        }
        // Device values are committed only after the XML archive has been
        // validated and replaced successfully; a failed save must not partially
        // persist the project's edited state.
        persistDeviceData(for: project)
        // Keep the latest successfully written tree as the next save's base.
        project.catrobatXMLArchive = root
    }

    private func decodeHeader(_ node: CatrobatXMLNode?) -> XmlHeader {
        let header = XmlHeader()
        guard let node = node else { return header }
        // Keep user-authored text byte-for-byte at the String level. Only values
        // interpreted as numbers, flags, or enum cases should be whitespace-normalized.
        func value(_ key: String) -> String? {
            node[child: key]?.text
        }
        func normalizedValue(_ key: String) -> String? {
            value(key)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        header.projectName = value("programName") ?? value("name")
        header.description = value("description")
        header.notesAndCredits = value("notesAndCredits")
        header.virtualScreenWidth = Int(normalizedValue("screenWidth") ?? normalizedValue("virtualScreenWidth") ?? "") ?? 0
        header.virtualScreenHeight = Int(normalizedValue("screenHeight") ?? normalizedValue("virtualScreenHeight") ?? "") ?? 0
        header.catrobatLanguageVersion = Double(normalizedValue("catrobatLanguageVersion") ?? "") ?? 0
        header.landscapeMode = bool(normalizedValue("landscapeMode"))
        header.isCastProject = bool(normalizedValue("isCastProject"))
        header.scenesEnabled = normalizedValue("scenesEnabled").map(bool) ?? true
        header.listeningLanguageTag = value("listeningLanguageTag") ?? ""
        header.projectUuid = value("projectUuid") ?? ""
        header.applicationBuildName = value("applicationBuildName") ?? ""
        header.applicationBuildNumber = Int(normalizedValue("applicationBuildNumber") ?? "") ?? 0
        header.applicationName = value("applicationName") ?? ""
        header.applicationVersion = value("applicationVersion") ?? ""
        header.applicationBuildType = value("applicationBuildType") ?? ""
        header.deviceName = value("deviceName") ?? ""
        header.platform = value("platform") ?? ""
        header.platformVersion = value("platformVersion") ?? ""
        header.remixGrandparentsUrlString = value("remixOf") ?? ""
        header.remixParentsUrlString = value("url") ?? ""
        header.userHandle = value("userHandle") ?? ""
        header.dateTimeUpload = value("dateTimeUpload") ?? ""
        header.mediaLicense = value("mediaLicense") ?? ""
        header.programLicense = value("programLicense") ?? ""
        header.tags = (normalizedValue("tags") ?? "").split(separator: ",").map(String.init)
        if let raw = normalizedValue("screenMode"), let mode = ScreenModes(rawValue: raw) {
            header.screenMode = mode
        }
        return header
    }

    private func encodeHeader(_ header: XmlHeader, archived: CatrobatXMLNode?) -> CatrobatXMLNode {
        let node = archived?.deepCopy() ?? CatrobatXMLNode(name: "header")
        node.name = "header"
        node.setText(header.projectName ?? "", forChild: "programName")
        node.setText(header.description ?? "", forChild: "description")
        node.setText(header.notesAndCredits ?? "", forChild: "notesAndCredits")
        node.setText(String(header.virtualScreenWidth), forChild: "screenWidth")
        node.setText(String(header.virtualScreenHeight), forChild: "screenHeight")
        node.setText(String(header.catrobatLanguageVersion), forChild: "catrobatLanguageVersion")
        node.setText(String(header.landscapeMode), forChild: "landscapeMode")
        node.setText(String(header.isCastProject), forChild: "isCastProject")
        node.setText(String(header.scenesEnabled), forChild: "scenesEnabled")
        node.setText(header.listeningLanguageTag, forChild: "listeningLanguageTag")
        node.setText(header.projectUuid, forChild: "projectUuid")
        node.setText(header.applicationBuildName, forChild: "applicationBuildName")
        node.setText(String(header.applicationBuildNumber), forChild: "applicationBuildNumber")
        node.setText(header.applicationName, forChild: "applicationName")
        node.setText(header.applicationVersion, forChild: "applicationVersion")
        node.setText(header.applicationBuildType, forChild: "applicationBuildType")
        node.setText(header.deviceName, forChild: "deviceName")
        node.setText(header.platform, forChild: "platform")
        node.setText(header.platformVersion, forChild: "platformVersion")
        node.setText(header.remixGrandparentsUrlString, forChild: "remixOf")
        node.setText(header.remixParentsUrlString, forChild: "url")
        node.setText(header.userHandle, forChild: "userHandle")
        node.setText(header.dateTimeUpload, forChild: "dateTimeUpload")
        node.setText(header.mediaLicense, forChild: "mediaLicense")
        node.setText(header.programLicense, forChild: "programLicense")
        node.setText(header.tags.joined(separator: ","), forChild: "tags")
        node.setText(header.screenMode.rawValue, forChild: "screenMode")
        return node
    }

    private func decodeSprite(_ node: CatrobatXMLNode, scene: Scene) throws -> Sprite {
        let archivedClass = (node.attributes["class"] ?? node.attributes["type"] ?? "").lowercased()
        let name = node.attributes["name"] ?? ""
        let sprite: Sprite
        if archivedClass.contains("groupsprite") {
            sprite = GroupSprite(name: name)
        } else if archivedClass.contains("groupitemsprite") {
            sprite = GroupItemSprite(name: name)
        } else {
            sprite = Sprite(name: name)
            if !archivedClass.isEmpty && archivedClass != "sprite" && archivedClass != "singlesprite" {
                sprite.archivedCatrobatTypeName = node.attributes["type"]
            }
        }
        sprite.catrobatXMLArchive = node
        let isCollapsed = bool(node[child: "collapsed"]?.text)
        (sprite as? GroupSprite)?.restoreCollapsedState(isCollapsed)
        (sprite as? GroupItemSprite)?.restoreCollapsedState(isCollapsed)

        let imageDirectory = scene.directory.appendingPathComponent("images", isDirectory: true)
        let soundDirectory = scene.directory.appendingPathComponent("sounds", isDirectory: true)
        if let looks = node[child: "lookList"] {
            let values = try looks.children.filter { $0.name == "look" }.map { item -> LookData in
                guard let fileName = item.attributes["fileName"] ?? item[child: "fileName"]?.text,
                      !fileName.isEmpty else {
                    throw ProjectError.loading("A look entry has no file name.")
                }
                let file = try validatedAssetURL(fileName, in: imageDirectory, kind: "look")
                guard FileManager.default.fileExists(atPath: file.path) else {
                    throw ProjectError.loading("The project is missing look asset: \\(fileName)")
                }
                let look = LookData(name: item.attributes["name"] ?? item[child: "name"]?.text ?? fileName,
                                    file: file)
                look.isWebRequest = bool(item[child: "isWebRequest"]?.text)
                return look
            }
            sprite.setLookList(values)
            if let firstLook = values.first {
                sprite.look.setLookData(firstLook)
            }
        }
        // XStream's Android Sprite keeps Look transient. Preserve iOS stage placement
        // in a namespaced extension node so a saved project does not reset objects to center.
        if let placement = node[child: "iosStagePlacement"],
           let x = Float(placement[child: "x"]?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""),
           let y = Float(placement[child: "y"]?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") {
            sprite.look.setPositionInUserInterfaceDimensionUnit(x, y)
        }
        if let sounds = node[child: "soundList"] {
            let values = try sounds.children.filter { $0.name == "sound" }.map { item -> SoundInfo in
                guard let fileName = item.attributes["fileName"] ?? item[child: "fileName"]?.text,
                      !fileName.isEmpty else {
                    throw ProjectError.loading("A sound entry has no file name.")
                }
                let file = try validatedAssetURL(fileName, in: soundDirectory, kind: "sound")
                guard FileManager.default.fileExists(atPath: file.path) else {
                    throw ProjectError.loading("The project is missing sound asset: \\(fileName)")
                }
                let ext = file.pathExtension.lowercased()
                let midiText = (item[child: "midiFile"]?.text ?? "").lowercased()
                let midi = ["true", "1", "yes"].contains(midiText) || ext == "mid" || ext == "midi"
                return SoundInfo(name: item.attributes["name"] ?? item[child: "name"]?.text ?? fileName,
                                 file: file, midiFile: midi)
            }
            sprite.setSoundList(values)
        }
        if let tags = node[child: "nfcTagList"] {
            let restored = tags.children.filter { $0.name == "nfcTag" }.map { item -> NfcTagData in
                let tag = NfcTagData()
                tag.name = item[child: "name"]?.text ?? item.attributes["name"] ?? ""
                tag.nfcTagUid = item[child: "uid"]?.text ?? item[child: "nfcTagUid"]?.text
                    ?? item.attributes["uid"] ?? item.attributes["nfcTagUid"] ?? ""
                return tag
            }
            sprite.setNfcTagList(restored)
        }
        if let variables = node[child: "userVariables"] {
            for item in variables.children where item.name == "userVariable" {
                sprite.addUserVariable(decodeVariable(item))
            }
        }
        if let lists = node[child: "userLists"] {
            for item in lists.children where item.name == "userList" {
                sprite.addUserList(decodeUserList(item))
            }
        }
        CatrobatScriptArchiveCodec.restoreUserDefinedBrickDefinitions(on: sprite, from: node)
        // GroupSprite.setCollapsed consults ProjectManager's active scene.
        // Do not call it while decoding a detached project; its archive node is
        // retained so the original collapsed metadata is not lost.
        sprite.restoreCatrobatScripts(from: node)
        return sprite
    }

    private func encodeSprite(_ sprite: Sprite, scene: Scene) throws -> CatrobatXMLNode {
        let node = sprite.catrobatXMLArchive?.deepCopy()
            ?? CatrobatXMLNode(name: "object", attributes: ["name": sprite.name])
        node.name = "object"
        node.attributes["type"] = sprite.archivedCatrobatTypeName ?? String(describing: type(of: sprite))
        node.attributes["name"] = sprite.name
        let imageDirectory = scene.directory.appendingPathComponent("images", isDirectory: true)
        let soundDirectory = scene.directory.appendingPathComponent("sounds", isDirectory: true)
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: soundDirectory, withIntermediateDirectories: true)

        func archivedAsset(_ element: String, in container: CatrobatXMLNode?,
                           fileName: String, name: String) -> CatrobatXMLNode? {
            let entries = container?.children.filter { $0.name == element } ?? []
            // Filenames are the stable asset identity. Display names are not unique,
            // so use them only when exactly one archived entry matches.
            if let exact = entries.first(where: {
                ($0.attributes["fileName"] ?? $0[child: "fileName"]?.text) == fileName
            }) {
                return exact.deepCopy()
            }
            let named = entries.filter {
                ($0.attributes["name"] ?? $0[child: "name"]?.text) == name
            }
            return named.count == 1 ? named[0].deepCopy() : nil
        }

        let oldLooks = node[child: "lookList"]
        let lookNodes = try sprite.lookList.compactMap { look -> CatrobatXMLNode? in
            guard let fileName = look.fileName, !fileName.isEmpty else { return nil }
            let destination = try validatedAssetURL(fileName, in: imageDirectory, kind: "look")
            try copyResource(from: look.file, to: destination)
            let archived = archivedAsset("look", in: oldLooks,
                                         fileName: fileName, name: look.name)
                ?? CatrobatXMLNode(name: "look")
            archived.attributes["name"] = look.name
            archived.attributes["fileName"] = fileName
            archived.setText(String(look.isWebRequest), forChild: "isWebRequest")
            return archived
        }
        let lookList = oldLooks?.deepCopy() ?? CatrobatXMLNode(name: "lookList")
        lookList.children = lookNodes + (oldLooks?.children.filter { $0.name != "look" }.map { $0.deepCopy() } ?? [])
        node.setChild(lookList)

        let oldSounds = node[child: "soundList"]
        let soundNodes = try sprite.soundList.compactMap { sound -> CatrobatXMLNode? in
            guard let fileName = sound.fileName, !fileName.isEmpty else { return nil }
            let destination = try validatedAssetURL(fileName, in: soundDirectory, kind: "sound")
            try copyResource(from: sound.file, to: destination)
            let archived = archivedAsset("sound", in: oldSounds,
                                         fileName: fileName, name: sound.name)
                ?? CatrobatXMLNode(name: "sound")
            archived.attributes["name"] = sound.name
            archived.attributes["fileName"] = fileName
            archived.setText(String(sound.isMidiFile), forChild: "midiFile")
            return archived
        }
        let soundList = oldSounds?.deepCopy() ?? CatrobatXMLNode(name: "soundList")
        soundList.children = soundNodes + (oldSounds?.children.filter { $0.name != "sound" }.map { $0.deepCopy() } ?? [])
        node.setChild(soundList)
        // Preserve XStream's Sprite field order for newly created objects.
        node.setChild(CatrobatScriptArchiveCodec.encodeScriptList(
            sprite.scriptList, sprite: sprite, archived: node[child: "scriptList"]
        ))
        let oldTags = node[child: "nfcTagList"]
        let tagNodes = sprite.nfcTagList.map { tag -> CatrobatXMLNode in
            let tagEntries = oldTags?.children.filter { $0.name == "nfcTag" } ?? []
            let exactTag = tag.nfcTagUid.isEmpty ? nil : tagEntries.first {
                ($0[child: "uid"]?.text ?? $0[child: "nfcTagUid"]?.text
                    ?? $0.attributes["uid"] ?? $0.attributes["nfcTagUid"]) == tag.nfcTagUid
            }
            let namedTags = tagEntries.filter {
                ($0[child: "name"]?.text ?? $0.attributes["name"]) == tag.name
            }
            let archived = (exactTag ?? (namedTags.count == 1 ? namedTags[0] : nil))?.deepCopy()
                ?? CatrobatXMLNode(name: "nfcTag")
            archived.setText(tag.name, forChild: "name")
            archived.setText(tag.nfcTagUid, forChild: "uid")
            return archived
        }
        let tagList = oldTags?.deepCopy() ?? CatrobatXMLNode(name: "nfcTagList")
        tagList.children = tagNodes + (oldTags?.children.filter { $0.name != "nfcTag" }.map { $0.deepCopy() } ?? [])
        node.setChild(tagList)
        if let group = sprite as? GroupSprite {
            node.setText(String(group.isCollapsed), forChild: "collapsed")
        } else if let item = sprite as? GroupItemSprite {
            node.setText(String(item.isCollapsed), forChild: "collapsed")
        }
        node.setChild(mergeVariables(sprite.userVariables, into: node[child: "userVariables"],
                                     element: "userVariables"))
        node.setChild(mergeLists(sprite.userLists, into: node[child: "userLists"],
                                 element: "userLists"))
        node.setChild(CatrobatScriptArchiveCodec.encodeUserDefinedBrickDefinitions(
            sprite.userDefinedBrickList, archived: node[child: "userDefinedBrickList"]
        ))
        // Save the current stage position separately from Android's transient Look state.
        let placement = node[child: "iosStagePlacement"]?.deepCopy()
            ?? CatrobatXMLNode(name: "iosStagePlacement")
        placement.setText(String(sprite.look.xInUserInterfaceDimensionUnit), forChild: "x")
        placement.setText(String(sprite.look.yInUserInterfaceDimensionUnit), forChild: "y")
        node.setChild(placement)
        sprite.catrobatXMLArchive = node
        return node
    }

    private func validatedAssetURL(_ fileName: String, in directory: URL,
                                   kind: String) throws -> URL {
        guard !fileName.isEmpty, fileName != ".", fileName != "..",
              !fileName.contains("/"), !fileName.contains("\\"),
              !fileName.contains("\0"),
              URL(fileURLWithPath: fileName).lastPathComponent == fileName else {
            throw ProjectError.loading("The project contains an unsafe \\(kind) filename.")
        }
        // Resolve existing symlinks before accepting the destination. A harmless-looking
        // filename can otherwise escape the asset folder when that entry is a symlink.
        let base = directory.resolvingSymlinksInPath().standardizedFileURL
        let file = base.appendingPathComponent(fileName).standardizedFileURL
        let resolvedFile = file.resolvingSymlinksInPath().standardizedFileURL
        let basePrefix = base.path.hasSuffix("/") ? base.path : base.path + "/"
        guard resolvedFile.path.hasPrefix(basePrefix) else {
            throw ProjectError.loading("The project contains an unsafe \\(kind) path.")
        }
        return file
    }

    private func copyResource(from source: URL?, to destination: URL) throws {
        guard let source = source,
              FileManager.default.fileExists(atPath: source.path) else {
            throw ProjectError.loading("A look or sound file is missing while saving: \\(destination.lastPathComponent)")
        }
        guard source.standardizedFileURL != destination.standardizedFileURL else { return }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    /// Catrobat stores runtime variable/list values outside code.xml, keyed by UUID.
    /// Keep the Android filenames and UUID representation so archives round-trip cross-platform.
    private func restoreDeviceData(for project: Project) {
        let variableValues = readDeviceData(
            in: project.directory,
            fileNames: [Constants.deviceVariableJsonFileName, "device-variables.json"]
        )
        let listValues = readDeviceData(
            in: project.directory,
            fileNames: [Constants.deviceListJsonFileName, "device-lists.json"]
        )

        let scriptInputs = project.sceneList.flatMap { scene in
            scene.spriteList.flatMap { sprite in
                sprite.scriptList.compactMap { $0 as? UserDefinedScript }
                    .flatMap { $0.userDefinedBrickInputs }
            }
        }
        let variables = project.userVariables + project.multiplayerVariables
            + project.sceneList.flatMap { $0.spriteList.flatMap { $0.userVariables } }
            + scriptInputs.compactMap { $0 as? UserVariable }
        for variable in variables {
            if let value = variableValues[variable.deviceValueKey.uuidString.lowercased()]
                ?? variableValues[variable.deviceValueKey.uuidString] {
                variable.value = value
            } else {
                variable.reset()
            }
        }

        let lists = project.userLists
            + project.sceneList.flatMap { $0.spriteList.flatMap { $0.userLists } }
            + scriptInputs.compactMap { $0 as? UserList }
        for list in lists {
            let key = list.deviceListKey.uuidString
            let stored = listValues[key.lowercased()] ?? listValues[key]
            if let items = stored as? [Any] {
                list.value = items
            } else {
                list.reset()
            }
        }
    }

    private func readDeviceData(in directory: URL, fileNames: [String]) -> [String: Any] {
        var merged: [String: Any] = [:]
        for fileName in fileNames {
            let values = DeviceUserDataAccessor(directory, fileName: fileName).readDictionary()
            merged.merge(values) { _, newer in newer }
        }
        return merged
    }

    private func persistDeviceData(for project: Project) {
        let scriptInputs = project.sceneList.flatMap { scene in
            scene.spriteList.flatMap { sprite in
                sprite.scriptList.compactMap { $0 as? UserDefinedScript }
                    .flatMap { $0.userDefinedBrickInputs }
            }
        }
        let variableAccessor = DeviceUserDataAccessor(
            project.directory, fileName: Constants.deviceVariableJsonFileName
        )
        var variableValues = variableAccessor.readDictionary()
        let variables = project.userVariables + project.multiplayerVariables
            + project.sceneList.flatMap { $0.spriteList.flatMap { $0.userVariables } }
            + scriptInputs.compactMap { $0 as? UserVariable }
        for variable in variables {
            variableValues[variable.deviceValueKey.uuidString.lowercased()] = variable.value
        }
        variableAccessor.writeDictionary(variableValues)

        let listAccessor = DeviceUserDataAccessor(
            project.directory, fileName: Constants.deviceListJsonFileName
        )
        var listValues = listAccessor.readDictionary()
        let lists = project.userLists
            + project.sceneList.flatMap { $0.spriteList.flatMap { $0.userLists } }
            + scriptInputs.compactMap { $0 as? UserList }
        for list in lists {
            listValues[list.deviceListKey.uuidString.lowercased()] = list.value
        }
        listAccessor.writeDictionary(listValues)
    }

    private func copyLegacyResources(from projectDirectory: URL, to sceneDirectory: URL) throws {
        let manager = FileManager.default
        for directoryName in [Constants.imageDirectoryName, Constants.soundDirectoryName] {
            let source = projectDirectory.appendingPathComponent(directoryName, isDirectory: true)
            guard manager.fileExists(atPath: source.path) else { continue }
            let destination = sceneDirectory.appendingPathComponent(directoryName, isDirectory: true)
            try manager.createDirectory(at: sceneDirectory, withIntermediateDirectories: true)
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.copyItem(at: source, to: destination)
        }
        for fileName in [Constants.screenshotAutomaticFileName, Constants.screenshotManualFileName] {
            let source = projectDirectory.appendingPathComponent(fileName)
            guard manager.fileExists(atPath: source.path) else { continue }
            try manager.createDirectory(at: sceneDirectory, withIntermediateDirectories: true)
            let destination = sceneDirectory.appendingPathComponent(fileName)
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.copyItem(at: source, to: destination)
        }
    }

    private func restoreLegacySpriteData(_ data: CatrobatXMLNode?, sprites: [Sprite]) {
        guard let data = data else { return }
        func spriteName(from key: CatrobatXMLNode?) -> String? {
            guard let key = key else { return nil }
            if let name = key.attributes["name"] { return name }
            if let object = key.descendants(named: "object").first {
                return object.attributes["name"]
            }
            return key.children.first(where: { $0.name == "object" })?.attributes["name"]
        }
        func entries(_ map: CatrobatXMLNode?, valueName: String) -> [(String, [CatrobatXMLNode])] {
            guard let map = map else { return [] }
            return map.children.compactMap { entry in
                guard entry.name == "entry",
                      let name = spriteName(from: entry[child: "key"]),
                      let value = entry[child: "value"] else { return nil }
                let values = value.descendants(named: valueName)
                return (name, values)
            }
        }

        for (name, values) in entries(data[child: "objectVariableList"], valueName: "userVariable") {
            guard let sprite = sprites.first(where: { $0.name == name }) else { continue }
            for value in values { sprite.addUserVariable(decodeVariable(value)) }
        }
        for (name, values) in entries(data[child: "objectListOfList"], valueName: "userList") {
            guard let sprite = sprites.first(where: { $0.name == name }) else { continue }
            for value in values { sprite.addUserList(decodeUserList(value)) }
        }
    }

    private func archivedUserDataText(_ node: CatrobatXMLNode, key: String) -> String? {
        if let value = node[child: key]?.text, !value.isEmpty { return value }
        if let value = node.descendants(named: key).first?.text, !value.isEmpty { return value }
        if let value = node.attributes[key], !value.isEmpty { return value }
        return nil
    }

    private func decodeVariable(_ node: CatrobatXMLNode) -> UserVariable {
        let name = archivedUserDataText(node, key: "name") ?? node.text
        let variable = UserVariable(name: name)
        variable.initialIndex = Int(archivedUserDataText(node, key: "initialIndex") ?? "") ?? -1
        if let key = UUID(uuidString: archivedUserDataText(node, key: "deviceValueKey") ?? "") {
            variable.setDeviceValueKey(key)
        }
        return variable
    }

    private func decodeUserList(_ node: CatrobatXMLNode) -> UserList {
        let name = archivedUserDataText(node, key: "name") ?? node.text
        let list = UserList(name: name)
        list.initialIndex = Int(archivedUserDataText(node, key: "initialIndex") ?? "") ?? -1
        if let key = UUID(uuidString: archivedUserDataText(node, key: "deviceListKey") ?? "") {
            list.setDeviceListKey(key)
        }
        return list
    }

    private func updateArchivedUserData(_ node: CatrobatXMLNode, key: String, value: String) {
        if let nested = node.descendants(named: key).first {
            nested.text = value
            nested.children.removeAll()
        } else {
            node.setText(value, forChild: key)
        }
    }

    private func mergeVariables(_ variables: [UserVariable],
                                into archived: CatrobatXMLNode?,
                                element: String,
                                referenceRoot: CatrobatXMLNode? = nil) -> CatrobatXMLNode {
        let old = archived?.children.filter { $0.name == "userVariable" } ?? []
        let updated = variables.map { variable -> CatrobatXMLNode in
            let match = old.first { oldNode in
                let target = CatrobatScriptArchiveCodec.resolveArchivedReference(oldNode, in: referenceRoot) ?? oldNode
                let key = archivedUserDataText(target, key: "deviceValueKey")
                let name = archivedUserDataText(target, key: "name")
                if let key, !key.isEmpty {
                    return key.caseInsensitiveCompare(variable.deviceValueKey.uuidString) == .orderedSame
                }
                return name == variable.name
            }
            if let match {
                let target = CatrobatScriptArchiveCodec.resolveArchivedReference(match, in: referenceRoot)
                if let target {
                    updateArchivedUserData(target, key: "name", value: variable.name)
                    updateArchivedUserData(target, key: "initialIndex", value: String(variable.initialIndex))
                    updateArchivedUserData(target, key: "deviceValueKey", value: variable.deviceValueKey.uuidString)
                    return match.deepCopy()
                }
                let copy = match.deepCopy()
                updateArchivedUserData(copy, key: "name", value: variable.name)
                updateArchivedUserData(copy, key: "initialIndex", value: String(variable.initialIndex))
                updateArchivedUserData(copy, key: "deviceValueKey", value: variable.deviceValueKey.uuidString)
                return copy
            }
            return CatrobatXMLNode(name: "userVariable", children: [
                CatrobatXMLNode(name: "name", text: variable.name),
                CatrobatXMLNode(name: "initialIndex", text: String(variable.initialIndex)),
                CatrobatXMLNode(name: "deviceValueKey", text: variable.deviceValueKey.uuidString)
            ])
        }
        let list = archived?.deepCopy() ?? CatrobatXMLNode(name: element)
        list.children = list.children.filter { $0.name != "userVariable" } + updated
        return list
    }

    private func mergeLists(_ lists: [UserList],
                            into archived: CatrobatXMLNode?,
                            element: String,
                            referenceRoot: CatrobatXMLNode? = nil) -> CatrobatXMLNode {
        let old = archived?.children.filter { $0.name == "userList" } ?? []
        let updated = lists.map { item -> CatrobatXMLNode in
            let match = old.first { oldNode in
                let target = CatrobatScriptArchiveCodec.resolveArchivedReference(oldNode, in: referenceRoot) ?? oldNode
                let key = archivedUserDataText(target, key: "deviceListKey")
                let name = archivedUserDataText(target, key: "name")
                if let key, !key.isEmpty {
                    return key.caseInsensitiveCompare(item.deviceListKey.uuidString) == .orderedSame
                }
                return name == item.name
            }
            if let match {
                let target = CatrobatScriptArchiveCodec.resolveArchivedReference(match, in: referenceRoot)
                if let target {
                    updateArchivedUserData(target, key: "name", value: item.name)
                    updateArchivedUserData(target, key: "initialIndex", value: String(item.initialIndex))
                    updateArchivedUserData(target, key: "deviceListKey", value: item.deviceListKey.uuidString)
                    return match.deepCopy()
                }
                let copy = match.deepCopy()
                updateArchivedUserData(copy, key: "name", value: item.name)
                updateArchivedUserData(copy, key: "initialIndex", value: String(item.initialIndex))
                updateArchivedUserData(copy, key: "deviceListKey", value: item.deviceListKey.uuidString)
                return copy
            }
            return CatrobatXMLNode(name: "userList", children: [
                CatrobatXMLNode(name: "name", text: item.name),
                CatrobatXMLNode(name: "initialIndex", text: String(item.initialIndex)),
                CatrobatXMLNode(name: "deviceListKey", text: item.deviceListKey.uuidString)
            ])
        }
        let list = archived?.deepCopy() ?? CatrobatXMLNode(name: element)
        list.children = list.children.filter { $0.name != "userList" } + updated
        return list
    }

    private func bool(_ value: String?) -> Bool {
        guard let value = value?.lowercased() else { return false }
        return value == "true" || value == "1"
    }
}
