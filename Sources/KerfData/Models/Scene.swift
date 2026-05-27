import Foundation

/// A user-selectable task instruction that gets appended to the system prompt.
/// Examples: "日常润色", "翻译为英文", "语气软化".
public struct Scene: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var instruction: String
    public var temperature: Double?

    public init(
        id: UUID = UUID(),
        name: String,
        instruction: String,
        temperature: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.instruction = instruction
        self.temperature = temperature
    }
}

public extension Scene {
    /// Default scene pack shipped with v1. Users can edit / reorder in Settings.
    static let defaults: [Scene] = [
        Scene(name: "日常润色", instruction: "在保留原意的前提下，修正错别字与语法，让表达更自然流畅。"),
        Scene(name: "翻译为英文", instruction: "把以下文本翻译为地道的英文，保持原有的语气与场景。"),
        Scene(name: "语气软化", instruction: "保持原意，把语气调整得更礼貌、更友善，避免命令式或攻击性表达。"),
        Scene(name: "简洁化", instruction: "去掉冗余表达，把内容浓缩为最简洁有效的版本，保留全部关键信息。"),
        Scene(name: "学术化", instruction: "用学术写作的语气与术语改写以下文本，结构清晰、表达严谨。"),
    ]
}
