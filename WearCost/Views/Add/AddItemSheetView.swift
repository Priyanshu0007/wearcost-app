import SwiftUI
import PhotosUI
import SwiftData

struct AddItemSheetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    @State private var name: String = ""
    @State private var category: GarmentCategory
    @State private var purchasePriceText: String
    @State private var purchaseDate: Date = Date()

    // PhotosPicker & Segmentation state
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var rawImageData: Data? = nil
    @State private var segmentedCutoutData: Data? = nil
    @State private var isSegmenting = false
    @State private var segmentationStatusMessage: String = ""
    @State private var showOriginalInstead = false
    @State private var segmentationFailed = false
    @State private var photoError: String? = nil

    // On-Device AI Scan & Suggestion state
    @State private var isAIScanning = false
    @State private var aiSuggestion: DetectedSingleGarmentResult? = nil
    @State private var aiSuggestionDismissed = false
    @State private var aiSuggestionApplied = false

    private let segmenter = ImageSegmenter()

    /// A purchase check passes on the price and category it was given.
    init(draft: GarmentDraft? = nil) {
        _category = State(initialValue: draft?.category ?? .tops)
        _purchasePriceText = State(initialValue: draft.map { $0.price.formatted(.number.grouping(.never)) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                // Section 1: Photo selection & Vision cutout synthesis
                Section {
                    photoPickerAndPreviewSection
                } header: {
                    Text("Photo")
                } footer: {
                    if rawImageData == nil {
                        Text("The background is removed on your device.")
                    }
                }

                // Section 2: On-Device AI Scan / Suggestion Card (Appears on User Approval)
                if isAIScanning {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Looking at your photo…")
                                    .font(.subheadline.weight(.semibold))
                                Text("Working out the name and category")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } else if let suggestion = aiSuggestion, !aiSuggestionDismissed {
                    Section {
                        aiSuggestionApprovalView(suggestion: suggestion)
                    } header: {
                        Text("Suggestion")
                    }
                }

                // Section 3: Garment metadata
                Section {
                    TextField("Name, e.g. Raw Denim Jacket", text: $name)
                        .autocorrectionDisabled()

                    Picker("Category", selection: $category) {
                        ForEach(GarmentCategory.allCases) { cat in
                            Label { Text(cat.rawValue) } icon: { cat.icon }
                                .tag(cat)
                        }
                    }
                } header: {
                    HStack {
                        Text("Details")
                        if aiSuggestionApplied {
                            Spacer()
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                Text("Filled in from photo")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                // Section 4: Purchase information
                Section("Purchase") {
                    HStack {
                        Text("Price")
                        Spacer()
                        TextField("0", text: $purchasePriceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Price")
                        Text(currencyManager.symbol)
                            .foregroundStyle(.secondary)
                    }

                    DatePicker("Date Purchased", selection: $purchaseDate, in: ...Date(), displayedComponents: .date)
                }

                // Section 5: Initial CPW preview
                if let price = parsedPrice, price > 0 {
                    Section("Cost per Wear") {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("First wear")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                Text(currencyManager.format(price))
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(thresholdManager.tier(for: price).color)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("After 10 wears")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                Text(currencyManager.format(price / 10.0))
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(thresholdManager.tier(for: price / 10.0).color)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("New Garment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        saveItem()
                    }
                    .disabled(!canSave)
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    await processSelectedPhoto(newItem)
                }
            }
        }
    }

    // MARK: - Photo Preview & Neural Engine Picker
    private var photoPickerAndPreviewSection: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    .frame(height: 220)

                if isSegmenting {
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(segmentationStatusMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                } else if let displayData = currentImageDataToDisplay, let image = UIImage(data: displayData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                        .frame(maxHeight: 200)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "tshirt")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("A photo makes it easier to spot")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 220)

            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $selectedPhotoItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    Label(
                        rawImageData == nil ? "Choose Photo" : "Change Photo",
                        systemImage: "photo.badge.plus"
                    )
                }
                .buttonStyle(TintedActionButtonStyle())

                if let data = rawImageData, let img = UIImage(data: data), !isAIScanning {
                    Button {
                        Task {
                            await analyzeGarmentWithAI(image: img)
                        }
                    } label: {
                        Label("Identify", systemImage: "sparkles")
                    }
                    .buttonStyle(TintedActionButtonStyle(fillsWidth: false))
                }
            }

            if let photoError {
                Label(photoError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.tierLow)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if segmentationFailed && rawImageData != nil {
                Label("Couldn't separate the garment, so the full photo will be used.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if segmentedCutoutData != nil {
                Toggle("Keep background", isOn: $showOriginalInstead)
                    .font(.subheadline)
            }
        }
    }

    // MARK: - AI Suggestion & Approval View
    private func aiSuggestionApprovalView(suggestion: DetectedSingleGarmentResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(suggestion.category.color.opacity(0.15))
                        .frame(width: 44, height: 44)
                    suggestion.category.icon
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(suggestion.category.color)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(suggestion.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    Text(suggestion.color.isEmpty
                         ? suggestion.category.rawValue
                         : "\(suggestion.category.rawValue), \(suggestion.color.lowercased())")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if aiSuggestionApplied {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Applied")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.tierHigh)
                }
            }

            if !aiSuggestionApplied {
                HStack(spacing: 10) {
                    Button {
                        applyAISuggestion(suggestion)
                    } label: {
                        Text("Use Suggestion")
                    }
                    .buttonStyle(TintedActionButtonStyle())

                    Button {
                        withAnimation {
                            aiSuggestionDismissed = true
                        }
                    } label: {
                        Text("Dismiss")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(minHeight: 44)
                            .padding(.horizontal, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func applyAISuggestion(_ suggestion: DetectedSingleGarmentResult) {
        withAnimation(.easeInOut(duration: 0.25)) {
            name = suggestion.name
            category = suggestion.category
            aiSuggestionApplied = true
        }

        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }

    private var currentImageDataToDisplay: Data? {
        if showOriginalInstead {
            return rawImageData
        }
        return segmentedCutoutData ?? rawImageData
    }

    private var parsedPrice: Double? {
        PriceInput.parse(purchasePriceText)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        parsedPrice != nil &&
        !isSegmenting
    }

    // MARK: - Vision & AI Processing Pipeline
    private func processSelectedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }

        isSegmenting = true
        segmentationStatusMessage = "Loading photo…"
        segmentationFailed = false
        photoError = nil
        aiSuggestion = nil
        aiSuggestionDismissed = false
        aiSuggestionApplied = false
        showOriginalInstead = false

        let data = try? await item.loadTransferable(type: Data.self)

        // A newer photo was picked while this one loaded; its own run takes over from here.
        guard selectedPhotoItem == item else { return }

        guard let data, let image = UIImage(data: data) else {
            isSegmenting = false
            photoError = "That photo couldn't be opened. Try another one."
            return
        }

        rawImageData = data
        segmentedCutoutData = nil
        segmentationStatusMessage = "Removing the background…"
        isAIScanning = true

        // Run foreground segmentation and garment analysis concurrently
        async let segmentationTask = segmenter.extractForegroundWithFallback(from: data)
        async let suggestionTask = OutfitAnalysisService.shared.analyzeSingleGarment(image: image)

        let segmentation = await segmentationTask
        guard selectedPhotoItem == item else { return }
        segmentedCutoutData = segmentation.data
        segmentationFailed = !segmentation.wasSegmented
        isSegmenting = false

        let suggestion = await suggestionTask
        guard selectedPhotoItem == item else { return }
        aiSuggestion = suggestion
        isAIScanning = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func analyzeGarmentWithAI(image: UIImage) async {
        isAIScanning = true
        aiSuggestionDismissed = false
        aiSuggestionApplied = false
        aiSuggestion = await OutfitAnalysisService.shared.analyzeSingleGarment(image: image)
        isAIScanning = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func saveItem() {
        guard let price = parsedPrice else { return }

        let finalImageData = showOriginalInstead ? rawImageData : (segmentedCutoutData ?? rawImageData)

        let newItem = WardrobeItem(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category.rawValue,
            purchasePrice: price,
            datePurchased: purchaseDate,
            imageData: finalImageData
        )

        modelContext.insert(newItem)
        try? modelContext.save()

        dismiss()
    }
}
