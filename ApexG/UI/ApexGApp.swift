import SwiftUI

@main
public struct ApexGApp: App {
    @StateObject private var settings: ApexSettings
    @StateObject private var coordinator: ApexTelemetryCoordinator
    @Environment(\.scenePhase) private var scenePhase

    public init() {
        let appSettings = ApexSettings()
        _settings = StateObject(wrappedValue: appSettings)
        _coordinator = StateObject(wrappedValue: ApexTelemetryCoordinator(settings: appSettings))
    }

    public var body: some Scene {
        WindowGroup {
            ApexCockpitView(coordinator: coordinator, settings: settings)
                .onAppear {
                    coordinator.startMotionOnly()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    coordinator.handleScenePhase(newPhase)
                }
        }
    }
}
