import SwiftUI
import WidgetKit

@main
struct NewNetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        ConnectionWidget()
        SpeedTestWidget()
        DataUsageWidget()
    }
}
