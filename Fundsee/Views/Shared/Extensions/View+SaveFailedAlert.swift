import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var saveFailed: Binding<Bool> = .constant(false)
}

extension View {
    func saveFailedAlert(isPresented: Binding<Bool>) -> some View {
        alert("Common.SaveFailed.Title", isPresented: isPresented) {
        } message: {
            Text("Common.SaveFailed.Message")
        }
    }
}

extension ModelContext {
    @discardableResult
    func commit(reportingTo saveFailed: Binding<Bool>, _ changes: () throws -> Void = {}) -> Bool {
        do {
            try commit(changes)
            return true
        } catch {
            saveFailed.wrappedValue = true
            return false
        }
    }
}
