import Foundation

struct ConversationSnapshot: Codable {
    var rexMessages: [ChatMessage] = []
    var atlasMessages: [ChatMessage] = []
    var rexHistory: [ChatTurn] = []
}

enum ConversationStore {
    static func load() -> ConversationSnapshot {
        guard let data = try? Data(contentsOf: AppPaths.conversations),
              let snapshot = try? JSONDecoder().decode(ConversationSnapshot.self, from: data) else {
            return ConversationSnapshot()
        }
        return snapshot
    }

    static func save(_ snapshot: ConversationSnapshot) {
        DispatchQueue.global(qos: .utility).async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: AppPaths.conversations, options: .atomic)
        }
    }
}
