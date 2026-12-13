# FullyFilled

iOS app for tracking fuel, vehicle costs and business mileage, built for drivers in Austria, Germany and Switzerland.

> Status: in development, not yet on the App Store.

## Features
- Fuel log with consumption and cost statistics
- Expense log and receipt photos
- Business mileage log (Fahrtenbuch): odometer start/end, business partner, change log, PDF export
- Kilometergeld rates per country, with the yearly 30,000 km limit for Austria
- §57a "Pickerl" inspection calculator, including the 2027 rule change
- Reminders for inspection and vignette
- iCloud sync across devices (SwiftData + CloudKit)
- Freemium model with StoreKit 2
- Localized into 19 languages

## Tech
Swift · SwiftUI · SwiftData · CloudKit · StoreKit 2 · Swift Charts · XCTest

Minimum iOS: 17.6

## Tests
`FullyFilledTests` covers the mileage rules and the Pickerl calculator (rates by date, round trips, yearly limit, change log, inspection intervals before and after the 2027 reform).

## Running
Open `FullyFilled.xcodeproj` in Xcode and run the `FullyFilled` scheme. iCloud sync needs a signed build with the iCloud container `iCloud.com.lakatos.fullyfilled`.
