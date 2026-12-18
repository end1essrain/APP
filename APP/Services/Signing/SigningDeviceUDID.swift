import Foundation

enum SigningDeviceUDID {
    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    static func isValid(_ raw: String) -> Bool {
        let value = normalized(raw)
        guard !value.isEmpty else { return false }
        let modern = value.range(of: "^[0-9A-F]{8}-[0-9A-F]{16}$", options: .regularExpression) != nil
        let legacy = value.range(of: "^[0-9A-F]{40}$", options: .regularExpression) != nil
        return modern || legacy
    }

    /// Reads the UDID embedded in this app's own provisioning profile.
    /// A single-device profile is required because a profile containing
    /// multiple devices does not identify which device is currently running.
    static func embeddedProvisionedDeviceUDID() -> String? {
        let profileURL = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: profileURL),
              let metadata = try? SigningParser.profile(data: data),
              metadata.provisionedDevices.count == 1,
              let udid = metadata.provisionedDevices.first else {
            return nil
        }

        let value = normalized(udid)
        return isValid(value) ? value : nil
    }
}
