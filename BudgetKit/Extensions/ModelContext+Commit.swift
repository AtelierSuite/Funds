import SwiftData

extension ModelContext {
    func commit(_ changes: () -> Void) throws {
        if hasChanges { try save() }
        changes()
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
