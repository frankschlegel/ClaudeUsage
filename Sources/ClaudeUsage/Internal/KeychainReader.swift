import Foundation
import Security

internal protocol KeychainReading: Sendable {
    func password(service: String, account: String?) -> String?
}

internal protocol SecurityCommandRunning: Sendable {
    func run(arguments: [String]) -> String?
}

internal struct ProcessSecurityCommandRunner: SecurityCommandRunning {
    internal init() {}

    internal func run(arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let outputData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: outputData, encoding: .utf8) else {
            return nil
        }

        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

internal struct SecurityKeychainReader: KeychainReading {
    internal init() {}

    internal func password(service: String, account: String?) -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        if let account {
            query[kSecAttrAccount as String] = account
        }

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let raw = String(data: data, encoding: .utf8) else {
            return nil
        }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

internal struct SecurityCLIKeychainReader: KeychainReading {
    private let commandRunner: any SecurityCommandRunning

    internal init(commandRunner: any SecurityCommandRunning = ProcessSecurityCommandRunner()) {
        self.commandRunner = commandRunner
    }

    internal func password(service: String, account: String?) -> String? {
        var arguments = ["find-generic-password", "-w", "-s", service]
        if let account {
            arguments.append(contentsOf: ["-a", account])
        }

        guard let output = commandRunner.run(arguments: arguments) else {
            return nil
        }

        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

internal struct FallbackKeychainReader: KeychainReading {
    private let primary: any KeychainReading
    private let fallback: any KeychainReading

    internal init(primary: any KeychainReading, fallback: any KeychainReading) {
        self.primary = primary
        self.fallback = fallback
    }

    internal func password(service: String, account: String?) -> String? {
        if let secret = primary.password(service: service, account: account) {
            return secret
        }

        // Perform per-query fallback so each lookup can recover independently.
        return fallback.password(service: service, account: account)
    }
}

internal func makeKeychainReader(
    backend: KeychainBackend,
    securityCommandRunner: any SecurityCommandRunning = ProcessSecurityCommandRunner(),
    securityFrameworkReader: any KeychainReading = SecurityKeychainReader()
) -> any KeychainReading {
    switch backend {
    case .securityFramework:
        return securityFrameworkReader
    case .securityCLI:
        return SecurityCLIKeychainReader(commandRunner: securityCommandRunner)
    case .securityCLIThenFramework:
        return FallbackKeychainReader(
            primary: SecurityCLIKeychainReader(commandRunner: securityCommandRunner),
            fallback: securityFrameworkReader
        )
    }
}
