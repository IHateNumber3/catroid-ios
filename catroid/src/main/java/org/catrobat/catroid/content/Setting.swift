import Foundation

/// @XStreamAlias("setting")
public protocol Setting {}


/// Lossless placeholder for Catrobat settings not implemented by this iOS build.
public final class ArchivedSetting: Setting {
    public let catrobatXMLArchive: CatrobatXMLNode
    public init(_ node: CatrobatXMLNode) {
        self.catrobatXMLArchive = node
    }
}
