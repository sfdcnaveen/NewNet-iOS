import AppIntents
import Foundation
import WidgetKit

struct RefreshConnectionIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Connection"
    static var description = IntentDescription("Refreshes the NewNet connection widget snapshot.")

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: "ConnectionWidget")
        return .result()
    }
}

struct RefreshDataIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Data Usage"
    static var description = IntentDescription("Refreshes the NewNet data cycle widget snapshot.")

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: "DataUsageWidget")
        return .result()
    }
}
