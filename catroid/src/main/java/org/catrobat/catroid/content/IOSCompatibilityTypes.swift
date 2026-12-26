import Foundation

// Swift counterparts for model types that were originally Java/Kotlin-only.


public final class DefaultProjectHandler {
    public enum ProjectCreatorType { case PROJECT_CREATOR_DEFAULT, PROJECT_CREATOR_CAST }
    public static let shared = DefaultProjectHandler()
    private var creatorType: ProjectCreatorType = .PROJECT_CREATOR_DEFAULT
    private init() {}
    public func setDefaultProjectCreator(_ type: ProjectCreatorType) { creatorType = type }
    public static func createAndSaveEmptyProject(name: String, landscapeMode: Bool, castEnabled: Bool) throws -> Project {
        return Project(name: name, landscapeMode: landscapeMode, isCastProject: castEnabled)
    }
    public static func createAndSaveDefaultProject() throws -> Project {
        return Project(name: "Untitled")
    }
    public static func createAndSaveDefaultProject(name: String, landscapeMode: Bool) throws -> Project {
        return Project(name: name, landscapeMode: landscapeMode)
    }
}
