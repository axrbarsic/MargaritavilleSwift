import Foundation

enum AppWorkMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case houseman
    case runner

    var id: String { rawValue }

    var title: String {
        switch self {
        case .houseman: "Houseman"
        case .runner: "Runner"
        }
    }
}
