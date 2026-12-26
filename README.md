<p align="center"><img src="docs/images/icon.png" width="120" alt="WearCost app icon"></p>

# WearCost

Find out what your clothes really cost. WearCost divides what you paid for each garment by how many times you've worn it, so a ₹4,250 pair of chinos worn 52 times costs ₹81.73 a wear, and falling.

<p align="center">
  <img src="docs/images/wardrobe.png" width="30%" alt="Wardrobe grid with cost per wear for each garment">
  <img src="docs/images/stylist.png" width="30%" alt="Stylist suggesting an outfit for mild weather">
  <img src="docs/images/analytics.png" width="30%" alt="Analytics with overall cost per wear and utility tiers">
</p>

## Features

- **Wardrobe:** add garments with a photo, price and purchase date. The background is removed on device, and the name and category can be suggested from the photo.
- **Daily log:** log everything you wore in one go, from a saved outfit, or by matching an outfit photo to your wardrobe.
- **Calendar:** a diary of what you wore each day, where you can fill in days you missed.
- **Stylist:** a daily outfit that suits the weather and favours the pieces that gain most from another wear.
- **Should I buy this?** Enter a price to see how many wears it needs, judged by how often you wear similar pieces.
- **Lookbook:** save outfits and log them again in one tap.
- **Trips:** a packing list from your own wardrobe, based on the forecast for your destination.
- **Year in review:** a year of wears in one picture to share, without any prices on it.
- **Analytics:** price against wears, most and least worn pieces, and spending by category.
- **Care costs:** cleaning, repairs and alterations count towards what a garment really costs.
- **Sold and donated:** what you got back comes off the cost, and past garments keep their history.
- **Your currency, your cutoffs:** set what counts as good value per wear.
- **Backup and export:** save everything, photos included, to one file and restore it later, or export a spreadsheet.
- **Forgotten clothes:** see what you haven't worn for a while, hide what's out of season, and get a weekly reminder.
- **Reminders, Siri and Shortcuts** for logging.

Your wardrobe is stored only on your device. There is no account and no tracking. Weather is the only thing the app looks up online.

## Requirements

- Xcode 27 or later
- iOS 27 or later
- Optional: a device with Apple Intelligence. Without it, photo recognition uses Vision and outfit advice uses built-in text.

## Getting started

```sh
git clone git@github.com:Priyanshu0007/wearcost-app.git
cd wearcost-app
open WearCost.xcodeproj
```

Choose the **WearCost (Dev)** scheme and a simulator, then run. To explore with example data, go to **Settings > Add Sample Wardrobe**.

| Scheme | App name | Icon | Bundle id |
| --- | --- | --- | --- |
| WearCost (Dev) | WearCost Dev | Orange | ends in `.dev` |
| WearCost (Prod) | WearCost | Teal | no suffix |

The two install side by side and keep separate data.

To run on a device, select your team under **Signing & Capabilities** and replace the placeholder bundle id.

### Tests

```sh
xcodebuild -project WearCost.xcodeproj -scheme "WearCost (Dev)" \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

### Weather

The Stylist gets its forecast from [Open-Meteo](https://open-meteo.com), which needs no key or paid Apple account. The app sends it a location rounded to about 10 km. The free service is for non-commercial use: an app with ads, subscriptions or a price needs a paid Open-Meteo plan or Apple's WeatherKit.

## Project structure

```
WearCost/
├── Models/          Garments, wear logs, saved outfits
├── Services/        Stylist, photo analysis, weather, currency, tiers, reminders
├── Vision/          Background removal
├── Intents/         Siri and Shortcuts
├── Views/           One folder per screen, plus Shared/ for the design system
└── PreviewContent/  Sample wardrobe
WearCostTests/       Unit tests
```

Built with SwiftUI, SwiftData, Swift Charts, Vision, Foundation Models and App Intents. No third-party packages.

Conventions and known gotchas for contributors and coding agents are in [AGENTS.md](AGENTS.md).
