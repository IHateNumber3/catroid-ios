import Foundation

/// Runtime state shared by the parameterized loop and its assertion end brick.
public final class ParameterizedData {
    public var currentPosition: Int
    public var listSize: Int
    public var failMessages: String
    public var successMessages: String
    public var currentParameters: String

    public init(currentPosition: Int = 0, listSize: Int = 1,
                failMessages: String = "", successMessages: String = "",
                currentParameters: String = "") {
        self.currentPosition = currentPosition
        self.listSize = listSize
        self.failMessages = failMessages
        self.successMessages = successMessages
        self.currentParameters = currentParameters
    }

    public func reset() {
        currentPosition = 0
        listSize = 1
        failMessages = ""
        successMessages = ""
        currentParameters = ""
    }
}
