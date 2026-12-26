import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Query private var items: [WardrobeItem]
    @Query private var outfits: [SavedOutfit]
    @Query private var trips: [Trip]
    @ObservedObject private var notificationManager = NotificationManager.shared
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    @AppStorage(BackupView.lastBackupKey) private var lastBackup: Double = 0
    @State private var showingResetAlert = false
    @State private var showingSampleDataAlert = false
    @State private var showingEditThresholds = false

    var body: some View {
        NavigationStack {
            Form {
                // Section 1: Currency & Regional Preferences
                Section {
                    NavigationLink {
                        CurrencySelectionView()
                    } label: {
                        HStack {
                            Label {
                                Text("Currency")
                            } icon: {
                                Image(systemName: "banknote")
                                    .foregroundStyle(.tint)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                if let flag = currencyManager.currentCurrency.flag {
                                    Text(flag)
                                }
                                Text("\(currencyManager.currentCurrency.code) (\(currencyManager.currentCurrency.symbol))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Currency")
                } footer: {
                    Text("Amounts keep their number when you switch. They are not converted.")
                }

                // Section 2: Daily Wear Logging Reminders
                Section {
                    Toggle("Daily Outfit Reminder", isOn: $notificationManager.isReminderEnabled)
                        .onChange(of: notificationManager.isReminderEnabled) { _, isEnabled in
                            if isEnabled && !notificationManager.isAuthorized {
                                requestNotifications()
                            }
                        }

                    if notificationManager.isReminderEnabled {
                        DatePicker(
                            "Reminder Time",
                            selection: $notificationManager.reminderTime,
                            displayedComponents: .hourAndMinute
                        )
                    }

                    Toggle("Forgotten Clothes", isOn: $notificationManager.isForgottenReminderEnabled)
                        .onChange(of: notificationManager.isForgottenReminderEnabled) { _, isEnabled in
                            if isEnabled && !notificationManager.isAuthorized {
                                requestNotifications()
                            }
                            notificationManager.refreshForgottenReminders(for: items)
                        }

                    if !notificationManager.isAuthorized && notificationManager.wantsNotifications {
                        Button(notificationManager.isDenied ? "Turn On Notifications in Settings" : "Allow Notifications") {
                            requestNotifications()
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text(notificationManager.wantsNotifications && notificationManager.isDenied
                         ? "Notifications are off for WearCost, so reminders can't be delivered."
                         : "A daily nudge to log what you wore, and a Saturday reminder about a piece you haven't worn in a while.")
                }

                // Section 3: What is Cost Per Wear (CPW) & Configurable Formula Thresholds
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total cost ÷ times worn")
                            .font(.headline)
                        Text("The more you wear something, the less each wear costs. Total cost is the price plus care, less anything you sold it for.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    ForEach([CPWUtilityTier.high, .moderate, .low], id: \.self) { tier in
                        TierRow(tier: tier)
                    }

                    Button {
                        showingEditThresholds = true
                    } label: {
                        HStack {
                            Label("Edit Tiers", systemImage: "slider.horizontal.3")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                } header: {
                    Text("Cost per Wear")
                } footer: {
                    Text("Set the cutoffs that suit your budget.")
                }

                // Section 4: Data Management & Testing
                Section {
                    NavigationLink {
                        BackupView()
                    } label: {
                        LabeledContent {
                            Text(BackupView.lastBackupText(lastBackup))
                        } label: {
                            Label("Backup and Export", systemImage: "externaldrive")
                        }
                    }

                    Button {
                        showingSampleDataAlert = true
                    } label: {
                        Label("Add Sample Wardrobe", systemImage: "square.and.arrow.down")
                    }
                    .confirmationDialog(
                        "Add a sample wardrobe?",
                        isPresented: $showingSampleDataAlert,
                        titleVisibility: .visible
                    ) {
                        Button("Add 10 Garments") {
                            loadSampleData()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Adds example garments and outfits with wear history alongside anything you already have.")
                    }

                    Button(role: .destructive) {
                        showingResetAlert = true
                    } label: {
                        Label("Delete All Data", systemImage: "trash")
                            .foregroundStyle(isEmpty ? Color.secondary : Color.tierLow)
                    }
                    .disabled(isEmpty)
                    .confirmationDialog(
                        "Delete all data?",
                        isPresented: $showingResetAlert,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Everything", role: .destructive) {
                            clearAllData()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Every garment, wear, saved outfit and trip is deleted. This can't be undone unless you have a backup.")
                    }
                } header: {
                    Text("Data")
                } footer: {
                    Text("Your wardrobe stays on this device. Only the Stylist goes online: it finds trip destinations with Apple Maps and gets the weather for them, or for your rough location, from Open-Meteo.")
                }
            }
            .safeAreaPadding(.top)
            .navigationTitle("Settings")
            .sheet(isPresented: $showingEditThresholds) {
                EditThresholdsSheet()
            }
            .onChange(of: scenePhase) { _, phase in
                // Picks up a permission changed in the Settings app.
                if phase == .active { notificationManager.checkAuthorizationStatus() }
            }
        }
    }

    private var isEmpty: Bool { items.isEmpty && outfits.isEmpty && trips.isEmpty }

    private func requestNotifications() {
        if notificationManager.isDenied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        } else {
            Task { _ = await notificationManager.requestAuthorization() }
        }
    }

    private func loadSampleData() {
        SampleData.insertSampleItems(into: modelContext)
    }

    private func clearAllData() {
        trips.forEach(modelContext.delete)
        outfits.forEach(modelContext.delete)
        items.forEach(modelContext.delete)
        try? modelContext.save()
    }
}
