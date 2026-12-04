//
//  DeviceControlDetailView.swift
//  IoTCoreSample
//
//  Device detail view with collapsible sections for control options
//

import SwiftUI
import IotCoreIOS

struct DeviceControlDetailView: View {
    let device: IoTDevice
    @ObservedObject var viewModel: DeviceControlViewModel
    @Environment(\.presentationMode) private var presentationMode

    // MARK: - Alert State
    @State private var showingRebootConfirm = false
    @State private var showingResetConfirm = false
    @State private var showingDeleteConfirm = false

    // MARK: - UI State for Collapsible Sections
    @State private var selectedCommand: DeviceCommand? = nil
    @State private var parameterValues: [String: String] = [:]
    @State private var expandedSections: Set<String> = ["quickActions", "wifi", "history"]
    @State private var expandedCategories: Set<String> = []

    // MARK: - Command Execution State
    @State private var isExecutingCommand = false

    // MARK: - OTA "pick version from cloud" sheet
    @State private var showingOtaVersionPicker = false

    // MARK: - WiFi Manager State
    @State private var scannedNetworks: [RGBIoTWifiInfo] = []
    @State private var isWifiScanning = false
    @State private var wifiPassword = ""
    @State private var isWifiConnecting = false
    @State private var wifiConnectResult: String? = nil
    @State private var wifiConnectError: String? = nil
    @State private var showingWifiPasswordSheet = false
    // Flat state for selected network (avoids Optional timing issue in sheet)
    @State private var selectedSSID = ""
    @State private var selectedAuthType = 0
    @State private var selectedRSSI = 0
    @State private var selectedFreq = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 1. Device Info Header (compact, always visible)
                deviceInfoHeader

                // 2. Transport Selector (global, always visible)
                TransportSelectorView(
                    selectedTransport: $viewModel.selectedTransport,
                    bleStatus: viewModel.bleStatus,
                    mqttStatus: viewModel.mqttStatus
                )

                // 2.1 Transport Action Buttons
                transportActionButtons

                // 3. Quick Actions (collapsible)
                quickActionsSection

                // 3.5 WiFi Manager (collapsible)
                wifiManagerSection

                // 4. All Commands (collapsible)
                allCommandsSection

                // 5. System Actions (collapsible)
                systemActionsSection

