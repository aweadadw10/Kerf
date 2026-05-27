import Foundation

/// Per-app override that maps a frontmost application's bundle identifier
/// to a custom system prompt. Matched by `bundleID`; `displayName` is for UI only.
public struct AppRule: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var bundleID: String
    public var displayName: String
    public var systemPrompt: String
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        bundleID: String,
        displayName: String,
        systemPrompt: String,
        enabled: Bool = true
    ) {
        self.id = id
        self.bundleID = bundleID
        self.displayName = displayName
        self.systemPrompt = systemPrompt
        self.enabled = enabled
    }
}
