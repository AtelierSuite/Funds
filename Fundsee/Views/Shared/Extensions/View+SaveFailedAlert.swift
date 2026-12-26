import SwiftUI

extension View {
    func saveFailedAlert(isPresented: Binding<Bool>) -> some View {
        alert("Common.SaveFailed.Title", isPresented: isPresented) {
        } message: {
            Text("Common.SaveFailed.Message")
        }
    }
}
