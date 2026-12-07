import Foundation

public struct FlowSettings: Codable, Equatable, Sendable {
    public fileprivate(set) var focusMinutes = DurationPreset.short.rawValue
    public fileprivate(set) var breakMinutes = DurationPreset.short.breakMinutes
    public fileprivate(set) var isCustom = false
    public fileprivate(set) var isMuted = false
    public fileprivate(set) var capsuleAnchor: CapsuleAnchor?

    public var preset: DurationPreset? {
        guard !isCustom, let preset = DurationPreset(rawValue: focusMinutes),
              breakMinutes == preset.breakMinutes else { return nil }
        return preset
    }
}

@MainActor public final class SettingsStore {
    private let defaults: UserDefaults
    private let key = "flow.settings.v1"
    public private(set) var value: FlowSettings

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        value = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FlowSettings.self, from: $0) }
            ?? FlowSettings()
        value.focusMinutes = min(180, max(1, value.focusMinutes))
        value.breakMinutes = min(60, max(1, value.breakMinutes))
        if value.preset == nil { value.isCustom = true }
    }

    public func use(_ preset: DurationPreset) {
        value.focusMinutes = preset.rawValue
        value.breakMinutes = preset.breakMinutes
        value.isCustom = false
        persist()
    }

    public func customize(focus: Int, rest: Int) {
        value.focusMinutes = min(180, max(1, focus))
        value.breakMinutes = min(60, max(1, rest))
        value.isCustom = true
        persist()
    }

    public func setMuted(_ muted: Bool) {
        value.isMuted = muted
        persist()
    }

    public func setAnchor(_ anchor: CapsuleAnchor) {
        value.capsuleAnchor = anchor
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
