import AIPlansBarCore
import SwiftUI

struct MenuBarLabelView: View {
    let provider: UsageProvider
    let weeklyPercent: Double?

    var body: some View {
        HStack(spacing: 4) {
            Image(ProviderInfo.brandImageName(self.provider))
                .resizable()
                .renderingMode(.template)
                .frame(width: 16, height: 16)
            Text(self.percentText)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
        }
    }

    private var percentText: String {
        guard let percent = self.weeklyPercent else { return "—" }
        return "\(Int(percent.rounded()))%"
    }
}
