#if os(iOS)
import SwiftUI

/// Settings of Pulsera on the watch, and the way to the watch's own settings.
struct WatchSettingsSection: View {
    @Environment(\.openURL) private var openURL
    @State private var couldNotOpen = false

    var body: some View {
        @Bindable var settings = SettingsStore.shared
        Section {
            Picker(L("Updates"), selection: $settings.value.pace) {
                Text(L("Every minute")).tag(WatchSettings.Pace.often)
                Text(L("Every 5 minutes")).tag(WatchSettings.Pace.balanced)
                Text(L("Every 15 minutes")).tag(WatchSettings.Pace.saving)
            }
            Toggle(L("Show activity rings"), isOn: $settings.value.showsRings)
            Toggle(L("Show steps"), isOn: $settings.value.showsSteps)
        } header: {
            Text(L("Pulsera on your watch"))
        } footer: {
            Text(L("Fewer updates save the watch's battery. In the background, the watch decides the exact time."))
        }
        AlertsSection()
        Section {
            Button {
                // Opens Apple's Watch app.
                openURL(URL(string: "itms-watchs://")!) { couldNotOpen = !$0 }
            } label: {
                Label(L("Open the Watch App"), systemImage: "arrow.up.forward.app")
            }
        } header: {
            Text(L("Watch settings"))
        } footer: {
            Text(L(couldNotOpen
                ? "The Watch app could not be opened. Open it from your Home Screen."
                : "Watch faces, brightness, sounds and notifications can only be changed in Apple's Watch app."))
        }
    }
}

private struct AlertsSection: View {
    var body: some View {
        @Bindable var alerts = AlertCenter.shared
        Section {
            Toggle(L("When the watch battery is low"), isOn: $alerts.announcesBattery)
            Toggle(L("When the move goal is reached"), isOn: $alerts.announcesGoal)
        } header: {
            Text(L("Notifications"))
        } footer: {
            Text(L(alerts.isDenied
                ? "Allow notifications for Pulsera in the Settings app first."
                : "They can come late, because the watch sends values from time to time."))
        }
    }
}
#endif
