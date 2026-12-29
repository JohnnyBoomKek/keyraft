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
          Mark().frame(width: 34, height: 34)
          Text("KeyRaft").font(.system(size: 21, weight: .bold, design: .rounded))
        }.padding(.leading, 9).padding(.bottom, 32)
        ForEach(Page.allCases, id: \.self) { item in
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
          }.buttonStyle(.plain).disabled(!d.idle || d.busy)
        }
        Spacer()
        VStack(alignment: .leading, spacing: 9) {
          Text("BACK TO MAC").font(.system(size: 10, weight: .bold, design: .monospaced))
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
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text(d.page.rawValue).font(.system(size: 27, weight: .bold, design: .rounded))
          Spacer()
          HStack(spacing: 7) {
            Circle().fill(d.idle ? accent : Color.orange).frame(width: 7, height: 7)
            Text(d.badge).lineLimit(1).font(.system(size: 12, weight: .semibold))
          }.padding(.vertical, 6).padding(.horizontal, 11).background(
            accent.opacity(0.1), in: Capsule())
        }
        if d.page == .desk {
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
          }.id(d.page).disabled(!d.idle || d.busy)
        }
        Spacer(minLength: 0)
      }.padding(29).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }.frame(width: 824, height: 632).tint(accent)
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
          let old = d.index
          d.index = 0
          d.profiles.remove(at: old)
          d.applyShortcut()
        }
      }
      .alert("Share your keyboard and mouse with “\(d.p.name)”?", isPresented: $d.confirmDirect) {
        Button("Cancel", role: .cancel) {}
        Button("Connect") { d.start(test: false) }
      } message: {
        Text(
          "Check the Bluetooth address \(d.p.address) before sharing. Press Control + Shift + Escape to return to this Mac."
        )
      }
  }
  var profilePicker: some View {
    Picker("Destination", selection: Binding(get: { d.index }, set: { d.choose($0) })) {
      ForEach(d.profiles.indices, id: \.self) { i in Text(d.profiles[i].name).tag(i) }
    }.labelsHidden().frame(maxWidth: 185).disabled(!d.idle || d.busy)
  }
  func row(_ icon: String, _ title: String, _ detail: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.system(size: 17)).foregroundStyle(accent).frame(
        width: 33, height: 33
      ).background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 3) {
        Text(title).fontWeight(.semibold).lineLimit(1)
        Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(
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
        Text(actionTitle).fontWeight(.semibold).foregroundStyle(accent)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  @ViewBuilder var desk: some View {
    HStack {
      Text("Destinations").font(.headline)
      Spacer()
      Button("Manage devices") { d.page = .setup }.disabled(!d.idle || d.busy)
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
            profile.name, profile.detail, profile.digit ?? 0, actionTitle: profile.actionTitle
          ) { d.route(i) }
          .disabled(!profile.console && (!d.idle || d.busy))
        }
      }.card().padding(1)
    }
    HStack {
      if !d.idle {
        Button("Return control") { d.toggle() }.buttonStyle(PillButton(primary: true))
      } else {
        profilePicker
        if d.p.console {
          Button("Switch display") { d.route(d.index) }.buttonStyle(PillButton(primary: true))
            .disabled(d.busy)
        } else {
          Button(
            !d.p.valid ? "Set up a device" : !d.trusted ? "Allow Accessibility" : "Share input"
          ) {
            if d.p.valid && !d.trusted { d.requestAccessibility() } else { d.toggle() }
          }
          .buttonStyle(PillButton(primary: true)).disabled(d.busy)
          if d.p.valid {
            Button("Test connection") { d.start(test: true) }.buttonStyle(PillButton()).disabled(
              d.busy)
          }
        }
      }
      Spacer()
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
            : "Choose a destination to switch, or test the connection first.")
      }
    }.font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
    Divider()
    HStack {
      Image(systemName: d.trusted ? "checkmark.shield" : "lock")
      Text(d.accessibilityStatus)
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

  @ViewBuilder var setup: some View {
    HStack {
      profilePicker
      Spacer()
      Menu("Add device") {
        Button("Linux computer") { d.addDevice(.linux) }
        Button("Tablet or Bluetooth device") { d.addDevice(.bluetooth) }
        Button("Console or video source") { d.addDevice(.video) }
      }.fixedSize()
      Button("Remove") { d.askRemove = true }.disabled(d.profiles.count == 1)
    }
    VStack(alignment: .leading, spacing: 13) {
      LabeledContent("Device name") {
        TextField("Name", text: $d.profiles[d.index].name).frame(width: 285)
      }
      HStack(spacing: 3) {
        modeButton(.input, "Keyboard & mouse only", ["keyboard", "computermouse"])
        modeButton(.combined, "Input + display", ["keyboard", "plus", "display"])
        modeButton(.display, "Display only", ["display"])
      }.padding(3).background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .contain).accessibilityLabel("Switching mode")
      HStack(spacing: 7) {
        Image(systemName: "display").foregroundStyle(accent)
        Text(d.p.displayStatus).font(.callout).fixedSize(horizontal: false, vertical: true)
      }
      if d.p.console {
        Button("Configure display") { d.page = .display }
      } else {
        Divider()
        Picker("Other device", selection: $d.profiles[d.index].hid) {
          Text("Linux with KeyRaft").tag(false)
          Text("Tablet or other device").tag(true)
        }.pickerStyle(.segmented)
        Text(
          d.p.hid
            ? "No app needed on the other device. Pair it with your Mac to test Bluetooth keyboard and mouse support."
            : "Start KeyRaft on the Linux computer, then choose it from your paired Bluetooth devices."
        )
        .fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Bluetooth settings") {
            if d.p.hid {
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
        }
        if d.p.valid {
          let peer = d.devices.first {
            $0["address"]?.lowercased().replacingOccurrences(of: "-", with: ":")
              == d.p.address.lowercased().replacingOccurrences(of: "-", with: ":")
          }
          Label(peer?["name"] ?? d.p.address, systemImage: d.p.icon).font(.callout)
        }
        DisclosureGroup("Enter Bluetooth address manually") {
          TextField("Bluetooth address", text: $d.profiles[d.index].address)
            .font(.system(.body, design: .monospaced))
        }
        HStack {
          Button("Test connection") { d.start(test: true) }.disabled(!d.p.valid)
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
      .onChange(of: d.p.address) { _, _ in d.message = "" }
      .onChange(of: d.p.hid) { _, _ in d.message = "" }
    if !d.p.console {
      HStack {
        Label(d.accessibilityStatus, systemImage: d.trusted ? "checkmark.shield" : "hand.raised")
        Spacer()
        if !d.trusted { Button("Allow") { d.requestAccessibility() } }
      }
    }
    HStack {
      Button("Done") { d.page = .desk }.buttonStyle(PillButton(primary: true)).disabled(
        d.p.console ? !d.p.validMonitor : !d.p.valid)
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
      Text("Destination").fontWeight(.medium)
      Spacer()
      profilePicker
    }
    VStack(alignment: .leading, spacing: 13) {
      settingsLink(.setup, "Profiles and Bluetooth · " + d.accessibilityStatus)
      Divider()
      settingsLink(
        .display,
        d.p.usesDisplay
          ? "Mac input \(d.p.home) → destination input \(d.p.away)"
          : "Automatic switching is off · Configure monitor inputs")
      Divider()
      settingsLink(.input, "Destination shortcuts, pointer speed and scrolling")
    }.card()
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
          row("display", "Follow input sharing", "The Mac sends DDC/CI commands after connecting.")
          Toggle(
            "Follow",
            isOn: Binding(
              get: { d.p.monitor },
              set: { if $0 { d.askDisplay = true } else { d.profiles[d.index].monitor = false } })
          ).toggleStyle(.switch).labelsHidden()
        }
      }
      Divider()
      Text("Install m1ddc, then list your displays. Enter a serial to read its current input.")
        .foregroundStyle(.secondary)
      LabeledContent("Monitor serial") {
        TextField("From List displays", text: $d.profiles[d.index].serial).frame(width: 225)
      }
      HStack {
        Text("Mac input")
        TextField("Mac", text: $d.profiles[d.index].home).frame(width: 64)
        Spacer()
        Text("Destination input")
        TextField("Destination", text: $d.profiles[d.index].away).frame(width: 64)
      }
      HStack {
        Button(d.p.serial.isEmpty ? "List displays" : "Read input") { d.inspect() }
        Button("Swap inputs") {
          let home = d.p.home
          d.profiles[d.index].home = d.p.away
          d.profiles[d.index].away = home
        }
        Menu("Presets") {
          Button("Standard · DP to HDMI 1") {
            d.profiles[d.index].home = "15"
            d.profiles[d.index].away = "17"
          }
          Button("Odyssey · DP to HDMI 1") {
            d.profiles[d.index].home = "15"
            d.profiles[d.index].away = "5"
          }
          Button("Odyssey · DP to HDMI 2") {
            d.profiles[d.index].home = "15"
            d.profiles[d.index].away = "6"
          }
        }.frame(width: 120)
      }
      if !d.displayMessage.isEmpty { Text(d.displayMessage).textSelection(.enabled).font(.callout) }
    }.textFieldStyle(.roundedBorder).card()
    Text("Codes vary by firmware. Check both values with the monitor’s own controls first.")
      .foregroundStyle(.secondary)
    Link(
      "Monitor guide ↗",
      destination: URL(
        string: "https://github.com/JohnnyBoomKek/keyraft/blob/main/docs/displays.md")!)
  }
  func bindingRow(_ name: String, _ key: Int, set: @escaping (Int) -> Void) -> some View {
    HStack {
      Text(name).lineLimit(1)
      Spacer()
      Picker(
        name,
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
    }
  }
  @ViewBuilder var input: some View {
    VStack(alignment: .leading, spacing: 14) {
      row("keyboard", "Global shortcuts", "Choose a different number for each destination.")
      bindingRow(d.homeName, d.homeKey) { d.homeKey = $0 }
      ForEach(d.profiles.indices, id: \.self) { i in
        bindingRow(d.profiles[i].name, d.profiles[i].digit ?? 0) { d.profiles[i].digit = $0 }
      }
      bindingRow("Toggle selected device", d.shortcut) { d.shortcut = $0 }
      if !d.shortcutMessage.isEmpty { Text(d.shortcutMessage).foregroundStyle(.red) }
      Divider()
      row("escape", "Emergency release", "Control + Shift + Escape always stays local.")
    }.card()
    profilePicker
    if !d.p.console {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Pointer speed")
          Spacer()
          Text(String(format: "%.2f×", d.p.speed)).monospacedDigit()
        }
        Slider(value: $d.profiles[d.index].speed, in: 0.25...3, step: 0.05)
          .accessibilityLabel("Pointer speed").accessibilityValue(
            String(format: "%.2f times", d.p.speed))
        Toggle("Reverse scrolling", isOn: $d.profiles[d.index].invert)
      }.card()
    }
    Text("Settings save automatically on this Mac.").foregroundStyle(.secondary)
  }
}
