// Launch arguments that preselect a document, mode and page in ReaderLab or request the measurement report.
import Foundation

struct LabLaunchOptions: Sendable, Equatable {
    var documentIndex: Int?
    var mode: ReadingMode?
    var pageIndex: Int?
    var writesReport = false

    static func fromLaunchArguments(_ defaults: UserDefaults = .standard) -> LabLaunchOptions {
        LabLaunchOptions(
            documentIndex: defaults.object(forKey: "LabDocument") as? Int ?? Int(defaults.string(forKey: "LabDocument") ?? ""),
            mode: defaults.string(forKey: "LabMode").flatMap(ReadingMode.init(rawValue:)),
            pageIndex: defaults.object(forKey: "LabPage") as? Int ?? Int(defaults.string(forKey: "LabPage") ?? ""),
            writesReport: defaults.bool(forKey: "LabReport")
        )
    }
}
