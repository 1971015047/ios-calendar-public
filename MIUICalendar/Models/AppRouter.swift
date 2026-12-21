import Foundation
import Observation

struct EventEditorContext: Identifiable {
    let id: UUID
    var event: CalendarEvent?
    var date: Date

    init(id: UUID = UUID(), event: CalendarEvent? = nil, date: Date) {
        self.id = id
        self.event = event
        self.date = date
    }
}

@MainActor
@Observable
final class AppRouter {
    var editorContext: EventEditorContext?
    var detailEvent: CalendarEvent?
    var showSearch = false
    var showSettings = false
    var showAbout = false

    func addEvent(on date: Date) {
        editorContext = EventEditorContext(date: date)
    }

    func edit(_ event: CalendarEvent) {
        editorContext = EventEditorContext(event: event, date: event.start)
    }
}
