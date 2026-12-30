import SwiftUI

struct AppCalendarScope<Content: View>: View {
    let reader: LocalReader
    @ViewBuilder let content: Content

    var body: some View {
        let _ = reader.revision
        content.environment(\.calendar, reader.appCalendar())
    }
}
