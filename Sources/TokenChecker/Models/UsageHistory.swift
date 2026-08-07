import Foundation

/// ある時刻の Claude / Codex の5時間・週次使用率スナップショット。
/// 24時間グラフは5時間列、1週間グラフは週次列を時系列で描画する。
struct UsageHistoryPoint: Codable, Equatable, Sendable {
    let date: Date
    let claudeFiveHour: Double?
    let claudeWeekly: Double?
    let codexFiveHour: Double?
    let codexWeekly: Double?

    init(
        date: Date,
        claudeFiveHour: Double?,
        claudeWeekly: Double?,
        codexFiveHour: Double?,
        codexWeekly: Double?
    ) {
        self.date = date
        self.claudeFiveHour = claudeFiveHour
        self.claudeWeekly = claudeWeekly
        self.codexFiveHour = codexFiveHour
        self.codexWeekly = codexWeekly
    }

    private enum CodingKeys: String, CodingKey {
        case date
        case claudeFiveHour
        case claudeWeekly
        case codexFiveHour
        case codexWeekly
        // 旧版の代表値形式。既存の履歴を読み捨てないために残す。
        case legacyClaude = "claude"
        case legacyCodex = "codex"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(Date.self, forKey: .date)

        let legacyClaude = try container.decodeIfPresent(Double.self, forKey: .legacyClaude)
        let legacyCodex = try container.decodeIfPresent(Double.self, forKey: .legacyCodex)
        claudeFiveHour = try container.decodeIfPresent(Double.self, forKey: .claudeFiveHour) ?? legacyClaude
        claudeWeekly = try container.decodeIfPresent(Double.self, forKey: .claudeWeekly)
        codexFiveHour = try container.decodeIfPresent(Double.self, forKey: .codexFiveHour) ?? legacyCodex
        codexWeekly = try container.decodeIfPresent(Double.self, forKey: .codexWeekly)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(date, forKey: .date)
        try container.encodeIfPresent(claudeFiveHour, forKey: .claudeFiveHour)
        try container.encodeIfPresent(claudeWeekly, forKey: .claudeWeekly)
        try container.encodeIfPresent(codexFiveHour, forKey: .codexFiveHour)
        try container.encodeIfPresent(codexWeekly, forKey: .codexWeekly)
    }
}
