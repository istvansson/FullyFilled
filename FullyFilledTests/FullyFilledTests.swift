//
//  FullyFilledTests.swift
//  FullyFilledTests
//
//  Valódi egység-tesztek a kritikus számítási logikára:
//  fogyasztás (teli-tankos horgonyzás), km-becslés, CSV kör, formázók.
//

import XCTest
import SwiftData
@testable import FullyFilled

@MainActor
final class FullyFilledTests: XCTestCase {

    // MARK: - Segédek

    /// Memóriabeli SwiftData-konténer (nem ír lemezre).
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: Vehicle.self, FuelEntry.self, Reminder.self,
                 ServiceRecord.self, BusinessTrip.self, Expense.self,
            configurations: config)
    }

    private func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: .now)!
    }

    @discardableResult
    private func addEntry(_ v: Vehicle, ctx: ModelContext, date: Date,
                          km: Int, liters: Double, price: Double = 1.7,
                          full: Bool = true) -> FuelEntry {
        let e = FuelEntry(date: date, km: km, liters: liters,
                          pricePerLiter: price, fullTank: full, station: "Test")
        ctx.insert(e)
        e.vehicle = v
        return e
    }

    // MARK: - Fogyasztás: teli-tanktól teli-tankig

    func testConsumptionSimpleFullToFull() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        addEntry(v, ctx: ctx, date: day(-10), km: 1000, liters: 40)
        let e2 = addEntry(v, ctx: ctx, date: day(-5), km: 1500, liters: 30)
        // 30 l / 500 km * 100 = 6.0
        XCTAssertEqual(v.consumption(for: e2) ?? -1, 6.0, accuracy: 0.001)
    }

    func testConsumptionWithPartialFillSummed() throws {
        // A részleges tankolás litere beleszámít a következő TELI tank szakaszába.
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        addEntry(v, ctx: ctx, date: day(-20), km: 1000, liters: 40)                 // teli
        let part = addEntry(v, ctx: ctx, date: day(-12), km: 1300, liters: 20, full: false) // részleges
        let full = addEntry(v, ctx: ctx, date: day(-4),  km: 1500, liters: 30)      // teli
        // (20 + 30) / 500 * 100 = 10.0 — az előző TELI tanktól mérve
        XCTAssertEqual(v.consumption(for: full) ?? -1, 10.0, accuracy: 0.001)
        // Részleges bejegyzésre nem értelmezett
        XCTAssertNil(v.consumption(for: part))
    }

    func testConsumptionFirstEntryIsNil() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        let e1 = addEntry(v, ctx: ctx, date: day(-3), km: 1000, liters: 40)
        XCTAssertNil(v.consumption(for: e1))
    }

    // MARK: - Becslések

    func testAvgDailyKmAndEstimatedCurrentKm() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        addEntry(v, ctx: ctx, date: day(-14), km: 1000, liters: 40)
        addEntry(v, ctx: ctx, date: day(-4),  km: 1500, liters: 35)
        // 500 km / 10 nap = 50 km/nap
        XCTAssertEqual(v.avgDailyKm ?? -1, 50, accuracy: 0.01)
        // Utolsó (1500 km, 4 napja) + 4×50 = 1700
        XCTAssertEqual(v.estimatedCurrentKm, 1700)
    }

    func testAvgDailyKmNeedsTwoEntries() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        addEntry(v, ctx: ctx, date: day(-3), km: 1000, liters: 40)
        XCTAssertNil(v.avgDailyKm)
    }

    // MARK: - CSV export → parse kör

    func testCSVRoundtrip() throws {
        let c = try makeContainer(); let ctx = c.mainContext
        let v = Vehicle(name: "T", trim: "", fuelKind: "Petrol", plate: "T-1", km: 0, colorHex: "000000")
        ctx.insert(v)
        addEntry(v, ctx: ctx, date: day(-10), km: 1000, liters: 40.5, price: 1.689)
        addEntry(v, ctx: ctx, date: day(-2),  km: 1480, liters: 33.2, price: 1.721, full: false)

        let csv = FuelCSV.export(v)
        let parsed = FuelCSV.parse(csv)

        XCTAssertNil(parsed.errorKey)
        XCTAssertEqual(parsed.rows.count, 2)
        XCTAssertEqual(parsed.skipped, 0)
        let kms = Set(parsed.rows.map(\.km))
        XCTAssertEqual(kms, [1000, 1480])
        let partial = parsed.rows.first { $0.km == 1480 }
        XCTAssertEqual(partial?.fullTank, false)
        XCTAssertEqual(partial?.liters ?? 0, 33.2, accuracy: 0.001)
    }

    func testCSVParsesEUFormat() throws {
        // Pontosvessző-elválasztó, vesszős tizedes, magyar fejléc, dd.MM.yyyy dátum
        let csv = """
        Dátum;Km;Liter;Egységár;Összeg;Teli;Kút
        18.11.2025;184870;42,1;1,689;71,11;igen;OMV
        """
        let r = FuelCSV.parse(csv)
        XCTAssertNil(r.errorKey)
        XCTAssertEqual(r.rows.count, 1)
        let row = try XCTUnwrap(r.rows.first)
        XCTAssertEqual(row.km, 184870)
        XCTAssertEqual(row.liters, 42.1, accuracy: 0.001)
        XCTAssertEqual(row.pricePerLiter, 1.689, accuracy: 0.0001)
        XCTAssertTrue(row.fullTank)
    }

    // MARK: - Formázók

    func testCO2Formatting() {
        XCTAssertEqual(Fmt.co2Kg(0), "0 kg")
        XCTAssertEqual(Fmt.co2Kg(12.34), "12.3 kg")
        XCTAssertEqual(Fmt.co2Kg(141), "141 kg")
        XCTAssertEqual(Fmt.co2Kg(1500), "1.50 t")
    }
}
