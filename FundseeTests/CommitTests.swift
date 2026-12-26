import Foundation
import SwiftData
import Testing

@MainActor
struct CommitTests {
    @Test func failedCommitLeavesNothingBehind() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let day = Date(timeIntervalSince1970: 1_780_000_000)

        let writable = ModelConfiguration(schema: AppGroup.schema, url: url, cloudKitDatabase: .none)
        let seeded = ModelContext(try ModelContainer(for: AppGroup.schema, configurations: [writable]))
        try seeded.commit { seeded.insert(SpendEntry(dayKey: day, categoryName: "Lunch", amount: 5)) }

        let readOnly = ModelConfiguration(schema: AppGroup.schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        let context = ModelContext(try ModelContainer(for: AppGroup.schema, configurations: [readOnly]))
        let entry = try #require(try context.fetch(FetchDescriptor<SpendEntry>()).first)

        #expect(throws: (any Error).self) {
            try context.commit { context.insert(SpendEntry(dayKey: day, categoryName: "Lunch", amount: 9)) }
        }
        #expect(throws: (any Error).self) { try context.commit { entry.amount = 7 } }
        #expect(throws: (any Error).self) { try context.commit { context.delete(entry) } }

        #expect(!context.hasChanges)
        #expect(try context.fetch(FetchDescriptor<SpendEntry>()).map(\.amount) == [5])
    }
}
