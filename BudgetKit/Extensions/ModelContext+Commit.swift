import SwiftData

extension ModelContext {
    func commit(_ changes: () throws -> Void) throws {
        if hasChanges { try save() }
        do {
            try changes()
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
