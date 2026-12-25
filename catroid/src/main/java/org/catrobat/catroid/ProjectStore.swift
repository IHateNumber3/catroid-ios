
import Foundation
import ZIPFoundation

/// Filesystem storage for native Catrobat projects.
/// XML serialization and backward compatibility belong to ProjectSerializing.
public enum ProjectStore {
    private static let rootName = "CatroidProjects"

    public static var rootURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(rootName, isDirectory: true)
    }

    public static func directoryURL(for name: String) -> URL {
        let forbidden = CharacterSet(charactersIn: "/\\:\0")
        let safeName = name
            .components(separatedBy: forbidden)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return rootURL.appendingPathComponent(
            safeName.isEmpty ? "Untitled" : safeName,
            isDirectory: true
        )
    }

    @discardableResult
    public static func save(_ project: Project) -> Bool {
        guard let serializer = ProjectManager.serializer else {
            print("[ProjectStore] Native Catrobat serializer is not registered.")
            return false
        }

        do {
            let directory = directoryURL(for: project.name)

            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )

            project.directory = directory
            try serializer.saveProject(project)

            try validateSerializedProject(project, in: directory)
            return true
        } catch {
            print("[ProjectStore] Save failed: \(error)")
            return false
        }
    }

    public static func projectNames() -> [String] {
        guard let directories = try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return directories.compactMap { directory in
            guard
                (try? directory.resourceValues(
                    forKeys: [.isDirectoryKey]
                ).isDirectory) == true,
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("code.xml").path
                )
            else {
                return nil
            }

            return directory.lastPathComponent
        }
        .sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    public static func load(_ name: String) -> Project? {
        guard ProjectManager.serializer != nil else {
            print("[ProjectStore] Native Catrobat serializer is not registered.")
            return nil
        }

        let directory = directoryURL(for: name)
        let xmlURL = directory.appendingPathComponent("code.xml")

        guard FileManager.default.fileExists(atPath: xmlURL.path) else {
            print("[ProjectStore] Missing code.xml for \(name).")
            return nil
        }

        do {
            try ProjectManager.shared.loadProject(directory)
            guard let project = ProjectManager.shared.currentProject else { return nil }
            project.directory = directory
            return project
        } catch {
            print("[ProjectStore] Load failed: \(error)")
            return nil
        }
    }

    /// Re-parse the generated XML before reporting a save/import as successful.
    /// This catches malformed output and accidental loss of scenes or objects early.
    private static func validateSerializedProject(_ project: Project, in directory: URL) throws {
        let xmlURL = directory.appendingPathComponent("code.xml")
        guard FileManager.default.fileExists(atPath: xmlURL.path) else {
            throw ProjectError.loading("The serializer did not create code.xml.")
        }
        let root = try CatrobatScriptArchiveCodec.parse(Data(contentsOf: xmlURL))
        guard root.name == "program",
              let scenes = root[child: "scenes"] else {
            throw ProjectError.loading("The saved project has an invalid Catrobat XML root or scene list.")
        }
        let sceneNodes = scenes.children.filter { $0.name == "scene" }
        guard sceneNodes.count == project.sceneList.count else {
            throw ProjectError.loading("The saved project did not retain all scenes.")
        }
        for (sceneNode, scene) in zip(sceneNodes, project.sceneList) {
            guard sceneNode[child: "name"]?.text == scene.name,
                  let objects = sceneNode[child: "objectList"] else {
                throw ProjectError.loading("The saved scene is missing its name or object list.")
            }
            let objectNodes = objects.children.filter { $0.name == "object" }
            guard objectNodes.count == scene.spriteList.count else {
                throw ProjectError.loading("The saved scene did not retain all objects.")
            }
            for (objectNode, sprite) in zip(objectNodes, scene.spriteList) {
                guard objectNode.attributes["name"] == sprite.name,
                      let scripts = objectNode[child: "scriptList"],
                      scripts.children.filter({ $0.name == "script" }).count == sprite.scriptList.count else {
                    throw ProjectError.loading("The saved object did not retain its scripts.")
                }
                let imageDirectory = scene.directory.appendingPathComponent(Constants.imageDirectoryName)
                let soundDirectory = scene.directory.appendingPathComponent(Constants.soundDirectoryName)
                for look in objectNode[child: "lookList"]?.children ?? [] where look.name == "look" {
                    guard let fileName = look.attributes["fileName"],
                          imageDirectory.appendingPathComponent(fileName).standardizedFileURL.path
                            .hasPrefix(imageDirectory.standardizedFileURL.path + "/"),
                          FileManager.default.fileExists(atPath: imageDirectory.appendingPathComponent(fileName).path) else {
                        throw ProjectError.loading("A saved look is missing its media file.")
                    }
                }
                for sound in objectNode[child: "soundList"]?.children ?? [] where sound.name == "sound" {
                    guard let fileName = sound.attributes["fileName"],
                          soundDirectory.appendingPathComponent(fileName).standardizedFileURL.path
                            .hasPrefix(soundDirectory.standardizedFileURL.path + "/"),
                          FileManager.default.fileExists(atPath: soundDirectory.appendingPathComponent(fileName).path) else {
                        throw ProjectError.loading("A saved sound is missing its media file.")
                    }
                }
            }
        }
    }

    /// Imports a standard .catrobat ZIP archive into Documents/CatroidProjects.
    /// ZIPFoundation validates extraction paths; the original directory tree is kept intact.
    public static func importArchive(at archiveURL: URL) throws -> Project {
        let manager = FileManager.default
        try manager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let staging = rootURL.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer {
            if manager.fileExists(atPath: staging.path) {
                try? manager.removeItem(at: staging)
            }
        }

        // Reject archive bombs, symlinks and traversal paths before extraction.
        let archive = try Archive(url: archiveURL, accessMode: .read)
        var entryCount = 0
        var totalUncompressedSize: UInt64 = 0
        var seenEntryPaths = Set<String>()
        for entry in archive {
            entryCount += 1
            guard entryCount <= 20_000 else {
                throw ProjectError.loading("The archive contains too many files.")
            }
            let normalizedPath = entry.path.replacingOccurrences(of: "\\", with: "/")
            let components = normalizedPath.split(separator: "/", omittingEmptySubsequences: true)
                .filter { $0 != "." }
            let canonicalPath = components.joined(separator: "/").lowercased()
            guard !normalizedPath.hasPrefix("/"), !components.contains(".."),
                  !canonicalPath.isEmpty, seenEntryPaths.insert(canonicalPath).inserted,
                  entry.type != .symlink else {
                throw ProjectError.loading("The archive contains an unsafe file path.")
            }
            let (newSize, overflow) = totalUncompressedSize.addingReportingOverflow(entry.uncompressedSize)
            guard !overflow, newSize <= 2_147_483_648 else {
                throw ProjectError.loading("The uncompressed project archive is too large.")
            }
            totalUncompressedSize = newSize
        }
        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
            throw ProjectError.loading("The selected file is not a readable ZIP archive.")
        }
        let stagingPath = staging.standardizedFileURL.path
        let stagingPrefix = stagingPath.hasSuffix("/") ? stagingPath : stagingPath + "/"
        for entry in archive {
            let entryPath = entry.path
            let components = entryPath.split(separator: "/", omittingEmptySubsequences: false)
            guard !entryPath.hasPrefix("/"),
                  !entryPath.contains("\\"),
                  !entryPath.contains("\0"),
                  !components.contains("..") else {
                throw ProjectError.loading("The archive contains an unsafe file path.")
            }
            guard entry.type != .symlink else {
                throw ProjectError.loading("The archive contains a symbolic link.")
            }
            let target = staging.appendingPathComponent(entryPath).standardizedFileURL
            guard target.path.hasPrefix(stagingPrefix) else {
                throw ProjectError.loading("The archive entry escapes the import folder.")
            }
            if entry.type == .directory {
                try manager.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try manager.createDirectory(at: target.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
                try archive.extract(entry, to: target)
            }
        }

        let rootXML = staging.appendingPathComponent("code.xml")
        var candidates: [URL] = []
        if manager.fileExists(atPath: rootXML.path) { candidates.append(rootXML) }
        if let enumerator = manager.enumerator(at: staging,
                                                includingPropertiesForKeys: [.isRegularFileKey],
                                                options: [.skipsHiddenFiles]) {
            while let url = enumerator.nextObject() as? URL {
                if url.lastPathComponent == "code.xml",
                   !candidates.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) {
                    candidates.append(url)
                }
            }
        }
        let validCandidates = candidates.filter { url in
            guard let data = try? Data(contentsOf: url),
                  let parsed = try? CatrobatScriptArchiveCodec.parse(data) else { return false }
            return parsed.name == "program"
        }
        guard validCandidates.count == 1, let xmlURL = validCandidates.first else {
            let reason = validCandidates.isEmpty
                ? "The archive does not contain a valid code.xml project."
                : "The archive contains more than one project code.xml."
            throw ProjectError.loading(reason)
        }
        let root = try CatrobatScriptArchiveCodec.parse(Data(contentsOf: xmlURL))
        let importedName = root[child: "header"]?[child: "programName"]?.text
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = (importedName?.isEmpty == false ? importedName! : archiveURL.deletingPathExtension().lastPathComponent)
        var destination = directoryURL(for: baseName)
        var suffix = 2
        while manager.fileExists(atPath: destination.path) {
            destination = directoryURL(for: "\(baseName) (\(suffix))")
            suffix += 1
        }

        let sourceDirectory = xmlURL.deletingLastPathComponent()
        try manager.moveItem(at: sourceDirectory, to: destination)
        guard let serializer = ProjectManager.serializer else {
            throw ProjectError.loading("The Catrobat serializer is unavailable.")
        }
        let previousProject = ProjectManager.shared.currentProject
        do {
            try ProjectManager.shared.loadProject(destination)
            guard let project = ProjectManager.shared.currentProject else {
                throw ProjectError.loading("The imported project could not be initialized.")
            }
            project.directory = destination
            // Keep the in-app name and storage directory aligned when resolving a name collision.
            project.xmlHeader.projectName = destination.lastPathComponent
            try serializer.saveProject(project)
            try validateSerializedProject(project, in: destination)
            return project
        } catch {
            ProjectManager.shared.setCurrentProject(previousProject)
            try? manager.removeItem(at: destination)
            throw error
        }
    }

    /// Exports the current in-memory project, including edits not yet saved to disk.
    public static func exportArchive(_ project: Project, to archiveURL: URL) throws {
        guard save(project) else {
            throw ProjectError.loading("The project could not be saved before export.")
        }
        try exportArchive(project.name, to: archiveURL)
    }

    /// Exports a project directory as a standard .catrobat ZIP archive.
    public static func exportArchive(_ name: String, to archiveURL: URL) throws {
        let directory = directoryURL(for: name)
        let xmlURL = directory.appendingPathComponent("code.xml")
        guard FileManager.default.fileExists(atPath: xmlURL.path) else {
            throw ProjectError.loading("The project has no code.xml to export.")
        }
        if FileManager.default.fileExists(atPath: archiveURL.path) {
            try FileManager.default.removeItem(at: archiveURL)
        }
        try FileManager.default.zipItem(at: directory, to: archiveURL,
                                        shouldKeepParent: false,
                                        compressionMethod: .deflate)
    }

    public static func delete(_ name: String) {
        do {
            let directory = directoryURL(for: name)

            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        } catch {
            print("[ProjectStore] Delete failed: \(error)")
        }
    }
}
