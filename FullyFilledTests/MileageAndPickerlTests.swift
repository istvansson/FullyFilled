//
//  MileageAndPickerlTests.swift
//  FullyFilledTests
//
//  A pénzt és határidőt érintő logika tesztjei: osztrák Kilometergeld-tétel,
//  évi 30 000 km-es plafon, Fahrtenbuch-változásnapló, §57a-esedékesség
//  (jelenlegi 3-2-1 és a 2027-es 4-2-2-2-1 szabály).
//

import XCTest
import SwiftData
@testable import FullyFilled

@MainActor
final class MileageAndPickerlTests: XCTestCase {

    // MARK: - Segédek

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: Vehicle.self, FuelEntry.self, Reminder.self,
                 ServiceRecord.self, BusinessTrip.self, Expense.self,
            configurations: config)
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c.date(from: DateComponents(year: y, month: m, day: d))!
    }

    private func ymd(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func ym(_ d: Date?) -> String {
        guard let d else { return "nil" }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year!, c.month!)
    }

    private func trip(_ d: Date, km: Double, ret: Bool = false, rate: Double = 0.50) -> BusinessTrip {
        BusinessTrip(date: d, purpose: "Test", distanceKm: km, isReturn: ret, ratePerKm: rate)
    }

    // MARK: - Kilometergeld

    func testAustrianDefaultRateIs050() {
        XCTAssertEqual(MileageRules.defaultRateAT, 0.50, accuracy: 0.0001)
        XCTAssertEqual(trip(Date(), km: 1).ratePerKm, 0.50, accuracy: 0.0001)
    }

    func testRateDependsOnTripDate() {
        XCTAssertEqual(MileageRules.rateAT(for: date(2024, 12, 31)), 0.42, accuracy: 0.0001)
        XCTAssertEqual(MileageRules.rateAT(for: date(2025, 1, 1)), 0.50, accuracy: 0.0001)
    }

    func testReturnTripDoublesDistanceAndAmount() {
        let t = trip(date(2026, 6, 25), km: 185, ret: true)
        XCTAssertEqual(t.billableDistanceKm, 370, accuracy: 0.001)
        XCTAssertEqual(t.deductibleAmount, 185.0, accuracy: 0.001)
    }

    func testAnnualCapCountsOnlyThatYear() {
        let trips = [
            trip(date(2026, 3, 1), km: 20_000),
            trip(date(2026, 9, 1), km: 5_250, ret: true),   // 10 500 elszámolható
            trip(date(2025, 12, 31), km: 9_000)             // másik év, nem számít
        ]
        XCTAssertEqual(MileageRules.billableKm(in: 2026, trips: trips), 30_500, accuracy: 0.001)
        XCTAssertEqual(MileageRules.kmOverCap(in: 2026, trips: trips), 500, accuracy: 0.001)
        XCTAssertEqual(MileageRules.kmOverCap(in: 2025, trips: trips), 0, accuracy: 0.001)
    }

    // MARK: - Fahrtenbuch

    func testChangeLogRecordsOnlyRealChanges() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let t = trip(Date(), km: 50)
        ctx.insert(t)

        var log = TripChangeLog(trip: t)
        log.track("purpose", "Kundentermin", "Kundentermin")         // nincs változás
        log.track("partner", "", "Müller | Logistik")                // a | elválasztót cseréljük
        log.track("odoEnd", "183500", "183520")
        log.commit()

        XCTAssertEqual(t.changeLog.count, 2)
        XCTAssertTrue(t.wasEdited)
        let first = try XCTUnwrap(TripChangeLog.parse(t.changeLog[0]))
        XCTAssertEqual(first.field, "partner")
        XCTAssertEqual(first.old, "")
        XCTAssertEqual(first.new, "Müller / Logistik")
        XCTAssertNotNil(first.date)
    }

    func testLateEntryFlag() {
        let t = trip(Date().addingTimeInterval(-10 * 86_400), km: 10)
        XCTAssertTrue(t.isLateEntry, "10 nappal később rögzítve → utólagos")
        let fresh = trip(Date().addingTimeInterval(-2 * 86_400), km: 10)
        XCTAssertFalse(fresh.isLateEntry)
    }

    // MARK: - §57a jelenlegi szabály (3-2-1)

    func testCurrentRuleDueYears() {
        XCTAssertEqual(Array(PickerlRules.dueYears(.current).prefix(4)), [3, 5, 6, 7])
        XCTAssertEqual(Array(PickerlRules.dueYears(.reform2027).prefix(6)), [4, 6, 8, 10, 11, 12])
    }

    func testCurrentRuleGracePeriodAndEarliest() {
        let due = date(2024, 3, 1)
        XCTAssertEqual(ym(PickerlRules.earliest(forDue: due, regime: .current)), "2024-02")
        XCTAssertEqual(ymd(PickerlRules.lastValidDay(forDue: due, regime: .current)), "2024-07-31")
    }

    func testNextDueStaysDuringGraceThenAdvances() {
        let firstReg = date(2021, 3, 15)
        // 2024 júniusában még a 2024-03-as vizsga a „következő" (türelmi idő július végéig)
        XCTAssertEqual(ym(PickerlRules.nextDue(firstRegistration: firstReg,
                                               reference: date(2024, 6, 15), regime: .current)), "2024-03")
        // augusztusban már a 2. vizsga (5. év) jön
        XCTAssertEqual(ym(PickerlRules.nextDue(firstRegistration: firstReg,
                                               reference: date(2024, 8, 1), regime: .current)), "2026-03")
    }

    // MARK: - §57a novella (4-2-2-2-1, 2027-05-19-től)

    func testReformHasNoGraceAndFourMonthsEarly() {
        let due = date(2027, 9, 1)
        XCTAssertEqual(ym(PickerlRules.earliest(forDue: due, regime: .reform2027)), "2027-05")
        XCTAssertEqual(ymd(PickerlRules.lastValidDay(forDue: due, regime: .reform2027)), "2027-09-30")
    }

    func testEvaluateBeforeReformUsesCurrentRule() {
        let r = PickerlRules.evaluate(firstRegistration: date(2021, 3, 1), reference: date(2026, 11, 9))
        XCTAssertTrue(r.fallsBeforeReform)
        XCTAssertEqual(ym(r.current), "2027-03")
        XCTAssertEqual(ym(r.suggested), "2027-03")
    }

    func testEvaluateAfterReformSuggestsEarlierDate() {
        // Jelenlegi szabály: 2025-08, majd 2027-08 (már a novella után).
        // Novella: 2026-08 (lejárt), majd 2028-08. Biztonsági okból a korábbit javasoljuk.
        let r = PickerlRules.evaluate(firstRegistration: date(2022, 8, 10), reference: date(2026, 11, 9))
        XCTAssertFalse(r.fallsBeforeReform)
        XCTAssertEqual(ym(r.current), "2027-08")
        XCTAssertEqual(ym(r.reform), "2028-08")
        XCTAssertEqual(ym(r.suggested), "2027-08")
    }
}
