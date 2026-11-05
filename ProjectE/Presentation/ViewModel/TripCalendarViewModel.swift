import Combine
import Foundation

protocol TripCalendarViewModelInput: ViewModelInput {
  func goToPreviousMonth()
  func goToNextMonth()
  func refreshToday()
}

protocol TripCalendarViewModelOutput: ViewModelOutput {
  var trip: Trip { get }
  var days: [CalendarDay] { get }
  var daysPublisher: AnyPublisher<[CalendarDay], Never> { get }
  var monthTitle: AnyPublisher<String, Never> { get }
  var yearTitle: AnyPublisher<String, Never> { get }
  var summaryText: String { get }
  var flightText: String { get }
  var weekdays: [(weekday: Int, symbol: String)] { get }
  func rangeState(for day: CalendarDay) -> CalendarDayCell.RangeState
}

typealias TripCalendarViewModelType = TripCalendarViewModelInput & TripCalendarViewModelOutput

final class TripCalendarViewModel: ViewModel, TripCalendarViewModelOutput {
  var daysPublisher: AnyPublisher<[CalendarDay], Never> { $days.eraseToAnyPublisher() }

  let trip: Trip

  @Published private(set) var days: [CalendarDay] = []
  @Published private(set) var currentMonth: Date

  private let calendar: Calendar

  private static let monthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.dateFormat = "MMMM"
    return formatter
  }()

  init(
    calendar: Calendar = .current,
    trip: Trip
  ) {
    self.trip = trip
    self.calendar = calendar
    self.currentMonth = calendar.startOfMonth(for: trip.startDate)
    rebuildDays()
  }

  var summaryText: String { TripFormatter.summary(trip, calendar: calendar) }
  var flightText: String { TripFormatter.calendarFlightText(trip) }

  var monthTitle: AnyPublisher<String, Never> {
    $currentMonth
      .map { Self.monthFormatter.string(from: $0) }
      .eraseToAnyPublisher()
  }

  /// 달력의 시작 요일부터 정렬된 요일 목록. `weekday`는 1(일) ~ 7(토).
  var weekdays: [(weekday: Int, symbol: String)] {
    let symbols = Self.monthFormatter.shortWeekdaySymbols ?? []
    guard symbols.count == 7 else { return [] }
    return (0..<7).map { offset in
      let weekday = (calendar.firstWeekday - 1 + offset) % 7 + 1
      return (weekday, symbols[weekday - 1])
    }
  }

  var yearTitle: AnyPublisher<String, Never> {
    $currentMonth
      .map { [calendar] month in "\(calendar.component(.year, from: month))" }
      .eraseToAnyPublisher()
  }

  /// 날짜가 바뀌었을 때(자정 경과 등) '오늘' 표시를 다시 계산한다.
  func refreshToday() {
    rebuildDays()
  }

  func rangeState(for day: CalendarDay) -> CalendarDayCell.RangeState {
    guard day.isInCurrentMonth else { return .none }
    let date = calendar.startOfDay(for: day.date)
    let start = calendar.startOfDay(for: trip.startDate)
    let end = calendar.startOfDay(for: trip.endDate)

    if start == end { return date == start ? .single : .none }
    if date == start { return .start }
    if date == end { return .end }
    return (date > start && date < end) ? .middle : .none
  }

  private func rebuildDays() {
    let startOfMonth = calendar.startOfMonth(for: currentMonth)
    guard let range = calendar.range(of: .day, in: .month, for: startOfMonth) else {
      days = []
      return
    }

    let firstWeekday = calendar.component(.weekday, from: startOfMonth)
    let leadingEmpty = (firstWeekday - calendar.firstWeekday + 7) % 7

    var result: [CalendarDay] = []
    let today = calendar.startOfDay(for: Date())

    for i in 0..<leadingEmpty {
      guard let date = calendar.date(byAdding: .day, value: -(leadingEmpty - i), to: startOfMonth) else { continue }
      let dayNumber = calendar.component(.day, from: date)
      result.append(CalendarDay(
        date: date,
        dayNumber: dayNumber,
        isInCurrentMonth: false,
        isToday: calendar.isDate(date, inSameDayAs: today)
      ))
    }

    for day in range {
      guard let date = calendar.date(byAdding: .day, value: day - 1, to: startOfMonth) else { continue }
      result.append(CalendarDay(
        date: date,
        dayNumber: day,
        isInCurrentMonth: true,
        isToday: calendar.isDate(date, inSameDayAs: today)
      ))
    }

    let trailing = max(0, 42 - result.count)
    for _ in 0..<trailing {
      guard let lastDate = result.last?.date,
            let date = calendar.date(byAdding: .day, value: 1, to: lastDate) else { continue }
      let dayNumber = calendar.component(.day, from: date)
      result.append(CalendarDay(
        date: date,
        dayNumber: dayNumber,
        isInCurrentMonth: false,
        isToday: calendar.isDate(date, inSameDayAs: today)
      ))
    }

    days = result
  }
}

private extension Calendar {
  func startOfMonth(for date: Date) -> Date {
    let components = dateComponents([.year, .month], from: date)
    return self.date(from: components) ?? date
  }
}

// MARK: - Input

extension TripCalendarViewModel: TripCalendarViewModelInput {
  func goToPreviousMonth() {
    guard let prev = calendar.date(byAdding: .month, value: -1, to: currentMonth) else { return }
    currentMonth = prev
    rebuildDays()
  }

  func goToNextMonth() {
    guard let next = calendar.date(byAdding: .month, value: 1, to: currentMonth) else { return }
    currentMonth = next
    rebuildDays()
  }
}
