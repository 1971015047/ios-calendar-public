import XCTest
@testable import MIUICalendar

@MainActor
final class CalendarMotionTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        CalendarMath.date(year: y, month: m, day: d)!
    }

    func testOpeningNovemberKeepsTwentiethAcrossRoundTrip() {
        let model = CalendarViewModel(now: date(2026, 12, 20))
        model.setMode(.year)
        model.showMonth(11)
        XCTAssertEqual(model.mode, .month)
        XCTAssertEqual(model.selectedDayKey, 20261120)
        model.setMode(.year)
        model.setMode(.month)
        XCTAssertEqual(model.selectedDayKey, 20261120)
    }

    func testShortMonthAndLeapDayClampWithoutOverflow() {
        let model = CalendarViewModel(now: date(2028, 1, 31))
        model.showMonth(2)
        XCTAssertEqual(model.selectedDayKey, 20280229)
        model.showMonth(2, year: 2027)
        XCTAssertEqual(model.selectedDayKey, 20270228)
    }

    func testFoldEndsOnSelectedWeekForEveryDay() {
        for year in [2026, 2027] {
            let context = YearContextBuilder.build(year: year)
            for month in context.months {
                for (i, week) in month.weeks.prefix(month.visibleRows).enumerated() {
                    for cell in week where cell.month == month.month {
                        let fold = CalendarFold(month: month, dayKey: cell.dayKey)
                        XCTAssertEqual(fold.selectedRow, i)
                        XCTAssertEqual(fold.height(1), fold.rowHeight)
                        XCTAssertEqual(fold.offset(1), -CGFloat(i) * fold.rowHeight)
                        XCTAssertEqual(fold.height(0), CGFloat(month.visibleRows) * fold.rowHeight)
                        XCTAssertEqual(fold.progress(compact: false, translation: -fold.travel / 2), 0.5)
                    }
                }
            }
        }
    }

    func testReleaseThresholdProjectionAndLimits() {
        let month = YearContextBuilder.build(year: 2026).month(12)!
        let fold = CalendarFold(month: month, dayKey: 20261220)
        XCTAssertEqual(fold.selectedRow, 2)
        XCTAssertEqual(fold.progress(compact: true, translation: -90), 1)
        XCTAssertEqual(fold.progress(compact: false, translation: 90), 0)
        XCTAssertFalse(fold.endState(compact: false, translation: -20, projected: -22))
        XCTAssertTrue(fold.endState(compact: false, translation: -25, projected: -150))
        XCTAssertTrue(fold.endState(compact: true, translation: 16, projected: 16))
        XCTAssertFalse(fold.endState(compact: true, translation: 85, projected: 90))
    }

    func testFoldedWeekCanCrossYearAndResetsOnModeChange() {
        let model = CalendarViewModel(now: date(2026, 12, 31))
        model.agendaExpanded = true
        model.shiftWeek(1)
        XCTAssertEqual(model.selectedDayKey, 20270107)
        XCTAssertEqual(model.displayedMonthNumber, 1)
        XCTAssertTrue(model.agendaExpanded)
        for mode in [CalendarMode.week, .day, .year, .month, .week, .month] {
            model.setMode(mode)
            XCTAssertEqual(model.mode, mode)
            XCTAssertEqual(model.selectedDayKey, 20270107)
            XCTAssertFalse(model.agendaExpanded)
        }
    }

    func testScrubbingClampsOutsideBarAndHonorsBoundaries() {
        let points: [CGFloat] = [-200, 0, 89, 90, 170, 180, 269, 270, 359, 500]
        XCTAssertEqual(points.map { CalendarScrub.index(at: $0, width: 360) },
                       [0, 0, 0, 1, 1, 2, 2, 3, 3, 3])
    }

    func testYearGridHitTestingAtEveryCellAndBoundary() {
        let context = YearContextBuilder.build(year: 2026)
        var count = 0
        for month in context.months {
            for (row, week) in month.weeks.prefix(month.visibleRows).enumerated() {
                for (column, day) in week.enumerated() {
                    let point = CGPoint(x: column * 15 + 7, y: 17 + row * 16 + 7)
                    let result = MiniMonthLayout.date(at: point, width: 105, month: month, year: 2026)
                    if day.month == month.month {
                        XCTAssertEqual(result, day.date)
                        count += 1
                    } else {
                        XCTAssertNil(result)
                    }
                }
            }
            for point in [CGPoint.zero, CGPoint(x: 105, y: 20), CGPoint(x: 15, y: 120)] {
                XCTAssertNil(MiniMonthLayout.date(at: point, width: 105, month: month, year: 2026))
            }
        }
        XCTAssertEqual(count, 365)
    }

    func testYearZoomUsesActualGridCenterIncludingScroll() {
        for width: CGFloat in [320, 390, 430] {
            let grid = YearGridLayout(size: CGSize(width: width, height: 800))
            XCTAssertEqual(grid.center(month: 2, origin: 0).x, width / 2, accuracy: 0.01)
            XCTAssertEqual(grid.center(month: 1, origin: 0).x + grid.center(month: 12, origin: 0).x,
                           width, accuracy: 0.01)
            for month in 1...12 {
                let point = grid.center(month: month, origin: 0)
                XCTAssertEqual(grid.center(month: month, origin: -83).y, point.y - 83)
                XCTAssertEqual(point.y, CGFloat((month - 1) / 3) * 178 + 84)
            }
        }
    }

    func testAdjustableMonthControlReachesEveryDateAndClampsWeeks() {
        for year in [2026, 2028] {
            let context = YearContextBuilder.build(year: year)
            var count = 0
            for month in context.months {
                let days = MiniMonthLayout.dates(month: month, year: year)
                count += days.count
                for i in days.indices {
                    XCTAssertEqual(days[i], date(year, month.month, i + 1))
                    for offset in [-7, -1, 1, 7] {
                        let index = MiniMonthLayout.index(i, offset: offset, count: days.count)
                        XCTAssertTrue(days.indices.contains(index))
                        XCTAssertEqual(index, min(days.count - 1, max(0, i + offset)))
                    }
                }
            }
            XCTAssertEqual(count, year == 2028 ? 366 : 365)
        }
    }
}
