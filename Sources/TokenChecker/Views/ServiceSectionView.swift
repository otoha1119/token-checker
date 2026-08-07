import SwiftUI
import Charts

/// Claude / Codex 1 サービスぶんの詳細セクション。
/// どのブランドのセクションかを表す。
enum ServiceBrand {
    case claude
    case codex
}

/// 推移グラフの表示範囲。
enum TrendRange: String, CaseIterable, Identifiable {
    case day, week

    var id: String { rawValue }
    var seconds: TimeInterval { self == .day ? 24 * 3600 : 7 * 24 * 3600 }

    func label(language: AppLanguage) -> String {
        switch self {
        case .day:  return L10n.tr("trend.range.day", language: language)
        case .week: return L10n.tr("trend.range.week", language: language)
        }
    }
}

struct ServiceSectionView: View {
    let title: String
    let brand: ServiceBrand
    let result: Result<ServiceUsage, DomainError>?
    /// 直近の推移グラフ用の全履歴（Claude / Codex 共通の列。ここから自分のブランド分だけ抜き出す）。
    let history: [UsageHistoryPoint]
    let language: AppLanguage
    let loginAction: () -> Void

    @State private var trendRange: TrendRange = .day

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                brandMark
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    loginAction()
                } label: {
                    Image(systemName: "person.badge.key")
                }
                .buttonStyle(.borderless)
                .help(L10n.format("service.login.help", language: language, title))
            }

            switch result {
            case .none:
                Text(L10n.tr("status.loading", language: language))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            case .some(.success(let usage)):
                usageBlock(usage)
            case .some(.failure(let err)):
                errorBlock(err)
            }
        }
    }

    @ViewBuilder
    private func usageBlock(_ usage: ServiceUsage) -> some View {
        if let five = usage.fiveHour {
            limitRow(label: L10n.tr("window.five_hour", language: language), limit: five)
        } else {
            Text(L10n.tr("window.five_hour.no_data", language: language))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }

        if let weekly = usage.weekly {
            secondaryRow(label: L10n.tr("window.weekly", language: language), limit: weekly)
        }
        if let sonnet = usage.weeklySonnet {
            secondaryRow(label: L10n.tr("window.weekly_sonnet", language: language), limit: sonnet)
        }

        trendChart
    }

    /// 自分のブランド（Claude / Codex）と選択中のウィンドウに対応する列だけを抜き出し、
    /// 表示範囲でフィルタした時系列。
    /// 欠測点（nil）はグラフから除く。
    private var trendSeries: [(date: Date, value: Double)] {
        let cutoff = Date().addingTimeInterval(-trendRange.seconds)
        return history.compactMap { point in
            guard point.date >= cutoff else { return nil }
            let value: Double?
            switch (brand, trendRange) {
            case (.claude, .day):  value = point.claudeFiveHour
            case (.claude, .week): value = point.claudeWeekly
            case (.codex, .day):   value = point.codexFiveHour
            case (.codex, .week):  value = point.codexWeekly
            }
            guard let value else { return nil }
            return (point.date, value)
        }
    }

    @ViewBuilder
    private var trendChart: some View {
        let series = trendSeries
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L10n.tr("trend.title", language: language))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
                Picker("", selection: $trendRange) {
                    ForEach(TrendRange.allCases) { range in
                        Text(range.label(language: language)).tag(range)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.mini)
                .fixedSize()
            }

            if series.count >= 2 {
                let lineColor = color(for: series.last?.value ?? 0)
                Chart(series, id: \.date) { point in
                    // 積分範囲のように塗りつぶした薄い面 + くっきりした折れ線。
                    AreaMark(
                        x: .value("time", point.date),
                        y: .value("usage", point.value * 100)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(lineColor.opacity(0.28))
                    LineMark(
                        x: .value("time", point.date),
                        y: .value("usage", point.value * 100)
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .foregroundStyle(lineColor)
                }
                // 使用率が低いうちは 0-100 固定だと面がほぼ潰れて見えなくなるため、
                // 実データの最大値に応じてスケールする（下限 0 は維持し「積分範囲」の意味を保つ）。
                .chartYScale(domain: yDomain(for: series))
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(.tertiary.opacity(0.3))
                        AxisTick().foregroundStyle(.secondary)
                        AxisValueLabel(format: xAxisFormat)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                // 軸ラベルが右端で切れないよう左右に余白を確保する。
                .chartXScale(range: .plotDimension(padding: 16))
                .frame(height: 72)
            } else {
                Text(L10n.tr("trend.no_data", language: language))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 72)
            }
        }
        .padding(.top, 2)
    }

    private func yDomain(for series: [(date: Date, value: Double)]) -> ClosedRange<Double> {
        let maxPercent = (series.map(\.value).max() ?? 0) * 100
        let upper = max(maxPercent * 1.3, 10)
        return 0...min(upper, 100)
    }

    private var xAxisFormat: Date.FormatStyle {
        trendRange == .day
            ? .dateTime.hour().minute()
            : .dateTime.month(.abbreviated).day()
    }

    private func limitRow(label: String, limit: RateLimit) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(limit.percent)%")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(color(for: limit.utilization))
            }
            ProgressBarView(value: limit.utilization)
            Text(resetLabel(limit.resetsAt))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }

    private func secondaryRow(label: String, limit: RateLimit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(limit.percent)%")
                    .font(.system(size: 11))
                    .foregroundStyle(color(for: limit.utilization))
            }
            Text(resetLabel(limit.resetsAt, includesDate: true))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }

    private func errorBlock(_ err: DomainError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(L10n.tr("error.fetch_failed", language: language))
                    .font(.system(size: 12, weight: .medium))
            }
            Text(err.localizedDescription(language: language))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .background(Color.orange.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var brandMark: some View {
        switch brand {
        case .claude:
            Image(systemName: "sparkles")
        case .codex:
            Image(systemName: "terminal.fill")
        }
    }

    private func color(for value: Double) -> Color {
        if value < 0.7 { return .green }
        if value < 0.85 { return .orange }
        return .red
    }

    private func resetLabel(_ date: Date, includesDate: Bool = false) -> String {
        let now = Date()
        if date <= now { return L10n.tr("reset.soon", language: language) }
        let f = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = language.locale
        f.calendar = calendar
        f.allowedUnits = [.day, .hour, .minute]
        f.unitsStyle = .abbreviated
        let rel = f.string(from: now, to: date) ?? "—"
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.dateStyle = includesDate ? .short : .none
        formatter.timeStyle = .short
        let absolute = formatter.string(from: date)
        return L10n.format("reset.remaining", language: language, rel, absolute)
    }
}
