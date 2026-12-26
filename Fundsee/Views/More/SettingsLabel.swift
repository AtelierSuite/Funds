import SwiftUI

struct SettingsLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            RoundRectIcon(systemImage: systemImage, color: color)
        }
    }
}
