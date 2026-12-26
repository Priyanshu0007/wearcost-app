import SwiftUI
import SwiftData

enum SortOption: String, CaseIterable, Identifiable {
    case cpwAscending = "Lowest Cost per Wear"
    case cpwDescending = "Highest Cost per Wear"
    case wearsDescending = "Most Worn"
    case priceDescending = "Highest Price"
    case newest = "Recently Added"

    var id: String { rawValue }
}

struct WardrobeGridView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]
    @Query(filter: WardrobeItem.pastGarments) private var pastItems: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    @Namespace private var heroNamespace

    @State private var selectedCategory: String? = nil
    @State private var searchText: String = ""
    @State private var sortOption: SortOption = .cpwAscending
    @State private var activeSheet: ActiveSheet?

    private enum ActiveSheet: Identifiable, Hashable {
        case addGarment(GarmentDraft?)
        case dailyLog
        case purchaseCheck

        var id: Self { self }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 155, maximum: 240), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !items.isEmpty {
                        CategoryFilterBar(items: items, selection: $selectedCategory)
                        portfolioOverviewCard

                        if searchText.isEmpty, selectedCategory == nil {
                            ForgottenClothesLink(items: items)
                                .padding(.horizontal, 16)
                        }
                    }

                    // Main Items Grid or Empty State
                    if filteredItems.isEmpty {
                        emptyStateView
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredItems) { item in
                                NavigationLink(value: item) {
                                    WardrobeItemCardView(item: item)
                                }
                                .buttonStyle(.plain)
                                .matchedTransitionSource(id: item.id, in: heroNamespace) { configuration in
                                    configuration
                                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if !pastItems.isEmpty, searchText.isEmpty, selectedCategory == nil {
                        PastGarmentsLink(items: pastItems)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .searchable(text: $searchText, prompt: "Search wardrobe items")
            .navigationTitle("Wardrobe")
            .toolbarVisibility(.visible, for: .tabBar)
            .navigationDestination(for: WardrobeItem.self) { item in
                ItemDetailView(item: item)
                    .navigationTransition(.zoom(sourceID: item.id, in: heroNamespace))
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        activeSheet = .dailyLog
                    } label: {
                        Label("Log Outfit", systemImage: "calendar.badge.plus")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort By", selection: $sortOption) {
                            ForEach(SortOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                    .disabled(items.isEmpty)

                    Menu {
                        Button {
                            activeSheet = .addGarment(nil)
                        } label: {
                            Label("Add Garment", systemImage: "tshirt")
                        }
                        Button {
                            activeSheet = .purchaseCheck
                        } label: {
                            Label("Should I Buy This?", systemImage: "questionmark.circle")
                        }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .addGarment(let draft):
                    AddItemSheetView(draft: draft)
                case .dailyLog:
                    DailyLogSheetView()
                case .purchaseCheck:
                    PurchaseCheckView { activeSheet = .addGarment($0) }
                }
            }
        }
    }

    // MARK: - Portfolio Overview Card
    private var portfolioOverviewCard: some View {
        let totalSpent = items.reduce(0.0) { $0 + $1.netCost }
        let totalWears = items.reduce(0) { $0 + $1.totalWears }
        let averageCPW = totalSpent / Double(max(1, totalWears))

        return MetricRow {
            MetricView(label: "Total spent", value: currencyManager.formatCompact(totalSpent))
            MetricView(
                label: "Avg. per wear",
                value: currencyManager.format(averageCPW),
                valueColor: thresholdManager.tier(for: averageCPW).color
            )
            MetricView(label: "Total wears", value: totalWears.formatted())
        }
        .card(padding: 14)
        .padding(.horizontal, 16)
        .animation(.snappy, value: totalWears)
    }

    // MARK: - Empty State
    @ViewBuilder
    private var emptyStateView: some View {
        if items.isEmpty {
            ContentUnavailableView {
                Label("Your wardrobe is empty", systemImage: "hanger")
            } description: {
                Text("Add a garment and what you paid for it. Every wear you log brings its cost per wear down.")
            } actions: {
                Button {
                    activeSheet = .addGarment(nil)
                } label: {
                    Label("Add First Garment", systemImage: "plus")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .frame(maxWidth: 260)
            }
            .containerRelativeFrame(.vertical) { height, _ in height * (pastItems.isEmpty ? 0.85 : 0.7) }
        } else if searchText.isEmpty {
            ContentUnavailableView {
                Label("Nothing here yet", systemImage: "hanger")
            } description: {
                Text("You have no garments in this category.")
            }
            .padding(.vertical, 40)
        } else {
            ContentUnavailableView.search(text: searchText)
                .padding(.vertical, 40)
        }
    }

    // MARK: - Filtered & Sorted Items
    private var filteredItems: [WardrobeItem] {
        var result = items

        if let selectedCategory = selectedCategory {
            result = result.filter { $0.category == selectedCategory }
        }

        if !searchText.isEmpty {
            result = result.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                $0.category.localizedCaseInsensitiveContains(searchText)
            }
        }

        switch sortOption {
        case .cpwAscending:
            result.sort { $0.costPerWear < $1.costPerWear }
        case .cpwDescending:
            result.sort { $0.costPerWear > $1.costPerWear }
        case .wearsDescending:
            result.sort { $0.totalWears > $1.totalWears }
        case .priceDescending:
            result.sort { $0.purchasePrice > $1.purchasePrice }
        case .newest:
            result.sort { $0.datePurchased > $1.datePurchased }
        }

        return result
    }
}
