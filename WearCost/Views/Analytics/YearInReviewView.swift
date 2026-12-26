import SwiftUI
import SwiftData
import Charts

struct YearInReviewView: View {
    @Query private var items: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @State private var selectedYear: Int?
    @State private var shareImage: UIImage?

    var body: some View {
        let years = YearInReview.years(in: items)
        let year = selectedYear ?? YearInReview.featuredYear(from: years) ?? Calendar.current.component(.year, from: .now)
        let review = YearInReview(year: year, items: items)

        ScrollView {
            VStack(spacing: 14) {
                shareCard(review)
                monthCard(review)
                mostWornCard(review)
                if let drop = review.biggestDrop {
                    dropCard(drop)
                }
                wardrobeCard(review)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("\(String(year)) in Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if years.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Year", selection: Binding(get: { year }, set: { selectedYear = $0 })) {
                            ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                        }
                    } label: {
                        Label("Choose Year", systemImage: "calendar")
                    }
                }
            }
        }
        .task(id: year) {
            shareImage = YearShareCard(review: review).render()
        }
    }

    // MARK: - Share
    private func shareCard(_ review: YearInReview) -> some View {
        VStack(spacing: 12) {
            // The picture on screen is the picture that gets shared.
            Color.accentFill
                .aspectRatio(YearShareCard.size, contentMode: .fit)
                .overlay {
                    if let shareImage {
                        Image(uiImage: shareImage)
                            .resizable()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(
                    "\(review.wears.counted("wear")) from \(review.pieces.count.counted("piece")) over \(review.daysLogged.counted("day")) in \(String(review.year))"
                )

            if let shareImage {
                let image = Image(uiImage: shareImage)
                ShareLink(item: image, preview: SharePreview("My \(String(review.year)) in wear", image: image)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }
        }
        .frame(maxWidth: 480)
    }

    // MARK: - Months
    private func monthCard(_ review: YearInReview) -> some View {
        let names = Calendar.current.shortStandaloneMonthSymbols
        let initials = Calendar.current.veryShortStandaloneMonthSymbols

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Wears by month")
                    .font(.headline)
                if let month = review.busiestMonth {
                    Text("Busiest in \(Calendar.current.standaloneMonthSymbols[month - 1]), with \(review.monthlyWears[month - 1].counted("wear"))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Chart(Array(review.monthlyWears.enumerated()), id: \.offset) { index, wears in
                BarMark(
                    x: .value("Month", names[index]),
                    y: .value("Wears", wears),
                    width: .ratio(0.7)
                )
                .cornerRadius(4)
                .foregroundStyle(Color.accentColor.opacity(index + 1 == review.busiestMonth ? 1 : 0.4))
                .accessibilityLabel(Calendar.current.standaloneMonthSymbols[index])
                .accessibilityValue(wears.counted("wear"))
            }
            .chartXScale(domain: names)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        Text(initials[value.index])
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4))
            }
            .frame(height: 180)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Most Worn
    private func mostWornCard(_ review: YearInReview) -> some View {
        let most = max(1, review.mostWorn.first?.wears ?? 1)

        return VStack(alignment: .leading, spacing: 12) {
            Text("Most worn")
                .font(.headline)
            ForEach(review.mostWorn) { piece in
                WearRankRow(item: piece.item, wears: piece.wears, maxWears: most)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Biggest Drop
    private func dropCard(_ drop: YearInReview.CostDrop) -> some View {
        InsightRow(
            item: drop.item,
            title: "Biggest drop in cost per wear",
            detail: "\(drop.item.name), from \(currencyManager.format(drop.from)) to \(currencyManager.format(drop.to))."
        )
    }

    // MARK: - In and Out
    private func wardrobeCard(_ review: YearInReview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("In and out")
                .font(.headline)

            LabeledContent("New", value: review.newPieces.count.counted("piece"))
            LabeledContent("Sold or donated", value: review.departedPieces.count.counted("piece"))
            Divider()
            LabeledContent("Spent on clothes and care", value: currencyManager.formatCompact(review.spent))
            if review.recovered > 0 {
                LabeledContent("Money back", value: currencyManager.formatCompact(review.recovered))
            }
        }
        .font(.subheadline)
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
