import Foundation

struct MinderWidgetSnapshotStore {
    static let appGroupIdentifier = "group.com.ninochavez.Minder"
    static let fileName = "minder-widget-snapshot.json"

    let directoryURL: URL?

    static var shared: MinderWidgetSnapshotStore {
        MinderWidgetSnapshotStore(
            directoryURL: FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroupIdentifier
            )
        )
    }

    func load() throws -> MinderWidgetSnapshot? {
        guard let fileURL else { throw MinderWidgetSnapshotStoreError.sharedContainerUnavailable }
        guard FileManager.default.fileExists(atPath: fileURL.path()) else { return nil }
        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(MinderWidgetSnapshot.self, from: data)
    }

    func save(_ snapshot: MinderWidgetSnapshot) throws {
        guard let directoryURL, let fileURL else {
            throw MinderWidgetSnapshotStoreError.sharedContainerUnavailable
        }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
    }

    private var fileURL: URL? {
        directoryURL?.appending(path: Self.fileName)
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
