import SwiftUI

struct ReceiverChoice: Identifiable {
  let id: String
  let name: String
  let code: String
  init?(_ record: [String: String]) {
    guard let address = record["address"], let label = record["label"], label.hasPrefix("KeyRaft ")
    else { return nil }
    let digits = label.dropFirst(8)
    guard digits.utf8.count == 6, digits.utf8.allSatisfy({ (48...57).contains($0) }) else {
      return nil
    }
    id = address
    name = record["name"] ?? "Computer"
    code = String(digits)
  }
}

struct FindReceiver: View {
  @ObservedObject var d: Desk
  @State private var searching = false
  @State private var choices: [ReceiverChoice] = []
  @State private var pending: ReceiverChoice?
  @State private var searched = false
  @State private var token = UUID()
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Button(searching ? "Stop looking" : "Find KeyRaft") {
          token = UUID()
          choices = []
          searched = false
          searching.toggle()
          guard searching else {
            KRBridge.cancelDiscovery()
            return
          }
          let ticket = token
          KRBridge.findReceivers { records in
            guard ticket == token else { return }
            choices = records.compactMap(ReceiverChoice.init)
            searching = false
            searched = true
          }
        }.disabled(d.radio != .ready)
        if searching { ProgressView().controlSize(.small) }
        Text("On the paired computer, choose Show this computer during setup.").font(.callout)
      }
      if searched && choices.isEmpty {
        Text("No nearby KeyRaft receiver answered. You can still choose a paired device below.")
          .font(.callout)
      }
      ForEach(choices) { item in
        Button(item.name + " · " + item.code) { pending = item }
      }
    }
    .alert(item: $pending) { item in
      Alert(
        title: Text("Does the other screen show " + item.code + "?"),
        message: Text(
          "Only select " + item.name + " if the numbers match. Test the connection before sharing."),
        primaryButton: .default(Text("Yes, use this computer")) {
          d.devices = KRBridge.paired()
          guard d.devices.contains(where: { $0["address"] == item.id }) else {
            d.message = "Pair this device again."
            return
          }
          d.profiles[d.index].address = item.id
          if d.p.name == "Second computer" { d.profiles[d.index].name = item.name }
          choices = []
          searched = false
        }, secondaryButton: .cancel())
    }
    .onDisappear {
      KRBridge.cancelDiscovery()
      token = UUID()
      searching = false
      choices = []
      searched = false
    }
  }
}
