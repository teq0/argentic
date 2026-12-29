import ArgenticCore
import SwiftUI

struct InspectorView: View {
    @Bindable var model: FractalModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("Panel", selection: $model.inspectorTab) {
                ForEach(InspectorTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)

            switch model.inspectorTab {
            case .color: ColorPanel(model: model)
            case .fractal: FractalPanel(model: model)
            case .size: SizePanel(model: model)
            }
        }
    }
}

// MARK: Colour

private struct ChannelSliders: View {
    let title: String
    @Binding var values: [Double]
    let range: ClosedRange<Double>
    var step = 1.0
    var onChange: () -> Void

    private let names = ["Red", "Green", "Blue"]

    var body: some View {
        Section(title) {
            ForEach(0..<3, id: \.self) { i in
                HStack {
                    Text(names[i]).frame(width: 44, alignment: .leading)
                    Slider(value: binding(i), in: range, step: step)
                    Text(values[i], format: .number.precision(.fractionLength(step < 1 ? 2 : 0)))
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
            }
        }
    }

    private func binding(_ i: Int) -> Binding<Double> {
        Binding(get: { values[i] }, set: { values[i] = $0; onChange() })
    }
}

private struct ColorPanel: View {
    @Bindable var model: FractalModel

    var body: some View {
        Form {
            Section("Mixing") {
                HStack {
                    Picker("Colour model", selection: Binding(get: { model.parameters.blend }, set: { model.chooseBlend($0) })) {
                        ForEach(Catalog.blendGroups.flatMap { Array($0.range) }, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                    }
                    Button {
                        model.stepBlend(up: false)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Previous colour model")
                    .help("Previous colour model")
                    Button {
                        model.stepBlend(up: true)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Next colour model")
                    .help("Next colour model")
                }
                HStack {
                    Picker("RGB order", selection: Binding(get: { model.parameters.rgbOrder }, set: { model.chooseRGBOrder($0) })) {
                        ForEach(Array(Catalog.rgbOrders.enumerated()), id: \.offset) { Text($1).tag($0 + 1) }
                    }
                    Button {
                        model.stepRGBOrder(up: false)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Previous RGB order")
                    .help("Previous RGB order")
                    Button {
                        model.stepRGBOrder(up: true)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Next RGB order")
                    .help("Next RGB order")
                }
                HStack {
                    Text("Colour scale")
                    Slider(value: $model.parameters.renderScale, in: 0...8)
                    Text(model.parameters.renderScale, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit().frame(width: 48, alignment: .trailing)
                }
            }
            ChannelSliders(title: "Steps", values: $model.parameters.colors.step, range: 0...255) { model.recolor() }
            ChannelSliders(title: "Start", values: $model.parameters.colors.start, range: 0...255) { model.recolor() }
            ChannelSliders(title: "Saturation", values: $model.parameters.colors.saturation, range: 0...4, step: 0.01) { model.recolor() }
            ChannelSliders(title: "Offset", values: $model.parameters.colors.offset, range: -255...255) { model.recolor() }
            Button("Reset Colours") {
                model.parameters.colors = ColorControls()
                model.parameters.renderScale = 1
                model.recolor()
            }
        }
        .formStyle(.grouped)
        .onChange(of: model.parameters.renderScale) { model.recolor() }
    }
}

// MARK: Fractal

private struct FractalPanel: View {
    @Bindable var model: FractalModel

    var body: some View {
        Form {
            Section("Iteration") {
                LabeledContent("Max iterations") {
                    TextField("", value: $model.parameters.maxIterations, format: .number)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Stalks & bubbles radius") {
                    TextField("", value: $model.parameters.trapRadius, format: .number)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Scale factor") {
                    TextField("", value: $model.parameters.scaleFactor, format: .number)
                        .multilineTextAlignment(.trailing)
                }
            }
            Section("Lyapunov (renders 30-32)") {
                Toggle("Enable Lyapunov", isOn: Binding(
                    get: { model.isLyapunovEnabled },
                    set: { model.setLyapunovEnabled($0) }
                ))
                Picker("Map", selection: Binding(
                    get: { model.selectedLyapunovMap },
                    set: { model.chooseLyapunovMap($0) }
                )) {
                    ForEach(Catalog.lyapunovMaps) { Text("\($0.id).) \($0.title)").tag($0.id) }
                }
                .disabled(!model.isLyapunovEnabled)
                Picker("Derivative", selection: $model.parameters.lyapunovDerivative) {
                    ForEach(Catalog.lyapunovDerivatives) { Text("\($0.id).) \($0.title)").tag($0.id) }
                }
                .disabled(!model.isLyapunovEnabled)
                Picker("Mapping", selection: $model.parameters.lyapunovMapping) {
                    ForEach(Catalog.lyapunovMappings) { Text("\($0.id).) \($0.title)").tag($0.id) }
                }
                .disabled(!model.isLyapunovEnabled)
                Button("Clear Lyapunov Settings") { model.clearLyapunovSettings() }
                    .disabled(!model.isLyapunovEnabled)
            }
            Section("Julia") {
                Toggle("Julia mode", isOn: $model.parameters.juliaMode)
                LabeledContent("Julia X") {
                    TextField("", value: $model.parameters.juliaX, format: .number)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Julia Y") {
                    TextField("", value: $model.parameters.juliaY, format: .number)
                        .multilineTextAlignment(.trailing)
                }
                Toggle("Inside out", isOn: $model.parameters.insideOut)
                Picker("Coordinates", selection: Binding(
                    get: { model.parameters.coordinateFlag },
                    set: { model.setCoordinateFlag($0) }
                )) {
                    Text("Normal").tag(0)
                    Text("Rotate90 (swap x and y)").tag(1)
                    Text("Rotate90Mirror").tag(2)
                    Text("Mirror").tag(3)
                }
            }
            Section("View") {
                LabeledContent("X min") { viewportField($model.parameters.viewport.xMin) }
                LabeledContent("X max") { viewportField($model.parameters.viewport.xMax) }
                LabeledContent("Y min") { viewportField($model.parameters.viewport.yMin) }
                LabeledContent("Y max") { viewportField($model.parameters.viewport.yMax) }
            }
            Button("Apply") { model.draw() }
                .keyboardShortcut(.return, modifiers: .command)
        }
        .formStyle(.grouped)
    }

    private func viewportField(_ value: Binding<Double>) -> some View {
        TextField("", value: value, format: .number.precision(.significantDigits(1...15)))
            .multilineTextAlignment(.trailing)
    }
}

// MARK: Size

enum CustomImageSize {
    static let dimensionRange = 16...8192

    static func dimensions(width: String, height: String) -> (width: Int, height: Int)? {
        guard let width = parseDimension(width), let height = parseDimension(height) else { return nil }
        return (width, height)
    }

    private static func parseDimension(_ text: String) -> Int? {
        let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let value, dimensionRange.contains(value) else { return nil }
        return value
    }
}

private struct SizePanel: View {
    @Bindable var model: FractalModel
    @State private var customWidth: String
    @State private var customHeight: String
    @FocusState private var focusedDimension: Dimension?

    private enum Dimension: Hashable {
        case width, height
    }

    init(model: FractalModel) {
        self.model = model
        _customWidth = State(initialValue: String(model.customImageWidth))
        _customHeight = State(initialValue: String(model.customImageHeight))
    }

    var body: some View {
        Form {
            Section("Presets") {
                ForEach(Array(Catalog.sizePresets.enumerated()), id: \.offset) { _, size in
                    Button("\(size.width) by \(size.height)") {
                        selectPreset(width: size.width, height: size.height)
                    }
                }
            }
            Section("Custom Size") {
                LabeledContent("Width") {
                    TextField("Pixels", text: $customWidth)
                        .focused($focusedDimension, equals: .width)
                        .multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                LabeledContent("Height") {
                    TextField("Pixels", text: $customHeight)
                        .focused($focusedDimension, equals: .height)
                        .multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                if CustomImageSize.dimensions(width: customWidth, height: customHeight) == nil {
                    Text("Width and height must each be from 16 to 8192 pixels.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Button("Apply Custom Size") { applyCustomSize() }
                    .disabled(CustomImageSize.dimensions(width: customWidth, height: customHeight) == nil)
            }
            Section("Sampling") {
                Picker("Anti-alias", selection: $model.parameters.antiAlias) {
                    Text("Off").tag(1)
                    Text("2:1").tag(2)
                    Text("3:1").tag(3)
                    Text("4:1").tag(4)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func selectPreset(width: Int, height: Int) {
        model.setPresetSize(width: width, height: height)
    }

    private func applyCustomSize() {
        guard let size = CustomImageSize.dimensions(width: customWidth, height: customHeight) else { return }
        focusedDimension = nil
        model.setSize(width: size.width, height: size.height)
        customWidth = String(size.width)
        customHeight = String(size.height)
    }
}
