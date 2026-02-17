import Foundation

enum FixtureLoadError: Error {
    case missingFixture(String)
}

enum FixtureLoader {
    static func data(named name: String) throws -> Data {
        if let directURL = Bundle.module.url(forResource: name, withExtension: "json") {
            return try Data(contentsOf: directURL)
        }

        if let nestedURL = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") {
            return try Data(contentsOf: nestedURL)
        }

        throw FixtureLoadError.missingFixture(name)
    }
}
