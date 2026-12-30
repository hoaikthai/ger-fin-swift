enum ReportsRoute: Hashable {
    case overview
    case category(ReportSelection)
    case transactions(ReportSelection)
}
