import Foundation

enum AppInfo {
    static let name = "Atlas AI"
    static let version = "2.0"
}

enum AppPaths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Atlas AI", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static var log: URL { support.appendingPathComponent("atlas.log") }
    static var conversations: URL { support.appendingPathComponent("conversations.json") }
    static var voiceDir: URL { support.appendingPathComponent("voice", isDirectory: true) }
}

struct ModelProfile: Decodable {
    let tier: Int

    let chat: String

    let vision: String

    let agent: String
    let context: Int
    let sizes: [String: String]

    static let fallback = ModelProfile(
        tier: 8, chat: "llama3.2:3b", vision: "moondream", agent: "llama3.2:3b", context: 8192,
        sizes: ["llama3.2:3b": "2.0 GB", "moondream": "1.7 GB"]
    )
}

enum ModelCatalog {
    static let profile: ModelProfile = {
        guard let url = Bundle.main.url(forResource: "profile", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode(ModelProfile.self, from: data) else { return .fallback }
        return p
    }()

    static var text: String { profile.chat }
    static var vision: String { profile.vision }
    static var agent: String { profile.agent }
    static var context: Int { profile.context }
    static var tier: Int { profile.tier }

    static var visionIsChat: Bool { vision == text }

    static func size(_ model: String) -> String { profile.sizes[model] ?? "" }
    static var textSizeLabel: String { size(text) }
    static var visionSizeLabel: String { size(vision) }

    static var all: [String] {
        var seen = Set<String>()
        return [text, vision, agent].filter { seen.insert($0).inserted }
    }
}
