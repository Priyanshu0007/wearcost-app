import SwiftUI
import SwiftData
import Charts

struct AnalyticsView: View {
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]
    @Query(filter: WardrobeItem.pastGarments) private var pastItems: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    @State private var selectedChartMode: ChartMode = .value
    @State private var selectedItemID: UUID?

    enum ChartMode: String, CaseIterable, Identifiable {
        case value = "Value"
        case rankings = "Most Worn"
        case categories = "Categories"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if items.isEmpty {
                    emptyAnalyticsView
                } else {
                    VStack(spacing: 14) {
                        summaryCard
                        tierCard

                        Picker("Chart", selection: $selectedChartMode) {
                            ForEach(ChartMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.top, 6)

                        Group {
                            switch selectedChartMode {
                            case .value: valueChart
                            case .rankings: rankings
                            case .categories: categoryBreakdown
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()

                        insightsSection

                        if !pastItems.isEmpty {
                            PastGarmentsLink(items: pastItems)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Analytics")
        }
    }

    // MARK: - Summary
    private var summaryCard: some View {
        let spend = items.reduce(0.0) { $0 + $1.netCost }
        let wears = items.reduce(0) { $0 + $1.totalWears }
        let overall = spend / Double(max(1, wears))

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(currencyManager.format(overall))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(thresholdManager.tier(for: overall).color)
                    Text("per wear")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Text("Price and care costs, divided by every wear")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            Divider()

            MetricRow {
                MetricView(label: "Total spent", value: currencyManager.formatCompact(spend))
                MetricView(label: "Garments", value: items.count.formatted())
                MetricView(label: "Wears", value: wears.formatted())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Utility Tiers
    private var tierCard: some View {
        let counts: [(tier: CPWUtilityTier, count: Int)] = [.high, .moderate, .low].map { tier in
            (tier, items.filter { $0.utilityTier == tier }.count)
        }
        let present = counts.filter { $0.count > 0 }

        return VStack(alignment: .leading, spacing: 12) {
            Text("Utility")
                .font(.headline)

            GeometryReader { geo in
                let gap: CGFloat = 3
                let available = geo.size.width - gap * CGFloat(max(0, present.count - 1))
                HStack(spacing: gap) {
                    ForEach(present, id: \.tier) { entry in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(entry.tier.color)
                            .frame(width: available * CGFloat(entry.count) / CGFloat(max(1, items.count)))
                    }
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                ForEach(counts, id: \.tier) { entry in
                    TierRow(tier: entry.tier, count: entry.count)
                }
            }
        }
        .card()
    }

    // MARK: - Price vs. Wears
    private var valueChart: some View {
        let maxPrice = max(1, (items.map(\.netCost).max() ?? 0) * 1.15)
        let maxWears = Double(max(10, items.map(\.totalWears).max() ?? 0)) * 1.1
        let selected = items.first { $0.id == selectedItemID }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selected?.name ?? "Price against wears")
                    .font(.headline)
                    .lineLimit(1)
                Text(selected.map {
                    "\(currencyManager.format($0.costPerWear)) per wear after \($0.totalWears.counted("wear"))"
                } ?? "Tap a point to see the garment")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Chart {
                ForEach([CPWUtilityTier.high, .moderate], id: \.self) { tier in
                    let target = tier == .high ? thresholdManager.highThreshold : thresholdManager.moderateThreshold
                    ForEach(goalLine(target: target, maxWears: maxWears, maxPrice: maxPrice), id: \.wears) { point in
                        LineMark(
                            x: .value("Wears", point.wears),
                            y: .value("Price", point.price),
                            series: .value("Goal", tier.rawValue)
                        )
                        .foregroundStyle(tier.color.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        .accessibilityHidden(true)
                    }
                }

                ForEach(items) { item in
                    PointMark(
                        x: .value("Wears", Double(item.totalWears)),
                        y: .value("Price", item.netCost)
                    )
                    .foregroundStyle(item.utilityTier.color)
                    .symbolSize(item.id == selectedItemID ? 180 : 70)
                    .opacity(selectedItemID == nil || item.id == selectedItemID ? 1 : 0.35)
                    .accessibilityLabel(item.name)
                    .accessibilityValue("\(currencyManager.format(item.costPerWear)) per wear, \(item.totalWears.counted("wear"))")
                }
            }
            .chartXScale(domain: 0...maxWears)
            .chartYScale(domain: 0...maxPrice)
            .chartXAxisLabel("Wears")
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let price = value.as(Double.self) {
                            Text(currencyManager.formatCompact(price))
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            selectPoint(at: location, proxy: proxy, geo: geo)
                        }
                }
            }
            .frame(height: 260)

            VStack(alignment: .leading, spacing: 4) {
                goalLegend(.high, text: "Below this line: high utility, under \(currencyManager.formatShort(thresholdManager.highThreshold))")
                goalLegend(.moderate, text: "Above this line: low utility, over \(currencyManager.formatShort(thresholdManager.moderateThreshold))")
            }
        }
    }

    private func goalLegend(_ tier: CPWUtilityTier, text: String) -> some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(tier.color)
                .frame(width: 14, height: 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func goalLine(target: Double, maxWears: Double, maxPrice: Double) -> [(wears: Double, price: Double)] {
        guard target > 0 else { return [] }
        let endWears = min(maxWears, maxPrice / target)
        return [(0, 0), (endWears, endWears * target)]
    }

    private func selectPoint(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let origin = geo[plotFrame].origin

        let nearest = items.compactMap { item -> (id: UUID, distance: CGFloat)? in
            guard let x = proxy.position(forX: Double(item.totalWears)),
                  let y = proxy.position(forY: item.netCost) else { return nil }
            return (item.id, hypot(origin.x + x - location.x, origin.y + y - location.y))
        }
        .min { $0.distance < $1.distance }

        withAnimation(.easeOut(duration: 0.15)) {
            // Tapping empty space, or the same point again, clears the selection.
            if let nearest, nearest.distance < 36, nearest.id != selectedItemID {
                selectedItemID = nearest.id
                UISelectionFeedbackGenerator().selectionChanged()
            } else {
                selectedItemID = nil
            }
        }
    }

    // MARK: - Rankings
    private var rankings: some View {
        let sorted = items.sorted { $0.totalWears > $1.totalWears }
        let most = Array(sorted.prefix(5))
        // Never list a garment as both most and least worn in a small wardrobe.
        let least = Array(sorted.dropFirst(5).suffix(5).reversed())
        let maxWears = max(1, sorted.first?.totalWears ?? 1)

        return VStack(alignment: .leading, spacing: 20) {
            rankingList("Most worn", items: most, maxWears: maxWears)
            if !least.isEmpty {
                Divider()
                rankingList("Least worn", items: least, maxWears: maxWears)
            }
        }
    }

    private func rankingList(_ title: String, items: [WardrobeItem], maxWears: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            ForEach(items) { item in
                HStack(spacing: 12) {
                    GarmentTile(item: item, height: 40, width: 40, cornerRadius: 8)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.name)
                                .font(.subheadline.weight(.medium))
                            Spacer(minLength: 8)
                            Text(item.totalWears.counted("wear"))
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .layoutPriority(1)
                        }
                        .lineLimit(1)
                        ShareBar(fraction: Double(item.totalWears) / Double(maxWears), color: item.utilityTier.color)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - Categories
    private var categoryBreakdown: some View {
        let stats: [(category: GarmentCategory, spend: Double, wears: Int, count: Int)] = GarmentCategory.allCases.compactMap { category in
            let matching = items.filter { $0.category == category.rawValue }
            guard !matching.isEmpty else { return nil }
            return (
                category,
                matching.reduce(0.0) { $0 + $1.netCost },
                matching.reduce(0) { $0 + $1.totalWears },
                matching.count
            )
        }
        .sorted { $0.spend > $1.spend }
        let maxSpend = max(1, stats.first?.spend ?? 1)

        return VStack(alignment: .leading, spacing: 16) {
            Text("Where the money goes")
                .font(.headline)

            ForEach(stats, id: \.category) { stat in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        stat.category.icon
                            .foregroundStyle(stat.category.color)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(stat.category.rawValue)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(currencyManager.formatCompact(stat.spend))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    ShareBar(fraction: stat.spend / maxSpend, color: stat.category.color)
                    Text("\(stat.count.counted("garment")), \(stat.wears.counted("wear")), \(currencyManager.format(stat.spend / Double(max(1, stat.wears)))) per wear")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - Insights
    private var insightsSection: some View {
        let best = items.filter { $0.totalWears > 0 }.min { $0.costPerWear < $1.costPerWear }
        let costliest = items.filter { $0.careCost > 0 }.max { $0.careCost < $1.careCost }
        let opportunity = items.filter { $0.utilityTier == .low }.max { $0.purchasePrice < $1.purchasePrice }

        return VStack(alignment: .leading, spacing: 10) {
            if best != nil || opportunity != nil || costliest != nil {
                Text("Worth knowing")
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 4)
                    .padding(.top, 10)
            }

            if let best {
                insightRow(
                    item: best,
                    title: "Best value",
                    detail: "\(best.name), down to \(currencyManager.format(best.costPerWear)) per wear."
                )
            }

            if let opportunity {
                let needed = opportunity.wearsNeeded(forTargetCPW: thresholdManager.moderateThreshold)
                insightRow(
                    item: opportunity,
                    title: "Needs more wear",
                    detail: "\(opportunity.name), at \(currencyManager.format(opportunity.costPerWear)) per wear. \(needed.counted("more wear")) to reach moderate utility."
                )
            }

            if let costliest {
                insightRow(
                    item: costliest,
                    title: "Costs the most to keep",
                    detail: "\(costliest.name), with \(currencyManager.formatShort(costliest.careCost)) in care on top of its \(currencyManager.formatShort(costliest.purchasePrice)) price."
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func insightRow(item: WardrobeItem, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            GarmentTile(item: item, height: 52, width: 52, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }

    private var emptyAnalyticsView: some View {
        ContentUnavailableView {
            Label("No analytics yet", systemImage: "chart.xyaxis.line")
        } description: {
            Text("Add garments and log a few wears to see which pieces are paying off.")
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.85 }
    }
}

/// Horizontal bar showing a share of the largest value in its list.
private struct ShareBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule()
                    .fill(color)
                    .frame(width: fraction > 0 ? max(6, geo.size.width * min(1, fraction)) : 0)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
