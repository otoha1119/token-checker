import Foundation

/// 1 つのレート制限ウィンドウ。
struct RateLimit: Equatable, Sendable {
    /// 0.0 〜 1.0+。1.0 で 100% 使用。たまに 1.0 を超えることがある（API 側仕様）。
    let utilization: Double
    /// ウィンドウがリセットされる時刻。
    let resetsAt: Date

    var percent: Int { Int((utilization * 100).rounded()) }
}

/// 1 サービス（Claude / Codex）の使用状況。
struct ServiceUsage: Equatable, Sendable {
    let fiveHour: RateLimit?
    let weekly: RateLimit?
    /// Claude のみ。Sonnet 専用 7d ウィンドウ。
    let weeklySonnet: RateLimit?

    /// メニューバー表示・履歴グラフ共通の代表値。
    /// 5h ウィンドウがあればそれを、無ければ（Codex の週次のみプランなど）週次で代用する。
    var effectiveUtilization: Double? {
        fiveHour?.utilization ?? weekly?.utilization
    }

    /// 代表値が 5h ではなく週次からの代用であることを示す。
    var isWeeklyFallback: Bool {
        fiveHour == nil && weekly != nil
    }
}

/// 取得結果。片方が失敗しても他方は表示できるよう個別に保持。
struct UsageSnapshot: Equatable, Sendable {
    let claude: Result<ServiceUsage, DomainError>?
    let codex: Result<ServiceUsage, DomainError>?
    let fetchedAt: Date

    static let empty = UsageSnapshot(claude: nil, codex: nil, fetchedAt: .distantPast)
}

extension Result where Success == ServiceUsage {
    /// 成功時の値だけ取り出す。失敗時は履歴に記録しない（穴として扱う）。
    var value: ServiceUsage? {
        if case .success(let usage) = self { return usage }
        return nil
    }
}
