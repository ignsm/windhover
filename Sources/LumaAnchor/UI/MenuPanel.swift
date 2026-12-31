import SwiftUI

/// Compact control panel shown from the menu bar icon.
struct MenuPanel: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            HStack(spacing: 8) {
                Button(action: model.toggleOutput) {
                    Text(startTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.phase == .idle ? .accentColor : .red)
                .disabled(model.phase == .idle && !model.glassesConnected)
                Button("Recenter", action: model.recentre)
                    .disabled(!model.isShowing || model.settings.trackingMode == .off)
                    .help(model.settings.combo(for: .recentre).label)
            }
            .controlSize(.large)

            if let error = model.lastError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            controls
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("LumaAnchor").font(.headline)
                Text(statusText).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if model.isShowing {
                Text(String(format: "%.0f fps", model.diagnostics.framesPerSecond))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                Text("Size")
                HStack(spacing: 8) {
                    Slider(value: $model.settings.zoom, in: Settings.zoomRange, step: 0.01)
                        .disabled(model.settings.magnifierOn)
                    Text("\(Int((model.settings.zoom * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
            GridRow {
                Text("")
                HStack(spacing: 8) {
                    Text(String(format: "like %.2f m away", model.settings.distanceMetres))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Fit", action: model.fitZoomToView)
                        .disabled(!model.isShowing || model.settings.content != .desktop)
                        .help("Largest size at which the whole desktop is in view")
                }
                .controlSize(.small)
            }
            GridRow {
                Text("Magnifier")
                HStack(spacing: 8) {
                    Toggle("Magnifier", isOn: $model.settings.magnifierOn)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help(model.settings.combo(for: .toggleMagnifier).label)
                    Slider(value: $model.settings.magnifierZoom, in: Settings.magnifierRange, step: 0.05)
                        .disabled(!model.settings.magnifierOn)
                    Text("\(Int((model.settings.magnifierZoom * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
            GridRow {
                Text("Tracking")
                Picker("Tracking", selection: $model.settings.trackingMode) {
                    ForEach(TrackingMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            GridRow {
                Text("Stabilization")
                HStack(spacing: 8) {
                    Picker("Stabilization", selection: $model.settings.preset) {
                        ForEach(StabilizationPreset.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("On", isOn: $model.settings.stabilizationEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help(model.settings.combo(for: .toggleStabilization).label)
                }
            }
            GridRow {
                Text("Refresh rate")
                Picker("Refresh rate", selection: $model.settings.refreshRate) {
                    Text("Highest").tag(0)
                    ForEach(model.refreshRates, id: \.self) { Text("\($0) Hz").tag($0) }
                }
            }
            GridRow {
                Text("Follow")
                Toggle("Keep the monitor in view when I turn away", isOn: $model.settings.keepInView)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("The monitor stays fixed until a head turn would cut it off, then moves along at the edge")
            }
            GridRow {
                Text("Show")
                Picker("Show", selection: $model.settings.content) {
                    ForEach(ContentSource.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        .labelsHidden()
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Advanced Settings…") { open("advanced") }
                Button("Diagnostics…") { open("diagnostics") }
            }
            HStack(spacing: 8) {
                Button("Reset to Defaults", action: model.resetToDefaults)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
    }

    private var startTitle: String {
        switch model.phase {
        case .idle: "Start"
        case .starting: "Starting…"
        case .showing: "Stop"
        case .waitingForGlasses: "Stop waiting"
        }
    }

    private var statusText: String {
        switch model.phase {
        case .waitingForGlasses: return "Glasses unplugged. Output resumes when they return."
        case .showing where !model.trackerInfo.firmware.isEmpty && model.settings.trackingMode != .off:
            return "Luma Ultra · firmware \(model.trackerInfo.firmware)"
        default: return model.glassesConnected ? "Luma Ultra connected" : "Glasses not connected"
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
