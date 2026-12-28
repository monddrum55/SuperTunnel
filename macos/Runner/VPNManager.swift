import Foundation
import NetworkExtension
import Security

@MainActor
final class SuperTunnelVPNManager {

    static let shared = SuperTunnelVPNManager()

    private let manager = NEVPNManager.shared()

    private let keychainService =
        "net.supertunnel.client.vpn"

    private let keychainAccount =
        "temporary-vpn-password"

    private var operationInProgress = false

    private init() {}

    // ========================================================
    // ERRORS
    // ========================================================

    enum VPNError: LocalizedError {

        case invalidConfiguration

        case operationInProgress

        case connectionFailed

        case connectionTimeout

        case disconnectTimeout

        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {

            case .invalidConfiguration:
                return "Invalid VPN configuration."

            case .operationInProgress:
                return "A VPN operation is already running."

            case .connectionFailed:
                return "macOS could not establish the VPN connection."

            case .connectionTimeout:
                return "VPN connection timed out."

            case .disconnectTimeout:
                return "VPN disconnection timed out."

            case .keychain(let code):
                return "Unable to access VPN Keychain credentials (\(code))."
            }
        }
    }

    // ========================================================
    // KEYCHAIN
    // ========================================================

    private var keychainQuery: [String: Any] {
        return [
            kSecClass as String:
                kSecClassGenericPassword,

            kSecAttrService as String:
                keychainService,

            kSecAttrAccount as String:
                keychainAccount,

            kSecUseDataProtectionKeychain as String:
                true
        ]
    }

    private func savePassword(
        _ password: String
    ) throws -> Data {

        guard let passwordData = password.data(
            using: .utf8
        ) else {
            throw VPNError.invalidConfiguration
        }

        let query = keychainQuery

        let attributes: [String: Any] = [
            kSecValueData as String:
                passwordData
        ]

        var status = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )

        if status == errSecItemNotFound {

            var newItem = query

            newItem[kSecValueData as String] =
                passwordData

            newItem[kSecAttrAccessible as String] =
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

            status = SecItemAdd(
                newItem as CFDictionary,
                nil
            )
        }

        guard status == errSecSuccess else {
            throw VPNError.keychain(status)
        }

        var referenceQuery = query

        referenceQuery[
            kSecReturnPersistentRef as String
        ] = true

        referenceQuery[
            kSecMatchLimit as String
        ] = kSecMatchLimitOne

        var result: CFTypeRef?

        let referenceStatus = SecItemCopyMatching(
            referenceQuery as CFDictionary,
            &result
        )

        guard referenceStatus == errSecSuccess,
              let reference = result as? Data
        else {
            throw VPNError.keychain(referenceStatus)
        }

        return reference
    }

    private func deletePassword() throws {

        let status = SecItemDelete(
            keychainQuery as CFDictionary
        )

        guard status == errSecSuccess ||
              status == errSecItemNotFound
        else {
            throw VPNError.keychain(status)
        }
    }

    // ========================================================
    // LOAD VPN PREFERENCES
    // ========================================================

    private func loadPreferences() async throws {
        try await manager.loadFromPreferences()
    }

    // ========================================================
    // CONNECT
    // ========================================================

    func connect(
        hostname: String,
        remoteId: String,
        username: String,
        password: String
    ) async throws {

        guard !operationInProgress else {
            throw VPNError.operationInProgress
        }

        operationInProgress = true

        defer {
            operationInProgress = false
        }

        guard hostname == remoteId,
              hostname.range(
                of: #"^[a-z0-9-]+\.supertunnel\.net$"#,
                options: .regularExpression
              ) != nil,
              username.range(
                of: #"^st-[a-f0-9]{32}$"#,
                options: .regularExpression
              ) != nil,
              password.range(
                of: #"^[a-f0-9]{48}$"#,
                options: .regularExpression
              ) != nil
        else {
            throw VPNError.invalidConfiguration
        }

        try await loadPreferences()

        switch manager.connection.status {

        case .connected,
             .connecting,
             .reasserting,
             .disconnecting:

            throw VPNError.operationInProgress

        default:
            break
        }

        do {

            let passwordReference =
                try savePassword(password)

            let configuration =
                NEVPNProtocolIKEv2()

            // Server identity

            configuration.serverAddress = hostname

            configuration.remoteIdentifier = remoteId

            // EAP username/password authentication

            configuration.username = username

            configuration.passwordReference =
                passwordReference

            configuration.authenticationMethod = .none

            configuration.useExtendedAuthentication = true

            // Connection behavior

            configuration.disconnectOnSleep = false

            configuration.disableMOBIKE = false

            configuration.deadPeerDetectionRate = .medium

            // IKE security parameters matching fr01

            configuration.ikeSecurityAssociationParameters
                .encryptionAlgorithm = .algorithmAES256

            configuration.ikeSecurityAssociationParameters
                .integrityAlgorithm = .SHA256

            configuration.ikeSecurityAssociationParameters
                .diffieHellmanGroup = .group14

            // Child SA parameters matching fr01

            configuration.childSecurityAssociationParameters
                .encryptionAlgorithm = .algorithmAES256

            configuration.childSecurityAssociationParameters
                .integrityAlgorithm = .SHA256

            configuration.enablePFS = false

            // Configure native macOS VPN

            manager.localizedDescription =
                "SuperTunnel"

            manager.protocolConfiguration =
                configuration

            manager.isEnabled = true

            manager.isOnDemandEnabled = false

            // Save configuration.
            // macOS may request user approval here.

            try await manager.saveToPreferences()

            // Refresh the system configuration
            // before starting the VPN.

            try await manager.loadFromPreferences()

            try manager.connection.startVPNTunnel()

            try await waitUntilConnected()

        } catch {

            manager.connection.stopVPNTunnel()

            try? deletePassword()

            throw error
        }
    }

    // ========================================================
    // WAIT FOR CONNECTED STATE
    // ========================================================

    private func waitUntilConnected() async throws {

        var startedConnecting = false

        for attempt in 0..<120 {

            let status = manager.connection.status

            switch status {

            case .connected:
                return

            case .connecting, .reasserting:
                startedConnecting = true

            case .disconnected, .invalid:

                if startedConnecting || attempt > 10 {
                    throw VPNError.connectionFailed
                }

            case .disconnecting:
                throw VPNError.connectionFailed

            @unknown default:
                throw VPNError.connectionFailed
            }

            try await Task.sleep(
                nanoseconds: 500_000_000
            )
        }

        throw VPNError.connectionTimeout
    }

    // ========================================================
    // DISCONNECT
    // ========================================================

    func disconnect() async throws {

        guard !operationInProgress else {
            throw VPNError.operationInProgress
        }

        operationInProgress = true

        defer {
            operationInProgress = false
        }

        try await loadPreferences()

        let status = manager.connection.status

        if status != .disconnected &&
            status != .invalid {

            manager.connection.stopVPNTunnel()

            try await waitUntilDisconnected()
        }

        try deletePassword()
    }

    private func waitUntilDisconnected() async throws {

        for _ in 0..<40 {

            switch manager.connection.status {

            case .disconnected, .invalid:
                return

            default:
                break
            }

            try await Task.sleep(
                nanoseconds: 500_000_000
            )
        }

        throw VPNError.disconnectTimeout
    }

    // ========================================================
    // STATUS
    // ========================================================

    func status() async throws -> String {

        if !operationInProgress {
            try await loadPreferences()
        }

        switch manager.connection.status {

        case .invalid:
            return "invalid"

        case .disconnected:
            return "disconnected"

        case .connecting:
            return "connecting"

        case .connected:
            return "connected"

        case .reasserting:
            return "reasserting"

        case .disconnecting:
            return "disconnecting"

        @unknown default:
            return "unknown"
        }
    }
}