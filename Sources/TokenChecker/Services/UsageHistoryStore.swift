import Foundation

/// 使用率の履歴を保持し、`~/Library/Application Support/TokenChecker/history.json` に永続化する。
/// アプリ再起動をまたいで推移グラフを表示できるようにするための唯一の記録先。
actor UsageHistoryStore {
    /// この期間より古い点は記録時に間引く。
    private let retention: TimeInterval
    /// 保存ファイルの肥大化・破損時の読み込み時間を抑えるための上限件数。
    private let maxPoints: Int

    private let fileURL: URL
    private var points: [UsageHistoryPoint]

    init(
        fileURL: URL = UsageHistoryStore.defaultFileURL,
        // 推移グラフは 24h / 1週間を切り替えて見せるため、1週間ぶん保持する。
        retention: TimeInterval = 7 * 24 * 3600,
        maxPoints: Int = 10_000
    ) {
        self.fileURL = fileURL
        self.retention = retention
        self.maxPoints = maxPoints
        self.points = Self.load(from: fileURL)
    }

    /// 1 点追加して、保持ポリシーを適用した最新の全履歴を返す。
    @discardableResult
    func record(
        claudeFiveHour: Double?,
        claudeWeekly: Double?,
        codexFiveHour: Double?,
        codexWeekly: Double?,
        at date: Date
    ) -> [UsageHistoryPoint] {
        points.append(UsageHistoryPoint(
            date: date,
            claudeFiveHour: claudeFiveHour,
            claudeWeekly: claudeWeekly,
            codexFiveHour: codexFiveHour,
            codexWeekly: codexWeekly
        ))
        let cutoff = date.addingTimeInterval(-retention)
        points.removeAll { $0.date < cutoff }
        if points.count > maxPoints {
            points.removeFirst(points.count - maxPoints)
        }
        save()
        return points
    }

    func all() -> [UsageHistoryPoint] { points }

    private func save() {
        guard let data = try? Self.encoder.encode(points) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func load(from url: URL) -> [UsageHistoryPoint] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? decoder.decode([UsageHistoryPoint].self, from: data)) ?? []
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static let defaultFileURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("TokenChecker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }()
}
