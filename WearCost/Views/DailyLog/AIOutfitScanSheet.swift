import SwiftUI
import PhotosUI
import SwiftData

struct AIOutfitScanSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared

    let wardrobeItems: [WardrobeItem]
    @Binding var selectedItemIDs: Set<UUID>
    @Binding var aiDetectedItemIDs: Set<UUID>
    let onCommitLog: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var inputImage: UIImage?
    @State private var isAnalyzing: Bool = false
    @State private var analysisResult: IdentifiedOutfitResult? = nil
    @State private var detectedGarments: [IdentifiedGarment] = []
    @State private var errorMessage: String? = nil
    @State private var garmentToMatch: IdentifiedGarment? = nil

    init(
        wardrobeItems: [WardrobeItem],
        selectedItemIDs: Binding<Set<UUID>>,
        aiDetectedItemIDs: Binding<Set<UUID>>,
        initialImage: UIImage? = nil,
        onCommitLog: @escaping () -> Void
    ) {
        self.wardrobeItems = wardrobeItems
        self._selectedItemIDs = selectedItemIDs
        self._aiDetectedItemIDs = aiDetectedItemIDs
        self._inputImage = State(initialValue: initialImage)
        self.onCommitLog = onCommitLog
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Photo & Analysis Banner
                    photoHeaderSection

                    // Live Analysis Loading State
                    if isAnalyzing {
                        analyzingStatusCard
                    }

                    // Analysis Results & Garment Verification
                    if let result = analysisResult, !detectedGarments.isEmpty {
                        detectedGarmentsSection(result)
                    }

                    // Error Message
                    if let error = errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.tierModerate)
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 14)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Fill In from Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !detectedGarments.isEmpty, !isAnalyzing {
                    bottomConfirmationBar
                }
            }
            .sheet(item: $garmentToMatch) { garment in
                let otherMatches: [UUID: String] = {
                    var map: [UUID: String] = [:]
                    for g in detectedGarments where g.id != garment.id {
                        if let matchedID = g.matchedWardrobeItemID {
                            map[matchedID] = g.name
                        }
                    }
                    return map
                }()

                let currentMatchedID = detectedGarments.first(where: { $0.id == garment.id })?.matchedWardrobeItemID

                WardrobeMatchPickerSheet(
                    garment: garment,
                    wardrobeItems: wardrobeItems,
                    currentlyMatchedItemID: currentMatchedID,
                    otherMatchedItems: otherMatches
                ) { selectedID in
                    if let idx = detectedGarments.firstIndex(where: { $0.id == garment.id }) {
                        detectedGarments[idx].matchedWardrobeItemID = selectedID
                    }
                }
            }
            .task {
                if let initial = inputImage, analysisResult == nil {
                    await startAnalysis(image: initial)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    await loadAndAnalyzePhoto(newItem)
                }
            }
        }
    }

    // MARK: - Photo Header

    private var photoHeaderSection: some View {
        VStack(spacing: 12) {
            if let image = inputImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel("Your outfit photo")
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "person.crop.rectangle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Pick a photo of today's outfit")
                        .font(.headline)
                    Text("Pieces are recognised on your device and matched to your wardrobe. You check them before anything is logged.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .card(padding: 20)
            }

            PhotosPicker(
                selection: $selectedPhotoItem,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Label(inputImage == nil ? "Choose Photo" : "Choose Another Photo", systemImage: "photo")
            }
            .buttonStyle(TintedActionButtonStyle(minHeight: 48))
            .disabled(isAnalyzing)
        }
    }

    // MARK: - Analyzing Status Card

    private var analyzingStatusCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text("Looking at your outfit…")
                    .font(.subheadline.weight(.semibold))
                Text("Matching pieces to your wardrobe")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Detected Garments Section

    private func detectedGarmentsSection(_ result: IdentifiedOutfitResult) -> some View {
        let matched = detectedGarments.filter { $0.matchedWardrobeItemID != nil }.count

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(result.summary)
                    .font(.title3.weight(.semibold))
                Text("\(detectedGarments.count.counted("piece")) found, \(matched) in your wardrobe")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            ForEach($detectedGarments) { $garment in
                detectedGarmentRow(garment: $garment)
            }
        }
    }

    private func detectedGarmentRow(garment: Binding<IdentifiedGarment>) -> some View {
        let piece = garment.wrappedValue
        let matchedItem = wardrobeItems.first(where: { $0.id == piece.matchedWardrobeItemID })

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                garment.isSelected.wrappedValue.toggle()
            } label: {
                HStack(spacing: 12) {
                    if let matchedItem {
                        GarmentTile(item: matchedItem, height: 52, width: 52, cornerRadius: 10)
                    } else {
                        piece.category.icon
                            .font(.title3)
                            .foregroundStyle(piece.category.color)
                            .frame(width: 52, height: 52)
                            .background(
                                piece.category.color.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(matchedItem?.name ?? piece.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(matchedItem == nil ? "Not in your wardrobe" : "Looks like: \(piece.name)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)
                    SelectionMark(isSelected: piece.isSelected)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(piece.isSelected ? .isSelected : [])

            if matchedItem == nil, piece.isSelected {
                HStack {
                    Text("Price paid")
                        .font(.subheadline)
                    Spacer()
                    TextField("0", text: garment.priceText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline.monospacedDigit())
                        .accessibilityLabel("Price paid for \(piece.name)")
                    Text(currencyManager.symbol)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .background(
                    Color(uiColor: .tertiarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            }

            if !wardrobeItems.isEmpty {
                Button {
                    garmentToMatch = piece
                } label: {
                    Text(matchedItem == nil ? "Match to a Garment You Own" : "Change Match")
                }
                .buttonStyle(TintedActionButtonStyle())
            }
        }
        .card(padding: 12)
        .opacity(piece.isSelected ? 1 : 0.6)
    }

    // MARK: - Bottom Confirmation Bar

    /// New pieces need a price: without one their cost per wear would be made up.
    private var missingPrice: Bool {
        detectedGarments.contains {
            $0.isSelected && $0.matchedWardrobeItemID == nil && PriceInput.parse($0.priceText) == nil
        }
    }

    private var bottomConfirmationBar: some View {
        let selected = detectedGarments.filter(\.isSelected)
        // Pieces picked by hand before scanning are logged along with the ones from the photo.
        let alreadyPicked = selectedItemIDs
            .subtracting(aiDetectedItemIDs)
            .subtracting(selected.compactMap(\.matchedWardrobeItemID))
            .count
        let totalCount = selected.count + alreadyPicked

        return VStack(spacing: 8) {
            if missingPrice {
                Text("Add a price for each new piece to continue")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if alreadyPicked > 0 {
                Text("Includes \(alreadyPicked.counted("piece")) you'd already selected")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Button {
                applySelectionsAndCommit()
            } label: {
                Text(totalCount == 0 ? "Select What You Wore" : "Log \(totalCount.counted("Piece"))")
            }
            .buttonStyle(PrimaryActionButtonStyle())

            Button("Review in Log First") {
                applySelectionsAndDismiss()
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 36)
        }
        .disabled(totalCount == 0 || missingPrice)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    // MARK: - Processing Helpers

    private func loadAndAnalyzePhoto(_ item: PhotosPickerItem?) async {
        guard let item = item else { return }

        await MainActor.run {
            isAnalyzing = true
            errorMessage = nil
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data) else {
                await MainActor.run {
                    isAnalyzing = false
                    errorMessage = "That photo couldn't be opened. Try another one."
                }
                return
            }

            await MainActor.run {
                self.inputImage = uiImage
            }

            await startAnalysis(image: uiImage)
        } catch {
            await MainActor.run {
                isAnalyzing = false
                errorMessage = "That photo couldn't be loaded. Try another one."
            }
        }
    }

    private func startAnalysis(image: UIImage) async {
        await MainActor.run {
            isAnalyzing = true
            errorMessage = nil
            analysisResult = nil
            detectedGarments = []
        }

        let result = await OutfitAnalysisService.shared.analyzeOutfit(
            image: image,
            wardrobeItems: wardrobeItems
        )

        await MainActor.run {
            self.analysisResult = result
            self.detectedGarments = result.garments
            self.isAnalyzing = false
            if result.garments.isEmpty {
                self.errorMessage = "No clothes were recognised in this photo. Try one with better light, or select pieces by hand."
            }

            // Haptic feedback
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(result.garments.isEmpty ? .warning : .success)
        }
    }

    // MARK: - Actions

    private func applySelectionsAndDismiss() {
        processSelections()
        dismiss()
    }

    private func applySelectionsAndCommit() {
        processSelections()
        onCommitLog()
        dismiss()
    }

    private func processSelections() {
        var newSelectedIDs = Set<UUID>()
        var aiMatchedIDs = Set<UUID>()

        for garment in detectedGarments where garment.isSelected {
            if let matchedID = garment.matchedWardrobeItemID {
                newSelectedIDs.insert(matchedID)
                aiMatchedIDs.insert(matchedID)
            } else {
                // Newly detected garment not in wardrobe: create item in context
                let newItem = WardrobeItem(
                    name: garment.name,
                    category: garment.category.rawValue,
                    purchasePrice: PriceInput.parse(garment.priceText) ?? 0,
                    datePurchased: Date(),
                    imageData: inputImage?.jpegData(compressionQuality: 0.8)
                )
                modelContext.insert(newItem)
                newSelectedIDs.insert(newItem.id)
                aiMatchedIDs.insert(newItem.id)
            }
        }

        try? modelContext.save()

        // Replace the previous scan's picks but keep anything the user selected by hand.
        selectedItemIDs = selectedItemIDs.subtracting(aiDetectedItemIDs).union(newSelectedIDs)
        aiDetectedItemIDs = aiMatchedIDs
    }
}
