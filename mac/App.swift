import SwiftUI

struct PillButton: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  var primary: Bool = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 15).frame(
      height: 37
    ).foregroundStyle(primary ? Color.ink : Color.primary).background(
      primary ? Color.sea : Color.secondary.opacity(0.11), in: RoundedRectangle(cornerRadius: 10)
    ).opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.45)
  }
}
extension View {
  func card() -> some View {
    padding(18).frame(maxWidth: .infinity, alignment: .leading).background(
      Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 15)
    ).overlay(RoundedRectangle(cornerRadius: 15).stroke(.secondary.opacity(0.13)))
  }
}
struct Dashboard: View {
  @ObservedObject var d: Desk
  @Environment(\.colorScheme) var scheme
  var accent: Color { scheme == .dark ? .sea : .fern }
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 10) {
          Mark().frame(width: 34, height: 34).accessibilityHidden(true)
          Text("KeyRaft").font(.system(size: 21, weight: .bold, design: .rounded))
        }.padding(.leading, 9).padding(.bottom, 32)
        ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, item in
          Button {
            d.page = item
          } label: {
            HStack(spacing: 12) {
              Image(systemName: item.icon).frame(width: 17)
              Text(item.rawValue).fontWeight(.medium)
              Spacer()
            }.padding(.horizontal, 13).frame(height: 40).foregroundColor(
              item == d.page ? .sea : .white.opacity(0.76)
            ).background(
              item == d.page ? Color.sea.opacity(0.12) : .clear,
              in: RoundedRectangle(cornerRadius: 10)
            ).contentShape(Rectangle())
          }.buttonStyle(.plain)
            .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            .help("Open \(item.rawValue) (Command + \(index + 1))")
            .accessibilityLabel(item.rawValue)
            .accessibilityAddTraits(item == d.page ? .isSelected : [])
            .disabled(!d.idle || d.busy || d.trial != nil || d.firstRun)
        }
        Spacer()
        VStack(alignment: .leading, spacing: 9) {
          Text("RETURN HERE").font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.6))
          HStack {
            ForEach(
              [
                "⌃", "⇧",
                (d.p.console && d.activeDigit(d.homeKey) != 0) ? String(d.homeKey) : "Esc",
              ], id: \.self
            ) { key in
              Text(key).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 8).frame(
                height: 25
              ).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            }
          }
        }.padding(10).accessibilityElement(children: .ignore).accessibilityLabel(
          d.p.console && d.activeDigit(d.homeKey) != 0
            ? "Control Shift \(d.homeKey) to return to Mac"
            : "Control Shift Escape to return control")
      }.font(.system(size: 14)).padding(.horizontal, 15).padding(.vertical, 27).frame(width: 192)
        .foregroundStyle(.white).background(Color.ink)
        .accessibilityElement(children: .contain).accessibilityLabel("Navigation")
        .accessibilityHidden(d.firstRun)
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text(d.page.rawValue).font(.system(size: 27, weight: .bold, design: .rounded))
            .accessibilityAddTraits(.isHeader)
          Spacer()
          HStack(spacing: 7) {
            Circle().fill(d.idle ? accent : Color.orange).frame(width: 7, height: 7)
            Text(d.badge).lineLimit(1).font(.system(size: 12, weight: .semibold))
          }.padding(.vertical, 6).padding(.horizontal, 11).background(
            accent.opacity(0.1), in: Capsule())
        }
        if d.trial != nil {
          HStack {
            Text("Returning in " + String(d.seconds) + " seconds").monospacedDigit()
            Button("Return now") { d.finishTrial() }
          }.card()
        } else if let saved = d.recovery, d.idle, !d.busy {
          HStack {
            Text("To get back, use the monitor buttons for input " + saved.home + ".")
            Button("Restore picture") { d.returnHome() }
            Button("Already back") {
              d.saveRecovery(nil)
              d.displayed = nil
              d.lastPicture = ""
            }
          }.card()
        }
        if d.firstRun {
          welcome
        } else if d.page == .desk {
          desk
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 14) {
              switch d.page {
              case .settings: settings
              case .setup: setup
              case .display: display
              case .input: input
              case .desk: EmptyView()
              }
            }.padding(1).padding(.bottom, 14)
          }.id(d.page).disabled(!d.idle || d.busy || d.trial != nil)
        }
        Spacer(minLength: 0)
      }.padding(29).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }.frame(minWidth: 824, minHeight: 610).tint(accent)
      .sheet(isPresented: $d.practice) { Practice(d: d) }
      .alert("Try your return shortcut", isPresented: $d.waitingForHome) {
        Button("Cancel", role: .cancel) {}
      } message: {
        Text(
          "Press Control + Shift + " + String(d.homeKey)
            + " now. The picture will stay here. Then try switching again.")
      }
      .alert("Did you see both pictures?", isPresented: $d.trialConfirm) {
        Button("No", role: .cancel) {}
        Button("Yes, both worked") { d.profiles[d.index].monitorChecked = Date() }
      } message: {
        Text("Confirm only if you saw the other device and then this computer again.")
      }
      .alert("Enable display switching?", isPresented: $d.askDisplay) {
        Button("Cancel", role: .cancel) {}
        Button("Enable") { d.profiles[d.index].mode = .combined }
      } message: {
        Text(
          "Keep the monitor’s physical input selector within reach. Some displays stop responding after switching away from the Mac."
        )
      }
      .alert("Remove “\(d.p.name)”?", isPresented: $d.askRemove) {
        Button("Cancel", role: .cancel) {}
        Button("Remove", role: .destructive) {
          d.forget()
        }
      } message: {
        Text(
          "This removes the saved device and its shortcut. To unpair, choose Forget This Device in Bluetooth settings. Revoke KeyRaft access under Privacy & Security → Accessibility and Bluetooth."
        )
      }
      .alert("Share your keyboard and mouse with “\(d.p.name)”?", isPresented: $d.confirmDirect) {
        Button("Cancel", role: .cancel) {}
        Button("Connect") { d.start(test: false) }
      } message: {
        Text(
          "Make sure \(d.pairedName ?? d.p.address) is the device you want. Press Control + Shift + Escape to return here."
        )
      }
  }
  var profilePicker: some View {
    Picker("Destination", selection: Binding(get: { d.index }, set: { d.choose($0) })) {
      ForEach(d.profiles.indices, id: \.self) { i in Text(d.profiles[i].deviceLabel).tag(i) }
    }.labelsHidden().frame(maxWidth: 185).disabled(!d.idle || d.busy)
  }
  func row(_ icon: String, _ title: String, _ detail: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.system(size: 17)).foregroundStyle(accent).frame(
        width: 33, height: 33
      ).background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
        Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }
      Spacer(minLength: 4)
    }
  }
  func destination(
    _ icon: String, _ title: String, _ subtitle: String, _ digit: Int,
    actionTitle: String, _ action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack {
        row(icon, title, subtitle)
        if d.activeDigit(digit) != 0 {
          Text(d.keyLabel(digit)).font(.system(.callout, design: .monospaced))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
        }
        Text(actionTitle).fontWeight(.semibold).foregroundStyle(accent).fixedSize(
          horizontal: true, vertical: true)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  @ViewBuilder var desk: some View {
    HStack {
      Text("Your devices").font(.headline)
      Spacer()
      Text("Keyboard & mouse · " + (d.active ? d.p.name : "Here")).font(.callout)
    }
    if !d.lastPicture.isEmpty {
      Label("Last confirmed picture · " + d.lastPicture, systemImage: "display").font(.callout)
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        destination(
          "desktopcomputer", d.homeName,
          d.displayProfile.map { "Return control · " + $0.port($0.home) } ?? "Return control",
          d.homeKey, actionTitle: "Return to Mac"
        ) { d.returnHome() }
        ForEach(d.profiles.indices, id: \.self) { i in
          let profile = d.profiles[i]
          Divider()
          destination(
            profile.icon,
            profile.deviceLabel, profile.detail, profile.digit ?? 0,
            actionTitle: profile.actionTitle
          ) { d.route(i) }
          .disabled(d.busy || !d.idle || d.trial != nil)
        }
      }.card().padding(1)
    }
    if !d.idle {
      Button(d.active ? "Return control" : "Cancel connection") { d.toggle() }.buttonStyle(
        PillButton(primary: true))
    } else {
      Button("Set up or test a device") { d.page = .setup }.disabled(d.busy)
    }
    VStack(alignment: .leading, spacing: 4) {
      if !d.message.isEmpty { Text(d.message) }
      if !d.displayMessage.isEmpty {
        Text(d.displayMessage).fixedSize(horizontal: false, vertical: true)
      }
      if !d.shortcutMessage.isEmpty { Text(d.shortcutMessage).foregroundStyle(.red) }
      if d.message.isEmpty && d.displayMessage.isEmpty {
        Text(
          d.p.console
            ? "Display only. Keyboard and mouse stay on this Mac."
            : "Choose a device above. You can test it first in Devices.")
      }
    }.font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
    Divider()
    HStack {
      if !d.p.console {
        Image(systemName: d.trusted ? "checkmark.shield" : "lock")
        Text(d.accessibilityStatus)
      }
      Spacer()
      Button("Edit shortcuts") { d.page = .input }.disabled(!d.idle || d.busy)
    }.font(.caption).foregroundStyle(.secondary)
  }
  func modeButton(_ mode: Profile.Mode, _ title: String, _ symbols: [String]) -> some View {
    let selected = d.p.mode == mode
    return Button {
      if mode == .combined && !d.p.usesDisplay {
        d.askDisplay = true
      } else {
        d.profiles[d.index].mode = mode
      }
    } label: {
      VStack(spacing: 6) {
        HStack(spacing: 4) {
          ForEach(symbols, id: \.self) { symbol in
            Image(systemName: symbol)
              .font(.system(size: symbol == "plus" ? 10 : 16, weight: .medium))
          }
        }.frame(height: 20).accessibilityHidden(true)
        Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.9)
      }
      .frame(maxWidth: .infinity).padding(.vertical, 8)
      .foregroundStyle(selected ? Color.ink : Color.primary)
      .background(selected ? Color.sea : Color.clear, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(title)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }

  func welcomeChoice(_ kind: Desk.DeviceKind, _ icon: String, _ name: String, _ detail: String)
    -> some View
  {
    Button {
      d.addDevice(kind)
    } label: {
      row(icon, name, detail)
    }.accessibilityLabel(name).accessibilityHint(detail)
  }

  @ViewBuilder var welcome: some View {
    Text("What would you like to do?").font(.title2.bold())
    Text("Pick one to get started. You can add other devices later.")
      .foregroundStyle(.secondary)
    VStack(spacing: 17) {
      welcomeChoice(
        .linux, "laptopcomputer", "Control a second computer",
        "Use this keyboard and mouse with a Linux computer running KeyRaft.")
      Divider()
      welcomeChoice(
        .bluetooth, "ipad", "Try a tablet or phone",
        "Check whether your device accepts this Mac as a Bluetooth keyboard and mouse.")
      Divider()
      welcomeChoice(
        .video, "display", "Switch to a console or another video source",
        "Check whether KeyRaft can control your monitor. Your keyboard stays here.")
    }.buttonStyle(.plain).card()
    Label("Nothing switches during setup.", systemImage: "checkmark.shield")
      .foregroundStyle(.secondary)
  }

  @ViewBuilder var radioStatus: some View {
    HStack {
      Label(
        d.radio.text, systemImage: d.radio == .ready ? "checkmark.circle" : "exclamationmark.circle"
      )
      .fixedSize(horizontal: false, vertical: true)
      Spacer()
      if d.radio == .permission {
        Button("Allow Bluetooth") {
          d.devices = KRBridge.paired()
          _ = d.checkRadio()
        }
      } else if d.radio == .denied || d.radio == .off {
        Button("Open Settings") {
          let path =
            d.radio == .denied
            ? "com.apple.preference.security?Privacy_Bluetooth" : "com.apple.BluetoothSettings"
          NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:" + path)!)
        }
      }
    }.font(.callout)
  }
  @ViewBuilder var setup: some View {
    HStack {
      profilePicker
      Spacer()
      Menu("Add device") {
        Button("Computer with KeyRaft") { d.addDevice(.linux) }
        Button("Tablet or Bluetooth device") { d.addDevice(.bluetooth) }
        Button("Console or video source") { d.addDevice(.video) }
      }.fixedSize()
      Button("Forget device…") { d.askRemove = true }
    }
    if d.profiles.count > 1 {
      HStack {
        Text("Device order")
        Button("Move up") { d.moveDevice(-1) }.disabled(d.index == 0)
        Button("Move down") { d.moveDevice(1) }.disabled(d.index + 1 == d.profiles.count)
      }
    }
    VStack(alignment: .leading, spacing: 13) {
      LabeledContent("Device name") {
        TextField("Device name", text: $d.profiles[d.index].name).accessibilityLabel("Device name")
          .frame(width: 285)
      }
      HStack(spacing: 3) {
        modeButton(.input, "Keyboard & mouse only", ["keyboard", "computermouse"])
        modeButton(.combined, "Input + display", ["keyboard", "plus", "display"])
        modeButton(.display, "Display only", ["display"])
      }.padding(3).background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .contain).accessibilityLabel("Switching mode")
      HStack(spacing: 7) {
        Image(systemName: "display").foregroundStyle(accent).accessibilityHidden(true)
        Text(d.p.displayStatus).font(.callout).fixedSize(horizontal: false, vertical: true)
      }
      if d.p.usesDisplay { Button("Set up monitor") { d.page = .display } }
      if !d.p.console {
        Divider()
        Text("1. Pair and select a device").font(.headline)
        radioStatus
        Picker("Other device", selection: $d.profiles[d.index].hid) {
          Text("KeyRaft app").tag(false)
          Text("Tablet or other device").tag(true)
        }.pickerStyle(.segmented)
        Text(
          d.p.hid
            ? "No app needed on the other device. Pair it with your Mac to test Bluetooth keyboard and mouse support."
            : "Start KeyRaft on the Linux computer, then choose it from your paired Bluetooth devices."
        )
        .fixedSize(horizontal: false, vertical: true)
        if !d.p.hid { FindReceiver(d: d).id(d.p.id).id(d.discoverySession) }
        HStack {
          Button("Bluetooth settings") {
            if d.p.hid {
              d.engine.cancelPairing()
              d.pairingUntil = Date().addingTimeInterval(120)
              d.message =
                d.engine.preparePairing()
                ?? "Pair the device within two minutes, then refresh the paired device list."
            }
            NSWorkspace.shared.open(
              URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
          }
          if !d.devices.isEmpty {
            Menu("Choose paired device") {
              ForEach(d.devices, id: \.self) { device in
                Button(device["name"] ?? "Bluetooth device") {
                  d.profiles[d.index].address = device["address"] ?? ""
                }
              }
            }
          }
          Button(d.devices.isEmpty ? "Find paired devices" : "Refresh") {
            d.devices = KRBridge.paired()
            d.message =
              d.devices.isEmpty
              ? "No paired devices found. Check Bluetooth access and pair your device in Settings."
              : ""
          }
        }.disabled(d.radio != .ready)
        if d.p.hid {
          if let end = d.pairingUntil {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              if context.date < end {
                HStack {
                  Text("Waiting for device")
                  Text(end, style: .timer)
                  Button("Cancel pairing") {
                    d.engine.cancelPairing()
                    d.pairingUntil = nil
                    d.message = "Pairing paused. Open Bluetooth settings to try again."
                  }
                }
              }
            }
          }
          if d.p.valid {
            Button("Wait for this device to connect") {
              if d.engine.listen(forPeer: d.p.address.replacingOccurrences(of: ":", with: "-")) {
                d.pairingUntil = Date().addingTimeInterval(120)
                d.message = "Connect from the other device, then choose Test connection."
              } else {
                d.message = "Choose a paired device and try again."
              }
            }.disabled(d.radio != .ready)
          }
          DisclosureGroup("Connection details") {
            Text(d.engine.connectionSteps()).font(.caption).textSelection(.enabled)
          }
        }
        if d.p.valid {
          Label(d.pairedName ?? d.p.deviceLabel, systemImage: d.p.icon).font(.callout)
        }
        DisclosureGroup("Enter Bluetooth address manually") {
          TextField("Bluetooth address", text: $d.profiles[d.index].address)
            .font(.system(.body, design: .monospaced))
        }
        Text("2. Check the connection").font(.headline)
        HStack {
          Button("Test connection") { d.start(test: true) }.disabled(
            !d.p.valid || d.radio != .ready)
          Text(
            d.message.isEmpty
              ? (d.p.valid
                ? "No input is sent and the monitor stays on this screen."
                : "Choose a paired device to test it.") : d.message
          )
          .font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
      }
    }.textFieldStyle(.roundedBorder).card()
      .onChange(of: d.p.address) { _, _ in
        d.message = ""
        d.engine.cancelPairing()
        d.pairingUntil = nil
      }
      .onChange(of: d.p.hid) { _, _ in
        d.message = ""
        d.engine.cancelPairing()
        d.pairingUntil = nil
      }
    if !d.p.console {
      if let date = d.p.linkChecked {
        Label("Connection passed · " + date.formatted(), systemImage: "checkmark.circle")
      }
      Text("3. Practice returning, then share").font(.headline)
      Text("Press Control + Shift + Escape to return here.").font(.callout)
      HStack {
        Button("Practice here") { d.practice = true }
        if d.practiced { Label("Practiced", systemImage: "checkmark.circle") }
      }
      HStack {
        Label(d.accessibilityStatus, systemImage: d.trusted ? "checkmark.shield" : "hand.raised")
        Spacer()
        if !d.trusted {
          Button("Allow") { d.requestAccessibility() }.accessibilityLabel("Allow Accessibility")
        }
      }
    }
    HStack {
      if !d.p.console && d.p.linkChecked != nil && d.trusted {
        Button(d.p.actionTitle) { d.toggle() }.buttonStyle(PillButton(primary: true))
      }
      Button("Done") { d.page = .desk }.buttonStyle(PillButton()).disabled(
        (d.p.usesDisplay && !d.p.validMonitor) || (!d.p.console && !d.p.valid))
      Spacer()
      Link(
        "Setup guide ↗",
        destination: URL(
          string: "https://github.com/JohnnyBoomKek/keyraft/blob/main/docs/setup.md")!)
    }
  }
  func settingsLink(_ page: Page, _ detail: String) -> some View {
    Button {
      d.page = page
    } label: {
      HStack {
        row(page.icon, page.rawValue, detail)
        Image(systemName: "chevron.right").foregroundStyle(.secondary)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  @ViewBuilder var settings: some View {
    HStack {
      Text("Device").fontWeight(.medium)
      Spacer()
      profilePicker
    }
    VStack(alignment: .leading, spacing: 13) {
      settingsLink(
        .setup, d.p.console ? "Name and what to switch" : "Bluetooth and permission to share")
      Divider()
      settingsLink(
        .display,
        d.p.usesDisplay
          ? (d.p.validMonitor
            ? "This computer · \(d.p.port(d.p.home))    \(d.p.deviceLabel) · \(d.p.port(d.p.away))"
            : "Choose the monitor and teach it both inputs")
          : "Automatic switching is off · Set up a monitor")
      Divider()
      settingsLink(.input, "Keyboard shortcuts, mouse speed and scrolling")
    }.card()
    LocalSettings(d: d)
    VStack(alignment: .leading, spacing: 12) {
      Text("Monitor recovery").font(.headline)
      if !d.p.console {
        Toggle(
          "Keep the Mac display awake while sharing",
          isOn: Binding(
            get: { d.p.keepDisplayAwake ?? true },
            set: { d.profiles[d.index].keepDisplayAwake = $0 }))
      }
      HStack {
        Text("Attempts to restore the Mac input")
        Spacer()
        Picker(
          "Return attempts",
          selection: Binding(
            get: { d.p.attempts }, set: { d.profiles[d.index].returnAttempts = $0 })
        ) {
          ForEach(1...3, id: \.self) { Text(String($0)).tag($0) }
        }.labelsHidden().pickerStyle(.segmented).frame(width: 120)
      }
      Text(
        d.p.console
          ? "Use the Mac shortcut to return from a console."
          : "Applies when Follow input sharing is enabled in Display."
      )
      .font(.callout).foregroundStyle(.secondary)
    }.card()
    Text("Changes save automatically on this Mac.").foregroundStyle(.secondary)
  }
  @ViewBuilder var display: some View {
    profilePicker
    VStack(alignment: .leading, spacing: 13) {
      if d.p.console {
        row("gamecontroller", "Display only", "Switch video inputs and keep control on the Mac.")
      } else {
        HStack {
          row(
            "display", "Follow input sharing",
            "Switch the monitor when keyboard and mouse sharing starts.")
          Toggle(
            "Follow",
            isOn: Binding(
              get: { d.p.monitor },
              set: { if $0 { d.askDisplay = true } else { d.profiles[d.index].monitor = false } })
          ).toggleStyle(.switch).labelsHidden().accessibilityLabel("Follow input sharing")
        }.accessibilityElement(children: .contain).accessibilityLabel("Follow input sharing")
      }
      Divider()
      if DDC.helper == nil && !d.demo {
        Text(
          "Open the monitor guide below to install the display helper. You can still share your keyboard and mouse without it."
        )
      } else {
        HStack {
          if d.screens.isEmpty {
            Text("Find a monitor connected to this Mac.")
          } else {
            Picker(
              "Monitor",
              selection: Binding(
                get: {
                  d.screens.contains(where: { $0.id == d.p.serial }) ? d.p.serial : ""
                },
                set: { serial in
                  if serial != d.p.serial {
                    d.profiles[d.index].serial = serial
                    d.profiles[d.index].home = ""
                    d.profiles[d.index].away = ""
                    d.profiles[d.index].alternateInput = false
                  }
                })
            ) {
              Text("Choose a monitor").tag("")
              ForEach(d.screens) { screen in
                Text(
                  d.screens.filter { $0.name == screen.name }.count > 1
                    ? screen.name + " · " + String(screen.id.suffix(4)) : screen.name
                ).tag(screen.id)
              }
            }
          }
          Spacer()
          Button(d.screens.isEmpty ? "Find monitors" : "Refresh") { d.inspect() }
        }
        Text("Show this Mac on the monitor, then check its input. This won’t change the picture.")
          .fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Check current input") { d.inspect(read: true) }.disabled(d.p.serial.isEmpty)
          if let code = d.detectedInput, !d.learningOther {
            Button("Save for this Mac") { d.profiles[d.index].home = code }
          }
        }
        if !d.p.home.isEmpty && !d.p.serial.isEmpty {
          Button("Learn the other input…") { d.askLearn = true }
        }
        if let code = d.detectedInput, d.learningOther && !d.p.home.isEmpty && code != d.p.home {
          Button("Save input " + code + " for " + d.p.name) { d.profiles[d.index].away = code }
        }
        HStack {
          Text("This Mac").fontWeight(.medium)
          Text(d.p.port(d.p.home))
          Spacer()
          Text(d.p.name).fontWeight(.medium).lineLimit(1)
          Text(d.p.port(d.p.away))
        }.font(.callout)
      }
      if !d.displayMessage.isEmpty { Text(d.displayMessage).textSelection(.enabled).font(.callout) }
      if d.p.usesDisplay && d.p.validMonitor {
        if let date = d.p.monitorChecked {
          Label("Return confirmed · " + date.formatted(), systemImage: "checkmark.circle")
        }
        Text(
          "Keep the monitor buttons nearby. The test tries to return automatically after 15 seconds."
        )
        Button("Test both pictures…") { d.askTrial = true }.disabled(d.recovery != nil)
        Button("Done") { d.page = .desk }.buttonStyle(PillButton(primary: true))
      }
      DisclosureGroup("Advanced monitor settings") {
        VStack(spacing: 12) {
          LabeledContent("Monitor serial") {
            TextField(
              "Serial",
              text: Binding(
                get: { d.p.serial },
                set: { serial in
                  d.profiles[d.index].serial = serial
                  d.profiles[d.index].home = ""
                  d.profiles[d.index].away = ""
                })
            ).accessibilityLabel("Monitor serial").frame(width: 220)
          }
          Toggle(
            "Use alternate input commands for compatible LG monitors",
            isOn: Binding(
              get: { d.p.alternateInput == true },
              set: { value in
                d.profiles[d.index].alternateInput = value
                d.profiles[d.index].home = ""
                d.profiles[d.index].away = ""
              }))
          HStack {
            Text("Mac code")
            TextField("This computer input code", text: $d.profiles[d.index].home)
              .accessibilityLabel("This computer input code").frame(width: 54)
            Text("Other code")
            TextField("Other device input code", text: $d.profiles[d.index].away)
              .accessibilityLabel("Other device input code").frame(width: 54)
            Button("Swap codes") {
              let home = d.p.home
              d.profiles[d.index].home = d.p.away
              d.profiles[d.index].away = home
            }
          }
        }.padding(.top, 8)
      }
    }.textFieldStyle(.roundedBorder).card()
      .onAppear { if !d.demo && d.screens.isEmpty && DDC.helper != nil { d.inspect() } }
      .onChange(of: d.p.serial) { _, _ in
        d.detectedInput = nil
        d.displayMessage = ""
      }
      .onChange(of: d.p.control) { _, _ in
        d.detectedInput = nil
        d.displayMessage = ""
      }
      .alert("Try switching for 15 seconds?", isPresented: $d.askTrial) {
        Button("Cancel", role: .cancel) {}
        Button("Start test") { d.beginTrial() }
      } message: {
        Text("If the picture stays away, use the monitor buttons to select input " + d.p.home + ".")
      }
      .alert("Learn the other input?", isPresented: $d.askLearn) {
        Button("Cancel", role: .cancel) {}
        Button("Start 15-second timer") { d.inspect(read: true, delay: 15) }
      } message: {
        Text(
          "Use the monitor buttons to show the other device within 15 seconds. Wait 20 seconds, then use the buttons to return to this Mac. KeyRaft will only read the input. Make sure you know how to get back first."
        )
      }
    Link(
      "Monitor guide ↗",
      destination: URL(
        string: "https://github.com/JohnnyBoomKek/keyraft/blob/main/docs/displays.md")!)
  }
  func bindingRow(_ name: String, _ key: Int, set: @escaping (Int) -> Void) -> some View {
    HStack {
      Text(name).fixedSize(horizontal: false, vertical: true)
      if key != 0 && d.activeDigit(key) == 0 {
        Label("In use", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
      }
      Spacer()
      Picker(
        "Shortcut for \(name)",
        selection: Binding(
          get: { key },
          set: { value in
            set(value)
            d.applyShortcut()
          })
      ) {
        Text("Off").tag(0)
        ForEach(1...9, id: \.self) { digit in
          Text("Control + Shift + \(digit)").tag(digit).disabled(
            key != digit && d.keys.contains(digit))
        }
      }.labelsHidden().frame(width: 190)
    }.accessibilityElement(children: .contain).accessibilityLabel("Shortcut for \(name)")
  }
  @ViewBuilder var input: some View {
    VStack(alignment: .leading, spacing: 14) {
      row("keyboard", "Keyboard shortcuts", "Choose a different number for each device.")
      bindingRow(d.homeName, d.homeKey) { d.homeKey = $0 }
      ForEach(d.profiles.indices, id: \.self) { i in
        bindingRow(d.profiles[i].deviceLabel, d.profiles[i].digit ?? 0) { d.profiles[i].digit = $0 }
      }
      bindingRow("Switch to the selected device and back", d.shortcut) { d.shortcut = $0 }
      if !d.shortcutMessage.isEmpty { Text(d.shortcutMessage).foregroundStyle(.red) }
      Divider()
      row("escape", "Stop sharing", "Press Control + Shift + Escape to return here.")
    }.card()
    profilePicker
    if !d.p.console {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Text("Pointer speed")
            Spacer()
            Text(String(format: "%.2f×", d.p.speed)).monospacedDigit()
          }.accessibilityHidden(true)
          Slider(value: $d.profiles[d.index].speed, in: 0.25...3, step: 0.05)
            .accessibilityLabel("Pointer speed").accessibilityValue(
              String(format: "%.2f times", d.p.speed))
        }.accessibilityElement(children: .contain).accessibilityLabel("Pointer speed")
        Toggle(
          "Swap Command and Control",
          isOn: Binding(
            get: { d.p.swapModifiers ?? false }, set: { d.profiles[d.index].swapModifiers = $0 }))
        Button("Reset keyboard and pointer") {
          d.profiles[d.index].swapModifiers = nil
          d.profiles[d.index].speed = 1
          d.profiles[d.index].invert = false
        }
        Toggle("Reverse scrolling", isOn: $d.profiles[d.index].invert)
      }.card()
    }
    Text("Settings save automatically on this Mac.").foregroundStyle(.secondary)
  }
}