                // 6. Execution History (collapsible)
                executionHistorySection
            }
            .padding()
        }
        .navigationTitle(device.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.selectDevice(device)
            viewModel.updateTransportStatus()
            // Auto-connect MQTT when entering device detail
            if viewModel.mqttStatus != .connected {
                viewModel.reconnectMQTT()
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if viewModel.isLoadingState || isExecutingCommand {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
        }
        .sheet(isPresented: $showingWifiPasswordSheet) {
            wifiPasswordSheet
        }
        .sheet(isPresented: $showingOtaVersionPicker) {
            OtaVersionPickerView(device: device)
        }
        .alert("Reboot Device?", isPresented: $showingRebootConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Reboot", role: .destructive) {
                viewModel.rebootDevice()
            }
        } message: {
            Text("The device will restart. This may take a few seconds.")
        }
        .alert("Reset Device?", isPresented: $showingResetConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Reset", role: .destructive) {
                viewModel.resetDevice()
            }
        } message: {
            Text("This will reset the device to factory defaults. All settings will be lost.")
        }
        .alert("Delete Device?", isPresented: $showingDeleteConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                viewModel.deleteDevice { success in
                    if success {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        } message: {
            Text("This will permanently delete the device from your account. This action cannot be undone.")
        }
    }

    // MARK: - Section Expansion Binding Helper

    private func binding(for section: String) -> Binding<Bool> {
        Binding(
            get: { expandedSections.contains(section) },
            set: { isExpanded in
                if isExpanded {
                    expandedSections.insert(section)
                } else {
                    expandedSections.remove(section)
                }
            }
        )
    }

    private func categoryBinding(for category: String) -> Binding<Bool> {
        Binding(
            get: { expandedCategories.contains(category) },
            set: { isExpanded in
                if isExpanded {
                    expandedCategories.insert(category)
                } else {
                    expandedCategories.remove(category)
                }
            }
        )
    }

    // MARK: - 1. Device Info Header (Compact)

    private var deviceInfoHeader: some View {
        HStack(spacing: 16) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.2))
                    .frame(width: 56, height: 56)

                Image(systemName: device.displayIcon)
                    .font(.system(size: 24))
                    .foregroundColor(.blue)
            }

            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(device.displayName)
                    .font(.headline)
                    .lineLimit(1)

                if let productId = device.productId {
                    Text(productId)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if let mac = device.mac {
                    Text(mac)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // Firmware badge
            if let firmVer = device.firmVer {
                Text("v\(firmVer)")
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(4)
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    // MARK: - 2.1 Transport Action Buttons

    private var transportActionButtons: some View {
        HStack(spacing: 12) {
            // Scan BLE Button
            Button {
                viewModel.startBLEScan()
            } label: {
                Label("Scan BLE", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // Connect MQTT Button
            Button {
                viewModel.reconnectMQTT()
            } label: {
                Label("Connect MQTT", systemImage: "cloud")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - 3.5 WiFi Manager Section (Collapsible)

    private var wifiManagerSection: some View {
        VStack(spacing: 0) {
            DisclosureGroup(isExpanded: binding(for: "wifi")) {
                VStack(spacing: 12) {

                    // Scan button
                    Button {
                        scanWifi()
                    } label: {
                        HStack {
                            if isWifiScanning {
                                ProgressView().scaleEffect(0.8)
                                Text("Scanning... (10s)")
                            } else {
                                Image(systemName: "wifi")
                                Text(scannedNetworks.isEmpty ? "Scan WiFi Networks" : "Re-scan")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(8)
                    }
                    .disabled(isWifiScanning)

                    // Network list
                    if !scannedNetworks.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Found \(scannedNetworks.count) networks — tap to connect")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            ForEach(Array(scannedNetworks.enumerated()), id: \.offset) { _, network in
                                wifiNetworkRow(network)
                            }
                        }
                    }

                    // Connect result
                    if let result = wifiConnectResult {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            Text(result).font(.caption)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                    }

                    if let error = wifiConnectError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.red)
                            Text(error).font(.caption)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Image(systemName: "wifi").foregroundColor(.blue)
                    Text("WiFi Manager").font(.headline)
                    Spacer()
                    if !scannedNetworks.isEmpty {
                        Text("\(scannedNetworks.count)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.gray.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    private func wifiNetworkRow(_ network: RGBIoTWifiInfo) -> some View {
        Button {
            selectedSSID = network.ssid
            selectedAuthType = network.authType
            selectedRSSI = network.rssi
            selectedFreq = network.freq
            wifiPassword = ""
            wifiConnectResult = nil
            wifiConnectError = nil
            showingWifiPasswordSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: wifiSignalIcon(rssi: network.rssi))
                    .foregroundColor(wifiSignalColor(rssi: network.rssi))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(network.ssid)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text("\(network.rssi) dBm")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        if network.freq > 0 {
                            Text(network.freq >= 5000 ? "5 GHz" : "2.4 GHz")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()

                if network.authType > 0 {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color(UIColor.systemBackground))
            .cornerRadius(8)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var wifiPasswordSheet: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Network info header
                VStack(spacing: 10) {
                    Image(systemName: wifiSignalIcon(rssi: selectedRSSI))
                        .font(.system(size: 48))
                        .foregroundColor(wifiSignalColor(rssi: selectedRSSI))

                    Text(selectedSSID)
                        .font(.title2)
                        .fontWeight(.semibold)

                    HStack(spacing: 16) {
                        Label("\(selectedRSSI) dBm", systemImage: "antenna.radiowaves.left.and.right")
                        if selectedFreq > 0 {
                            Label(selectedFreq >= 5000 ? "5 GHz" : "2.4 GHz", systemImage: "wifi.circle")
                        }
                        if selectedAuthType == 0 {
                            Label("Open", systemImage: "lock.open.fill")
                                .foregroundColor(.green)
                        } else {
                            Label("Secured", systemImage: "lock.fill")
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(.top, 20)

                Divider()

                // Password field
                VStack(alignment: .leading, spacing: 8) {
                    if selectedAuthType > 0 {
                        Text("Password")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .padding(.horizontal)

                        SecureField("Enter WiFi password", text: $wifiPassword)
                            .textFieldStyle(.roundedBorder)
                            .textContentType(.password)
                            .padding(.horizontal)
                    } else {
                        Text("Open network — no password required")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                    }
                }

                // Connect button
                Button {
                    connectWifi(ssid: selectedSSID, authType: selectedAuthType)
                } label: {
                    HStack {
                        if isWifiConnecting {
                            ProgressView().scaleEffect(0.8).tint(.white)
                            Text("Connecting...")
                        } else {
                            Image(systemName: "wifi")
                            Text("Connect")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
                }
                .disabled(isWifiConnecting || (selectedAuthType > 0 && wifiPassword.isEmpty))
                .padding(.horizontal)

                Spacer()
            }
            .navigationTitle("Connect to WiFi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        showingWifiPasswordSheet = false
                    }
                    .disabled(isWifiConnecting)
                }
            }
        }
    }

    private func wifiSignalIcon(rssi: Int) -> String {
        switch rssi {
        case _ where rssi >= -60: return "wifi"
        case _ where rssi >= -75: return "wifi.2.bar"
        default: return "wifi.1.bar"
        }
    }

    private func wifiSignalColor(rssi: Int) -> Color {
        switch rssi {
        case _ where rssi >= -60: return .green
        case _ where rssi >= -75: return .orange
        default: return .red
        }
    }

    private func scanWifi() {
        guard let sdk = IoTAppCore.current else {
            wifiConnectError = "SDK not initialized"
            return
        }
        isWifiScanning = true
        scannedNetworks = []
        wifiConnectResult = nil
        wifiConnectError = nil

        sdk.deviceCmdHandler.requestScanWifi(devId: device.id, infNo: 0, time: 10) { result in
            DispatchQueue.main.async {
                self.isWifiScanning = false
                switch result {
                case .success(let networks):
                    self.scannedNetworks = networks.sorted { $0.rssi > $1.rssi }
                case .failure(let errorCode):
                    self.wifiConnectError = "Scan failed (code \(errorCode))"
                }
            }
        }
    }

    private func connectWifi(ssid: String, authType: Int) {
        guard let sdk = IoTAppCore.current else { return }
        isWifiConnecting = true

        sdk.deviceCmdHandler.requestConnectWifi(devId: device.id, infNo: 0, ssid: ssid, pwd: wifiPassword) { result in
            DispatchQueue.main.async {
                self.isWifiConnecting = false
                self.showingWifiPasswordSheet = false
                switch result {
                case .success(let connectivity):
                    let connected = connectivity.isWiFiConnected ?? false
                    self.wifiConnectResult = connected
                        ? "Connected to \"\(ssid)\" successfully"
                        : "Connection to \"\(ssid)\" initiated"
                    self.wifiConnectError = nil
                case .failure(let errorCode):
                    self.wifiConnectError = "Failed to connect to \"\(ssid)\" (code \(errorCode))"
                    self.wifiConnectResult = nil
                }
            }
        }
    }

    // MARK: - 3. Quick Actions Section (Collapsible)

    private var quickActionsSection: some View {
        VStack(spacing: 0) {
            DisclosureGroup(isExpanded: binding(for: "quickActions")) {
                VStack(spacing: 12) {
                    // ON / OFF / Get State buttons
                    HStack(spacing: 12) {
                        // ON Button
                        Button {
                            executeQuickAction(attrValue: "1,1")
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: "power")
                                    .font(.title2)
                                Text("ON")
                                    .font(.caption)
                                    .fontWeight(.medium)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.green.opacity(0.15))
                            .foregroundColor(.green)
                            .cornerRadius(10)
                        }

                        // OFF Button
                        Button {
                            executeQuickAction(attrValue: "1,0")
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: "power")
                                    .font(.title2)
                                Text("OFF")
                                    .font(.caption)
                                    .fontWeight(.medium)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.gray.opacity(0.15))
                            .foregroundColor(.gray)
                            .cornerRadius(10)
                        }

                        // Get State Button
                        Button {
                            viewModel.getDeviceState()
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: "info.circle")
                                    .font(.title2)
                                Text("State")
                                    .font(.caption)
                                    .fontWeight(.medium)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.blue.opacity(0.15))
                            .foregroundColor(.blue)
                            .cornerRadius(10)
                        }
                    }

                    // State description if available
                    if !viewModel.stateDescription.isEmpty {
                        Text(viewModel.stateDescription)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                    }

                    // Last result or error
                    if let result = viewModel.lastOperationResult {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(result)
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                    }

                    if let error = viewModel.lastOperationError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.red)
                            Text(error)
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.orange)
                    Text("Quick Actions")
                        .font(.headline)
                    Spacer()
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    // MARK: - 4. All Commands Section (Collapsible)

    private var allCommandsSection: some View {
        VStack(spacing: 0) {
            DisclosureGroup(isExpanded: binding(for: "allCommands")) {
                VStack(spacing: 8) {
                    // 8 category groups with nested commands
                    ForEach(CommandCategory.allCases.sorted { $0.sortOrder < $1.sortOrder }, id: \.self) { category in
                        commandCategoryGroup(category)
                    }

                    // Show parameter form when command selected
                    if let command = selectedCommand {
                        Divider()
                            .padding(.vertical, 8)

                        selectedCommandForm(command: command)
                    }
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Image(systemName: "terminal")
                        .foregroundColor(.teal)
                    Text("All Commands")
                        .font(.headline)
                    Spacer()
                    Text("24")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(4)
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    private func commandCategoryGroup(_ category: CommandCategory) -> some View {
        let commands = DeviceCommand.commands(in: category)

        return DisclosureGroup(isExpanded: categoryBinding(for: category.rawValue)) {
            VStack(spacing: 4) {
                ForEach(commands) { command in
                    commandRow(command)
                }
            }
            .padding(.leading, 8)
        } label: {
            HStack {
                Image(systemName: category.icon)
                    .frame(width: 20)
                    .foregroundColor(.secondary)
                Text(category.rawValue)
                    .font(.subheadline)
                Spacer()
                Text("\(commands.count)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func commandRow(_ command: DeviceCommand) -> some View {
        Button {
            selectCommand(command)
        } label: {
            HStack {
                Text(command.displayName)
                    .font(.subheadline)
                    .foregroundColor(selectedCommand == command ? .blue : .primary)
                Spacer()
                if selectedCommand == command {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.blue)
                        .font(.caption)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(selectedCommand == command ? Color.blue.opacity(0.1) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func selectedCommandForm(command: DeviceCommand) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Command header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(command.displayName)
                        .font(.headline)
                    Text(command.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    selectedCommand = nil
                    parameterValues.removeAll()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }

            // Parameter form
            CommandParameterFormView(
                command: command,
                deviceId: device.id,
                parameterValues: $parameterValues
            )

            // OTA: "pick version from cloud" shortcut. Resolves the OTA URL via
            // the two cloud version APIs instead of pasting it by hand. The
            // manual URL form above is kept as a fallback.
            if command == .updateDeviceSoftware {
                Button {
                    showingOtaVersionPicker = true
                } label: {
                    HStack {
                        Image(systemName: "icloud.and.arrow.down")
                        Text("Pick version from cloud")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.purple.opacity(0.15))
                    .foregroundColor(.purple)
                    .cornerRadius(10)
                }
                .disabled(isExecutingCommand)

                Text("Or fill the fields above and tap Execute to send a manual OTA URL.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Execute button
            Button {
                executeSelectedCommand(command)
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Execute")
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .disabled(isExecutingCommand)
        }
        .padding()
        .background(Color.blue.opacity(0.05))
        .cornerRadius(10)
    }

    // MARK: - 5. System Actions Section (Collapsible)

    private var systemActionsSection: some View {
        VStack(spacing: 0) {
            DisclosureGroup(isExpanded: binding(for: "systemActions")) {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        // Reboot Button
                        Button {
                            showingRebootConfirm = true
                        } label: {
                            HStack {
                                Image(systemName: "arrow.clockwise")
                                Text("Reboot")
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.orange.opacity(0.15))
                            .foregroundColor(.orange)
                            .cornerRadius(8)
                        }

                        // Reset Button
                        Button {
                            showingResetConfirm = true
                        } label: {
                            HStack {
                                Image(systemName: "arrow.counterclockwise")
                                Text("Reset")
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.purple.opacity(0.15))
                            .foregroundColor(.purple)
                            .cornerRadius(8)
                        }
                    }

                    // Delete Button (full width)
                    Button {
                        showingDeleteConfirm = true
                    } label: {
                        HStack {
                            Image(systemName: "trash.fill")
                            Text("Delete Device")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.red.opacity(0.15))
                        .foregroundColor(.red)
                        .cornerRadius(8)
                    }

                    Text("Reboot restarts the device. Reset restores factory defaults. Delete removes the device from your account.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Image(systemName: "gearshape.2")
                        .foregroundColor(.purple)
                    Text("System Actions")
                        .font(.headline)
                    Spacer()
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    // MARK: - 6. Execution History Section (Collapsible)

    private var executionHistorySection: some View {
        VStack(spacing: 0) {
            DisclosureGroup(isExpanded: binding(for: "history")) {
                VStack(spacing: 8) {
                    if viewModel.executionHistory.isEmpty {
                        Text("No commands executed yet")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                    } else {
                        // Clear history button
                        HStack {
                            Spacer()
                            Button("Clear History") {
                                viewModel.clearHistory()
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                        .padding(.bottom, 4)

                        // History list
                        ForEach(viewModel.executionHistory) { execution in
                            executionRow(execution)
                        }
                    }
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundColor(.indigo)
                    Text("Execution History")
                        .font(.headline)
                    Spacer()
                    if !viewModel.executionHistory.isEmpty {
                        Text("\(viewModel.executionHistory.count)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.gray.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }

    private func executionRow(_ execution: CommandExecution) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                // Result indicator
                Image(systemName: execution.result?.isSuccess == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundColor(execution.result?.isSuccess == true ? .green : .red)
                    .font(.caption)

                // Command name
                Text(execution.command.displayName)
                    .font(.subheadline)
                    .fontWeight(.medium)

                Spacer()

                // Expand/collapse button for response data
                if execution.responseData.hasData {
                    Button {
                        viewModel.toggleHistoryExpanded(execution.id)
                    } label: {
                        Image(systemName: execution.isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                // Timestamp
                Text(execution.formattedTimestamp)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            // Transport badge and copy button
            HStack {
                Text(execution.transport.displayName)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.1))
                    .foregroundColor(.blue)
                    .cornerRadius(4)

                // Show "Has Data" badge if response data exists
                if execution.responseData.hasData {
                    Text("Has Data")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.1))
                        .foregroundColor(.purple)
                        .cornerRadius(4)
                }

                Spacer()

                // Copy to clipboard button
                if execution.responseData.hasData {
                    Button {
                        copyResponseToClipboard(execution)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                }
            }

            // Result message
            if let result = execution.result {
                Text(result.message)
                    .font(.caption)
                    .foregroundColor(result.isSuccess ? .secondary : .red)
                    .lineLimit(execution.isExpanded ? nil : 2)
            }

            // Expanded response data view
            if execution.isExpanded && execution.responseData.hasData {
                ResponseDataView(responseData: execution.responseData)
            }
        }
        .padding(10)
        .background(Color(UIColor.systemGray5))
        .cornerRadius(8)
    }

    /// Copy response data to clipboard
    private func copyResponseToClipboard(_ execution: CommandExecution) {
        let text = execution.responseData.formattedDescription
        UIPasteboard.general.string = text
        // Show brief feedback via lastOperationResult
        viewModel.lastOperationResult = "Response copied to clipboard"
    }

    // MARK: - Command Execution

    private func selectCommand(_ command: DeviceCommand) {
        selectedCommand = command
        parameterValues.removeAll()
        // Initialize with default values and device ID
        for param in command.parameters {
            if param.name == "devId" {
                parameterValues[param.name] = device.id
            } else if param.name == "elements", let elementIds = device.elementIds, !elementIds.isEmpty {
                // Auto-fill with all device elements
                parameterValues[param.name] = elementIds.map { String($0) }.joined(separator: ",")
            } else if !param.defaultValue.isEmpty {
                parameterValues[param.name] = param.defaultValue
            }
        }
    }

    private func executeQuickAction(attrValue: String) {
        viewModel.controlAttrValue = attrValue
        // Send to all device elements
        if let elementIds = device.elementIds, !elementIds.isEmpty {
            viewModel.controlElements = elementIds.map { String($0) }.joined(separator: ",")
        } else {
            viewModel.controlElements = "0"
        }
        viewModel.sendControl()
    }

    private func executeSelectedCommand(_ command: DeviceCommand) {
        guard let sdk = IoTAppCore.current else {
            viewModel.lastOperationError = "SDK not initialized"
            return
        }

        isExecutingCommand = true

        Task {
            do {
                let result = try await executeCommandAsync(command, handler: sdk.deviceCmdHandler)
                await MainActor.run {
                    viewModel.lastOperationResult = result
                    viewModel.lastOperationError = nil
                    viewModel.addToHistory(
                        command: command.rawValue,
                        parameters: parameterValues,
                        result: result,
                        isSuccess: true
                    )
                    isExecutingCommand = false
                }
            } catch {
                await MainActor.run {
                    viewModel.lastOperationError = error.localizedDescription
                    viewModel.lastOperationResult = nil
                    viewModel.addToHistory(
                        command: command.rawValue,
                        parameters: parameterValues,
                        result: error.localizedDescription,
                        isSuccess: false
                    )
                    isExecutingCommand = false
                }
            }
        }
    }

    // MARK: - Command Execution Async

    private func executeCommandAsync(_ command: DeviceCommand, handler: RGBIotDeviceCmdHandler) async throws -> String {
        switch command {
        case .getDeviceState:
            return try await executeGetDeviceState(handler: handler)
        case .controlDevice:
            return try await executeControlDevice(handler: handler)
        case .controlDeviceGroup:
            return try await executeControlDeviceGroup(handler: handler)
        case .controlDeviceLocation:
            return try await executeControlDeviceLocation(handler: handler)
        case .settingAttribute:
            return try await executeSettingAttribute(handler: handler)
        case .setCountdown:
            return try await executeSetCountdown(handler: handler)
        case .cancelCountdown:
            return try await executeCancelCountdown(handler: handler)
        case .connect:
            return try await executeConnect(handler: handler)
        case .unbindDeviceGroup:
            return try await executeUnbindDeviceGroup(handler: handler)
        case .requestScanWifi:
            return try await executeRequestScanWifi(handler: handler)
        case .requestConnectWifi:
            return try await executeRequestConnectWifi(handler: handler)
        case .activeSmart:
            return executeActiveSmart(handler: handler)
        case .bindDeviceSmartTrigger:
            return try await executeBindDeviceSmartTrigger(handler: handler)
        case .unbindDeviceSmartTrigger:
            return try await executeUnbindDeviceSmartTrigger(handler: handler)
        case .bindDeviceSmartCmd:
            return try await executeBindDeviceSmartCmd(handler: handler)
        case .unbindDeviceSmartCmd:
            return try await executeUnbindDeviceSmartCmd(handler: handler)
        case .sendVendorMsgBytes:
            return executeSendVendorMsgBytes(handler: handler)
        case .sendVendorMsgJson:
            return executeSendVendorMsgJson(handler: handler)
        case .startWileDirectBle:
            return try await executeStartWileDirectBle(handler: handler)
        case .stopWileDirectBle:
            return executeStopWileDirectBle(handler: handler)
        case .checkDeviceSoftwareVersion:
            return try await executeCheckDeviceSoftwareVersion(handler: handler)
        case .updateDeviceSoftware:
            return try await executeUpdateDeviceSoftware(handler: handler)
        case .resetDevice:
            return try await executeResetDevice(handler: handler)
        case .rebootDevice:
            return try await executeRebootDevice(handler: handler)
        case .getLogAttrBlocks:
            return try await executeGetLogAttrBlocks(handler: handler)
        }
    }

    // MARK: - Device State & Control Commands
    // TODO: T-832 - Fix timeout handling properly

    private func executeGetDeviceState(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.getDeviceState(devId: devId, timeOut: 10, completion: GetDeviceStateClosureAdapter { result in
                switch result {
                case .success(let state):
                    continuation.resume(returning: "Device state retrieved: deviceId=\(state.deviceId), elementStates=\(state.elementStates), timeOffset=\(state.timeOffset)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeControlDevice(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let elements = parseIntArray(parameterValues["elements"] ?? "0")
        // Combine attribute and values into attrValue array
        let attribute = Int(parameterValues["attribute"] ?? "1") ?? 1
        let values = parseIntArray(parameterValues["values"] ?? "")
        let attrValue = [attribute] + values
        return try await withCheckedThrowingContinuation { continuation in
            handler.controlDevice(devId: devId, elements: elements, attrValue: attrValue, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Control sent successfully. ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeControlDeviceGroup(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let groupAddr = Int(parameterValues["groupAddr"] ?? "49153") ?? 49153
        // Combine attribute and values into attrValue array
        let attribute = Int(parameterValues["attribute"] ?? "1") ?? 1
        let values = parseIntArray(parameterValues["values"] ?? "")
        let attrValue = [attribute] + values
        let targetDevType = Int(parameterValues["targetDevType"] ?? "0") ?? 0
        return try await withCheckedThrowingContinuation { continuation in
            handler.controlDeviceGroup(groupAddr: groupAddr, attrValue: attrValue, targetDevType: targetDevType, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Group control sent. ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeControlDeviceLocation(handler: RGBIotDeviceCmdHandler) async throws -> String {
        // Combine attribute and values into attrValue array
        let attribute = Int(parameterValues["attribute"] ?? "1") ?? 1
        let values = parseIntArray(parameterValues["values"] ?? "")
        let attrValue = [attribute] + values
        let targetDevType = Int(parameterValues["targetDevType"] ?? "0") ?? 0
        return try await withCheckedThrowingContinuation { continuation in
            handler.controlDeviceLocation(attrValue: attrValue, targetDevType: targetDevType, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Location control sent. ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeSettingAttribute(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let element = Int(parameterValues["element"] ?? "0") ?? 0
        let attrValue = parseIntArray(parameterValues["attrValue"] ?? "")
        return try await withCheckedThrowingContinuation { continuation in
            handler.settingAttribute(devId: devId, element: element, attrValue: attrValue, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Setting applied. ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeSetCountdown(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let elements = parseIntArray(parameterValues["elements"] ?? "0")
        let attrValueStart = parseIntArray(parameterValues["attrValueStart"] ?? "")
        let attrValueStop = parseIntArray(parameterValues["attrValueStop"] ?? "")
        let minutes = Int(parameterValues["minutes"] ?? "30") ?? 30
        return try await withCheckedThrowingContinuation { continuation in
            handler.setCountdown(
                devId: devId,
                elements: elements,
                attrValueStart: attrValueStart,
                attrValueStop: attrValueStop,
                minutes: minutes,
                completion: SetDeviceCountdownClosureAdapter { result in
                    switch result {
                    case .success(let report):
                        // Print the 5 report fields so the dev can confirm the
                        // real 0x0E frame layout (KN-1 vs KN-2) on hardware.
                        continuation.resume(returning: """
                        Countdown started.
                        elms=\(report.elms)
                        minutes=\(report.minutes)
                        timeStart=\(report.timeStart)
                        attrStart=\(report.attrStart)
                        attrStop=\(report.attrStop)
                        """)
                    case .failure(let errorCode):
                        continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                    }
                }
            )
        }
    }

    private func executeCancelCountdown(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let elements = parseIntArray(parameterValues["elements"] ?? "")
        return try await withCheckedThrowingContinuation { continuation in
            handler.cancelCountdown(devId: devId, elements: elements) { status in
                switch status {
                case .success:
                    let scope = elements.isEmpty ? "all countdowns" : "elements \(elements)"
                    continuation.resume(returning: "Countdown cancelled (\(scope))")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    // MARK: - Connection & Binding Commands

    private func executeConnect(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let groupAddr = Int(parameterValues["groupAddr"] ?? "49153") ?? 49153
        let oldGroupAddr = Int(parameterValues["oldGroupAddr"] ?? "0") ?? 0
        return try await withCheckedThrowingContinuation { continuation in
            handler.bindDeviceGroup(devId: devId, groupAddr: groupAddr, oldGroupAddr: oldGroupAddr, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Device bound to group \(groupAddr) (old \(oldGroupAddr)). ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    private func executeUnbindDeviceGroup(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let elements = parseIntArray(parameterValues["elements"] ?? "0")
        let groupAddr = Int(parameterValues["groupAddr"] ?? "49153") ?? 49153
        return try await withCheckedThrowingContinuation { continuation in
            handler.unbindDeviceGroup(devId: devId, elements: elements, groupAddr: groupAddr, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Device unbound from group \(groupAddr). ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    // MARK: - WiFi Operations Commands

    private func executeRequestScanWifi(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.requestScanWifi(devId: devId, infNo: 0, time: 10) { result in
                switch result {
                case .success(let networks):
                    let networkList = networks.map { $0.ssid ?? "Unknown" }.joined(separator: ", ")
                    continuation.resume(returning: "Found \(networks.count) networks: \(networkList)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    private func executeRequestConnectWifi(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let ssid = parameterValues["ssid"] ?? ""
        let pwd = parameterValues["pwd"] ?? ""
        return try await withCheckedThrowingContinuation { continuation in
            handler.requestConnectWifi(devId: devId, infNo: 0, ssid: ssid, pwd: pwd) { result in
                switch result {
                case .success(let connectivity):
                    let connected = connectivity.isWiFiConnected ?? false
                    continuation.resume(returning: "WiFi connection \(connected ? "successful" : "initiated")")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    // MARK: - Smart Automation Commands

    private func executeActiveSmart(handler: RGBIotDeviceCmdHandler) -> String {
        let smid = Int(parameterValues["smid"] ?? "0") ?? 0
        handler.activeSmart(smid: smid)
        return "Smart automation \(smid) activated (fire-and-forget)"
    }

    private func executeBindDeviceSmartTrigger(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let smid = Int(parameterValues["smid"] ?? "0") ?? 0
        let smartSubType = Int(parameterValues["smartSubType"] ?? "66") ?? 66
        let devId = parameterValues["devId"] ?? device.id
        let typeTrigger = Int(parameterValues["typeTrigger"] ?? "0") ?? 0
        let elm = Int(parameterValues["elm"] ?? "0") ?? 0
        let condition = Int(parameterValues["condition"] ?? "0") ?? 0
        let attrValueCondition = parseIntArray(parameterValues["attrValueCondition"] ?? "")
        let elmExt: Int? = parameterValues["elmExt"].flatMap { Int($0) }
        let conditionExt: Int? = parameterValues["conditionExt"].flatMap { Int($0) }
        let attrValueConditionExt: [Int]? = parameterValues["attrValueConditionExt"].map { parseIntArray($0) }
        let timeCfg: [Int]? = parameterValues["timeCfg"].map { parseIntArray($0) }
        let timeJob: [Int]? = parameterValues["timeJob"].map { parseIntArray($0) }

        return try await withCheckedThrowingContinuation { continuation in
            handler.bindDeviceSmartTrigger(
                smid: smid,
                smartSubType: smartSubType,
                devId: devId,
                typeTrigger: typeTrigger,
                elm: elm,
                condition: condition,
                attrValueCondition: attrValueCondition,
                elmExt: elmExt,
                conditionExt: conditionExt,
                attrValueConditionExt: attrValueConditionExt,
                timeCfg: timeCfg,
                timeJob: timeJob,
                triggerCondStatus: nil,
                completion: SmartBindTriggerClosureAdapter { result in
                    switch result {
                    case .success(let cfm):
                        continuation.resume(returning: "Smart trigger bound. cfm: \(cfm)")
                    case .failure(let errorCode):
                        continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                    }
                }
            )
        }
    }

    private func executeUnbindDeviceSmartTrigger(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let smid = Int(parameterValues["smid"] ?? "0") ?? 0
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.unbindDeviceSmartTrigger(smid: smid, devId: devId, conditionStatus: nil) { result in
                switch result {
                case .success:
                    continuation.resume(returning: "Smart trigger unbound.")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    private func executeBindDeviceSmartCmd(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let smid = Int(parameterValues["smid"] ?? "0") ?? 0
        let devId = parameterValues["devId"] ?? device.id
        let elm = Int(parameterValues["elm"] ?? "0") ?? 0
        let attrValue = parseIntArray(parameterValues["attrValue"] ?? "")
        let delay = Int(parameterValues["delay"] ?? "0") ?? 0
        let devType = Int(parameterValues["devType"] ?? "0") ?? 0
        let elmCmd = RGBSmartElmCmd(reversing: 0, delay: delay, cmd: attrValue)
        return try await withCheckedThrowingContinuation { continuation in
            handler.bindDeviceSmartCmd(
                smid: smid,
                devId: devId,
                devType: devType,
                smartElmCmds: [elm: elmCmd],
                completion: SmartBindCmdClosureAdapter { result in
                    switch result {
                    case .success(let cfm):
                        continuation.resume(returning: "Smart command bound. cfm: \(cfm)")
                    case .failure(let errorCode):
                        continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                    }
                }
            )
        }
    }

    private func executeUnbindDeviceSmartCmd(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let smid = Int(parameterValues["smid"] ?? "0") ?? 0
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.unbindDeviceSmartCmd(smid: smid, devId: devId, completion: AckClosureAdapter { result in
                switch result {
                case .success(let ack):
                    continuation.resume(returning: "Smart command unbound. ACK: \(ack)")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            })
        }
    }

    // MARK: - Vendor Message Commands

    private func executeSendVendorMsgBytes(handler: RGBIotDeviceCmdHandler) -> String {
        let devId = parameterValues["devId"] ?? device.id
        let typeMsg = UInt8(parameterValues["typeMsg"] ?? "0") ?? 0
        let vendorMsg = parseUInt8Array(parameterValues["vendorMsg"] ?? "")
        handler.sendVendorMsg(devId: devId, typeMsg: typeMsg, vendorMsg: vendorMsg)
        return "Vendor message (bytes) sent (fire-and-forget)"
    }

    private func executeSendVendorMsgJson(handler: RGBIotDeviceCmdHandler) -> String {
        let devId = parameterValues["devId"] ?? device.id
        let typeMsg = UInt8(parameterValues["typeMsg"] ?? "0") ?? 0
        let json = parameterValues["json"] ?? "{}"
        handler.sendVendorMsg(devId: devId, typeMsg: typeMsg, json: json)
        return "Vendor message (JSON) sent (fire-and-forget)"
    }

    // MARK: - Wile Direct BLE Commands

    private func executeStartWileDirectBle(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            let callback = SampleWileDirectBleCallback { result in
                switch result {
                case .success(let text): continuation.resume(returning: text)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
            handler.startWileDirectBle(devId: devId, callback: callback)
        }
    }

    private func executeStopWileDirectBle(handler: RGBIotDeviceCmdHandler) -> String {
        handler.stopWileDirectBle()
        return "Wile Direct BLE stopped (fire-and-forget)"
    }

    // MARK: - OTA & System Commands

    private func executeCheckDeviceSoftwareVersion(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.checkDeviceSoftwareVersion(devId: devId) { result in
                switch result {
                case .success(let info):
                    let desc = """
                    Version: \(info.softwareVersion)
                    Package Type: \(info.softwarePackageType)
                    OTA Type: \(info.softwareOtaType)
                    Version Code: \(info.softwareVersionCode.map { String($0) }.joined(separator: "."))
                    """
                    continuation.resume(returning: desc)
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    private func executeUpdateDeviceSoftware(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let urlOta = parameterValues["urlOta"] ?? ""
        let forceHttpNonSecure = (parameterValues["forceHttpNonSecure"] ?? "false").lowercased() == "true"

        // versionCode as dot/comma-separated bytes, e.g. "3.0.75" or "3,0,75".
        let versionCode: [UInt8] = (parameterValues["versionCode"] ?? "")
            .split(whereSeparator: { $0 == "." || $0 == "," })
            .compactMap { UInt8($0.trimmingCharacters(in: .whitespaces)) }

        return try await withCheckedThrowingContinuation { continuation in
            handler.updateDeviceSoftware(
                devId: devId,
                urlOta: urlOta,
                versionCode: versionCode,
                forceHttpNonSecure: forceHttpNonSecure,
                completion: AckClosureAdapter { result in
                    switch result {
                    case .success(let ackStatus):
                        continuation.resume(returning: "OTA update command sent (ack=\(ackStatus))")
                    case .failure(let errorCode):
                        continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                    }
                }
            )
        }
    }

    private func executeResetDevice(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.resetDevice(devId: devId) { result in
                switch result {
                case .success:
                    continuation.resume(returning: "Device reset to factory defaults")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    private func executeRebootDevice(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        return try await withCheckedThrowingContinuation { continuation in
            handler.rebootDevice(devId: devId) { result in
                switch result {
                case .success:
                    continuation.resume(returning: "Device rebooted successfully")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
        }
    }

    // MARK: - Log Commands

    private func executeGetLogAttrBlocks(handler: RGBIotDeviceCmdHandler) async throws -> String {
        let devId = parameterValues["devId"] ?? device.id
        let element = Int(parameterValues["element"] ?? "0") ?? 0
        let attr = Int(parameterValues["attr"] ?? "0") ?? 0
        let timeCheckpoint = Int64(parameterValues["timeCheckpoint"] ?? "0") ?? 0
        return try await withCheckedThrowingContinuation { continuation in
            let adapter = GetLogAttrBlockClosureAdapter { result in
                switch result {
                case .success(let blocks):
                    continuation.resume(returning: "Retrieved \(blocks.count) log blocks")
                case .failure(let errorCode):
                    continuation.resume(throwing: NSError(domain: "DeviceControl", code: errorCode, userInfo: [NSLocalizedDescriptionKey: "Failed (code \(errorCode))"]))
                }
            }
            handler.getLogAttrBlocks(devId: devId, element: element, attr: attr, timeCheckpoint: timeCheckpoint, completion: adapter)
        }
    }

    // MARK: - Parameter Parsing Helpers

    private func parseIntArray(_ string: String) -> [Int] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed
            .components(separatedBy: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    }

    private func parseUInt8Array(_ string: String) -> [UInt8] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed
            .components(separatedBy: ",")
            .compactMap { UInt8($0.trimmingCharacters(in: .whitespaces)) }
    }
}

// MARK: - Response Data View

/// A view to display formatted response data from command execution
struct ResponseDataView: View {
    let responseData: CommandResponseData

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack {
                Image(systemName: "doc.text")
                    .foregroundColor(.purple)
                Text("Response Data")
                    .font(.caption)
                    .fontWeight(.semibold)
                Spacer()
            }

            // Content based on response type
            switch responseData {
            case .deviceStateDescription(let description):
                deviceStateDescriptionView(description)
            case .ackCode(let code):
                ackCodeView(code)
            case .connectivity(let connections):
                connectivityView(connections)
            case .wifiNetworks(let networks):
                wifiNetworksView(networks)
            case .logBlocks(let count):
                logBlocksView(count)
            case .none:
                EmptyView()
            }
        }
        .padding(10)
        .background(Color.purple.opacity(0.05))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.purple.opacity(0.2), lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private func deviceStateDescriptionView(_ description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Device State:")
                .font(.caption)
                .fontWeight(.medium)

            Text(description)
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.primary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ackCodeView(_ code: Int) -> some View {
        HStack {
            Text("ACK Code:")
                .font(.caption)
                .foregroundColor(.secondary)
            Text("\(code)")
                .font(.system(.caption, design: .monospaced))
                .fontWeight(.medium)
        }
    }

    private func connectivityView(_ connections: [ConnectivityInfo]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(connections.enumerated()), id: \.offset) { index, conn in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Interface \(index)")
                        .font(.caption)
                        .fontWeight(.medium)

                    HStack(spacing: 12) {
                        Label(
                            conn.isWiFiConnected ? "WiFi On" : "WiFi Off",
                            systemImage: conn.isWiFiConnected ? "wifi" : "wifi.slash"
                        )
                        .font(.caption2)
                        .foregroundColor(conn.isWiFiConnected ? .green : .gray)

                        Label(
                            conn.isCloudConnected ? "Cloud On" : "Cloud Off",
                            systemImage: conn.isCloudConnected ? "cloud.fill" : "cloud"
                        )
                        .font(.caption2)
                        .foregroundColor(conn.isCloudConnected ? .green : .gray)
                    }

                    if let ssid = conn.wifiSSID {
                        Text("SSID: \(ssid)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    if let rssi = conn.wifiSignalStrength {
                        Text("Signal: \(rssi) dBm")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.leading, 8)
            }
        }
    }

    private func wifiNetworksView(_ networks: [WifiNetworkInfo]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Found \(networks.count) networks")
                .font(.caption)
                .fontWeight(.medium)

            ForEach(Array(networks.enumerated()), id: \.offset) { _, network in
                HStack {
                    Image(systemName: "wifi")
                        .font(.caption2)
                        .foregroundColor(.blue)
                    Text(network.ssid)
                        .font(.caption2)
                }
            }
        }
    }

    private func logBlocksView(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Log Blocks: \(count) entries")
                .font(.caption)
                .fontWeight(.medium)

            if count == 0 {
                Text("No log data available")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationView {
        Text("Preview requires actual IoTDevice from API")
    }
}

/// Sample-app adapter: resolves once with the first terminal-ish event (connected / error).
private final class SampleWileDirectBleCallback: IoTWileDirectBleCallback {
    private var resolve: ((Result<String, Error>) -> Void)?
    init(resolve: @escaping (Result<String, Error>) -> Void) { self.resolve = resolve }
    private func finish(_ r: Result<String, Error>) { resolve?(r); resolve = nil }
    func onDiscovering() { print("[WileDirect] discovering…") }
    func onConnected() { finish(.success("Wile Direct BLE connected — requestScanWifi/requestConnectWifi now go over BLE")) }
    func onDisconnected() { finish(.success("Wile Direct BLE disconnected")) }
    func onError(errorCode: Int) {
        finish(.failure(NSError(domain: "WileDirectBle", code: errorCode,
                                userInfo: [NSLocalizedDescriptionKey: "startWileDirectBle error \(errorCode)"])))
    }
}
