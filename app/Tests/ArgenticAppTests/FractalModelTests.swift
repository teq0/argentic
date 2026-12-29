import XCTest
import ArgenticCore
import ImageIO
@testable import Argentic

final class FractalModelTests: XCTestCase {
    @MainActor
    func testStepBlendFollowsMenuOrderAndWraps() {
        let model = FractalModel(defaults: nil)
        let blends = Catalog.blendGroups.flatMap { Array($0.range) }
        let original = model.parameters
        model.chooseBlend(blends[0])

        model.stepBlend(up: false)
        XCTAssertEqual(model.parameters.blend, blends.last)
        model.stepBlend(up: true)
        XCTAssertEqual(model.parameters.blend, blends.first)
        for blend in blends.dropFirst() {
            model.stepBlend(up: true)
            XCTAssertEqual(model.parameters.blend, blend)
        }
        for blend in blends.dropLast().reversed() {
            model.stepBlend(up: false)
            XCTAssertEqual(model.parameters.blend, blend)
        }

        model.parameters.blend = original.blend
        XCTAssertEqual(model.parameters, original)
    }

    @MainActor
    func testStepRGBOrderFollowsMenuOrderAndWraps() {
        let model = FractalModel(defaults: nil)
        let original = model.parameters
        let orders = Array(1...Catalog.rgbOrders.count)
        model.chooseRGBOrder(orders[0])

        model.stepRGBOrder(up: false)
        XCTAssertEqual(model.parameters.rgbOrder, orders.last)
        model.stepRGBOrder(up: true)
        XCTAssertEqual(model.parameters.rgbOrder, orders.first)
        for order in orders.dropFirst() {
            model.stepRGBOrder(up: true)
            XCTAssertEqual(model.parameters.rgbOrder, order)
        }
        for order in orders.dropLast().reversed() {
            model.stepRGBOrder(up: false)
            XCTAssertEqual(model.parameters.rgbOrder, order)
        }

        model.parameters.rgbOrder = original.rgbOrder
        XCTAssertEqual(model.parameters, original)
    }

    private struct SeededRandomGenerator: RandomNumberGenerator {
        var state: UInt64 = 123456789

        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    @MainActor
    private func renderedModel() async throws -> FractalModel {
        let model = FractalModel(defaults: nil)
        model.parameters.width = 32
        model.parameters.height = 24
        model.parameters.maxIterations = 8
        model.draw()
        try await waitForRender(model)
        XCTAssertNotNil(model.image)
        return model
    }

    @MainActor
    private func waitForRender(_ model: FractalModel) async throws {
        let deadline = Date().addingTimeInterval(30)
        while model.isRendering && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(model.isRendering, "Render timed out")
    }

    @MainActor
    private func pauseAfterFirstBand(_ model: FractalModel) async throws {
        let deadline = Date().addingTimeInterval(30)
        while model.progress == 0 && model.isRendering && Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertGreaterThan(model.progress, 0)
        XCTAssertLessThan(model.progress, 1)
        model.pause()
        while model.isPausing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertTrue(model.isPaused)
    }

    @MainActor
    func testPauseAndContinueRetainRenderProgress() async throws {
        let model = FractalModel(defaults: nil)
        model.renderingBackend = .cpu
        model.parameters.width = 512
        model.parameters.height = 768
        model.parameters.maxIterations = 512
        model.draw()
        try await pauseAfterFirstBand(model)
        let pausedProgress = model.progress
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(model.progress, pausedProgress)
        XCTAssertTrue(model.isRendering)

        model.continueRender()
        XCTAssertFalse(model.isPaused)
        XCTAssertEqual(model.progress, pausedProgress)
        try await waitForRender(model)
        XCTAssertEqual(model.progress, 1)
        let resumedImage = try XCTUnwrap(model.image)
        let reference = try XCTUnwrap(FractalImage(parameters: model.parameters, backend: .cpu))
        XCTAssertTrue(reference.compute(rows: 0..<reference.height, cancel: CancelToken()))
        reference.colorize(rows: 0..<reference.height, with: model.parameters)
        let referenceImage = try XCTUnwrap(reference.makeCGImage())
        XCTAssertEqual(
            try XCTUnwrap(resumedImage.dataProvider?.data) as Data,
            try XCTUnwrap(referenceImage.dataProvider?.data) as Data
        )
    }

    @MainActor
    func testPauseAndContinueWithMetal() async throws {
        let model = FractalModel(defaults: nil)
        model.renderingBackend = .metal
        model.parameters.width = 64
        model.parameters.height = 96
        model.parameters.maxIterations = 8
        model.draw()
        model.pause()
        let deadline = Date().addingTimeInterval(30)
        while model.isPausing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertTrue(model.isPaused, model.message ?? "")
        model.continueRender()
        try await waitForRender(model)
        XCTAssertEqual(model.progress, 1)
        XCTAssertNotNil(model.image)
    }

    @MainActor
    func testContinueDoesNotStartANewRender() async throws {
        let model = try await renderedModel()
        XCTAssertEqual(model.progress, 1)
        model.continueRender()
        XCTAssertFalse(model.isRendering)
        model.toggleRenderPause()
        XCTAssertFalse(model.isRendering)
        XCTAssertEqual(model.progress, 1)
        model.draw()
        XCTAssertTrue(model.isRendering)
        try await waitForRender(model)
    }

    @MainActor
    func testAbortAndNewDrawDiscardPausedRender() async throws {
        let model = FractalModel(defaults: nil)
        model.renderingBackend = .cpu
        model.parameters.width = 512
        model.parameters.height = 768
        model.parameters.maxIterations = 512
        model.draw()
        try await pauseAfterFirstBand(model)
        model.abort()
        XCTAssertFalse(model.isPaused)
        XCTAssertFalse(model.isRendering)

        model.draw()
        try await pauseAfterFirstBand(model)
        model.parameters.width = 32
        model.parameters.height = 24
        model.parameters.maxIterations = 4
        model.draw()
        XCTAssertFalse(model.isPaused)
        try await waitForRender(model)
        XCTAssertEqual(model.progress, 1)
        XCTAssertEqual(model.image?.width, 32)
        XCTAssertEqual(model.image?.height, 24)
    }

    @MainActor
    func testGPUPrecisionWarningShowsBackendShortcut() async throws {
        let model = FractalModel(defaults: nil)
        model.parameters.width = 32
        model.parameters.height = 24
        model.parameters.maxIterations = 4
        model.parameters.viewport = Viewport(xMin: 1, xMax: 1.00000001, yMin: 1, yMax: 1.00000001)
        model.draw()
        XCTAssertEqual(model.message, "Zoom is beyond single-precision GPU accuracy; try CPU rendering (⌘M) for deeper zooms.")
        try await waitForRender(model)
    }

    func testCustomImageSizeValidation() {
        XCTAssertEqual(CustomImageSize.dimensions(width: "1234", height: "567")?.width, 1234)
        XCTAssertEqual(CustomImageSize.dimensions(width: "1234", height: "567")?.height, 567)
        XCTAssertNotNil(CustomImageSize.dimensions(width: " 16 ", height: "8192"))
        XCTAssertNil(CustomImageSize.dimensions(width: "15", height: "100"))
        XCTAssertNil(CustomImageSize.dimensions(width: "100", height: "8193"))
        XCTAssertNil(CustomImageSize.dimensions(width: "", height: "100"))
        XCTAssertNil(CustomImageSize.dimensions(width: "wide", height: "100"))
    }

    @MainActor
    func testPresetKeepsLastCustomImageSize() async throws {
        let model = FractalModel(defaults: nil)
        model.parameters.maxIterations = 4
        model.setSize(width: 137, height: 91)
        try await waitForRender(model)
        model.setPresetSize(width: 640, height: 480)
        try await waitForRender(model)

        XCTAssertEqual(model.parameters.width, 640)
        XCTAssertEqual(model.parameters.height, 480)
        XCTAssertEqual(model.customImageWidth, 137)
        XCTAssertEqual(model.customImageHeight, 91)
    }

    @MainActor
    func testRandomiseRendersCompatibleSettingsAndPreservesOutputChoices() async throws {
        let model = try await renderedModel()
        model.renderingBackend = .cpu
        model.randomiseOptions.juliaMode = true
        model.randomiseOptions.juliaCoordinates = true
        model.parameters.antiAlias = 2
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        let original = model.parameters
        var generator = SeededRandomGenerator()
        var formulas = Set<Int>()
        var renders = Set<Int>()
        var blends = Set<Int>()
        var coordinateFlags = Set<Int>()
        var juliaModes = Set<Bool>()
        var insideOutModes = Set<Bool>()
        var juliaConstantsX = Set<Double>()
        var juliaConstantsY = Set<Double>()
        var centres = Set<Double>()

        for _ in 0..<20 {
            model.selection = CGRect(x: 1, y: 2, width: 3, height: 4)
            model.randomize(using: &generator)
            XCTAssertTrue(model.isRendering)
            XCTAssertNil(model.selection)
            try await waitForRender(model)
            let p = model.parameters
            XCTAssertTrue(FractalImage.isFormulaAvailable(p.formula))
            XCTAssertTrue(FractalImage.userRenders.contains(p.render))
            XCTAssertEqual(p.formula >= 100, p.render >= 30)
            XCTAssertTrue((1...26).contains(p.blend))
            XCTAssertTrue((1...6).contains(p.rgbOrder))
            XCTAssertTrue((0...1).contains(p.coordinateFlag))
            XCTAssertTrue((0.25...4.0).contains(p.viewport.width))
            XCTAssertTrue((-2.0...2.0).contains((p.viewport.xMin + p.viewport.xMax) / 2))
            XCTAssertTrue((-2.0...2.0).contains((p.viewport.yMin + p.viewport.yMax) / 2))
            XCTAssertEqual(p.viewport.height / p.viewport.width, 0.75, accuracy: 1e-12)
            XCTAssertEqual(p.width, original.width)
            XCTAssertEqual(p.height, original.height)
            XCTAssertEqual(p.antiAlias, original.antiAlias)
            XCTAssertEqual(p.maxIterations, original.maxIterations)
            if p.juliaMode {
                XCTAssertTrue((-2.0...2.0).contains(p.juliaX))
                XCTAssertTrue((-2.0...2.0).contains(p.juliaY))
                juliaConstantsX.insert(p.juliaX)
                juliaConstantsY.insert(p.juliaY)
            }
            XCTAssertEqual(model.renderingBackend, .cpu)
            XCTAssertFalse(model.canGoBack)
            XCTAssertNotNil(model.image)
            formulas.insert(p.formula)
            renders.insert(p.render)
            blends.insert(p.blend)
            coordinateFlags.insert(p.coordinateFlag)
            juliaModes.insert(p.juliaMode)
            insideOutModes.insert(p.insideOut)
            centres.insert((p.viewport.xMin + p.viewport.xMax) / 2)
        }
        XCTAssertGreaterThan(formulas.count, 1)
        XCTAssertTrue(formulas.contains { $0 >= 100 })
        XCTAssertTrue(formulas.contains { $0 < 100 })
        XCTAssertGreaterThan(renders.count, 1)
        XCTAssertGreaterThan(blends.count, 1)
        XCTAssertEqual(coordinateFlags, Set(0...1))
        XCTAssertEqual(juliaModes, [false, true])
        XCTAssertEqual(insideOutModes, [false, true])
        XCTAssertGreaterThan(juliaConstantsX.count, 1)
        XCTAssertGreaterThan(juliaConstantsY.count, 1)
        XCTAssertGreaterThan(centres.count, 1)
    }

    @MainActor
    func testRandomiseAndResetMatchesSeparateCommands() async throws {
        var selectedJuliaModes = Set<Bool>()
        for seed in UInt64(1)...8 {
            for center in [ResetCenter.classicMandelbrot, .symmetric] {
                let combined = FractalModel(defaults: nil)
                let separate = FractalModel(defaults: nil)
                for model in [combined, separate] {
                    model.renderingBackend = .cpu
                    model.parameters.width = 32
                    model.parameters.height = 24
                    model.parameters.maxIterations = 4
                    model.parameters.juliaMode = false
                    model.randomiseOptions.juliaMode = true
                    model.parameters.fitAspect = false
                    model.resetCenter = center
                }
                let state = seed &* 0x9E3779B97F4A7C15
                var combinedGenerator = SeededRandomGenerator(state: state)
                var separateGenerator = SeededRandomGenerator(state: state)
                combined.randomize(resetView: true, using: &combinedGenerator)
                separate.randomize(using: &separateGenerator)
                try await waitForRender(separate)
                separate.resetCoordinates()
                try await waitForRender(combined)
                try await waitForRender(separate)
                XCTAssertEqual(combined.parameters, separate.parameters)
                XCTAssertTrue(combined.parameters.fitAspect)
                selectedJuliaModes.insert(combined.parameters.juliaMode)
                XCTAssertEqual(combined.parameters.viewport, combined.parameters.juliaMode ? ResetCenter.symmetric.viewport : center.viewport)
                XCTAssertFalse(combined.canGoBack)
            }
        }
        XCTAssertEqual(selectedJuliaModes, [false, true])
    }

    @MainActor
    func testRandomiseClearsDocumentNameButKeepsRecentFiles() async throws {
        let model = try await renderedModel()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).loo")
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var generator = SeededRandomGenerator()

        for resetView in [false, true] {
            model.savedFile(at: url)
            let recentFiles = model.recentFiles
            XCTAssertEqual(model.loadedDocumentName, url.deletingPathExtension().lastPathComponent)
            XCTAssertEqual(recentFiles.count, 1)
            model.parameters.colors.offset[0] += 1
            XCTAssertTrue(model.loadedDocumentIsModified)

            model.randomize(resetView: resetView, using: &generator)
            XCTAssertNil(model.loadedDocumentName)
            XCTAssertFalse(model.loadedDocumentIsModified)
            XCTAssertEqual(model.recentFiles, recentFiles)
            try await waitForRender(model)
            model.parameters.colors.offset[0] += 1
            XCTAssertNil(model.loadedDocumentName)
            XCTAssertFalse(model.loadedDocumentIsModified)
        }
    }

    @MainActor
    func testRandomiseOptionsPreserveExcludedSettings() async throws {
        for mask in 0..<16 {
            let model = try await renderedModel()
            model.renderingBackend = .cpu
            model.parameters.viewport = Viewport(xMin: 5, xMax: 7, yMin: -4, yMax: -3)
            model.parameters.juliaMode = true
            model.parameters.juliaX = 0.123
            model.parameters.juliaY = -0.456
            model.parameters.insideOut = true
            model.randomiseOptions.view = mask & 1 != 0
            model.randomiseOptions.juliaMode = mask & 2 != 0
            model.randomiseOptions.juliaCoordinates = mask & 4 != 0
            model.randomiseOptions.insideOut = mask & 8 != 0
            let original = model.parameters
            var generator = SeededRandomGenerator()
            model.randomize(using: &generator)
            try await waitForRender(model)
            if !model.randomiseOptions.view { XCTAssertEqual(model.parameters.viewport, original.viewport) }
            if !model.randomiseOptions.juliaMode { XCTAssertEqual(model.parameters.juliaMode, original.juliaMode) }
            if !model.randomiseOptions.juliaCoordinates {
                XCTAssertEqual(model.parameters.juliaX, original.juliaX)
                XCTAssertEqual(model.parameters.juliaY, original.juliaY)
            }
            if !model.randomiseOptions.insideOut { XCTAssertEqual(model.parameters.insideOut, original.insideOut) }
        }
    }

    @MainActor
    func testRandomiseJuliaCoordinatesWithoutChangingJuliaMode() async throws {
        let model = try await renderedModel()
        model.renderingBackend = .cpu
        model.parameters.juliaMode = false
        model.parameters.juliaX = 5
        model.parameters.juliaY = -5
        model.randomiseOptions.juliaCoordinates = true
        var generator = SeededRandomGenerator()

        model.randomize(using: &generator)
        try await waitForRender(model)

        XCTAssertFalse(model.parameters.juliaMode)
        XCTAssertTrue((-2.0...2.0).contains(model.parameters.juliaX))
        XCTAssertTrue((-2.0...2.0).contains(model.parameters.juliaY))
    }

    @MainActor
    func testRandomiseAndResetAlwaysResetsViewWhenViewRandomisationIsOff() async throws {
        for juliaMode in [false, true] {
            let model = try await renderedModel()
            model.renderingBackend = .cpu
            model.randomiseOptions.view = false
            model.randomiseOptions.juliaMode = false
            model.randomiseOptions.juliaCoordinates = false
            model.parameters.juliaMode = juliaMode
            model.parameters.viewport = Viewport(xMin: 5, xMax: 7, yMin: -4, yMax: -3)
            model.parameters.fitAspect = false
            var generator = SeededRandomGenerator()
            model.randomize(resetView: true, using: &generator)
            try await waitForRender(model)
            XCTAssertEqual(model.parameters.viewport, juliaMode ? ResetCenter.symmetric.viewport : model.resetCenter.viewport)
            XCTAssertTrue(model.parameters.fitAspect)
        }
    }

    @MainActor
    func testLyapunovOffRestoresOrdinaryChoicesWithoutChangingOtherSettings() async throws {
        let model = try await renderedModel()
        model.parameters.formula = classicMandelbrotFormulaID
        model.parameters.render = 6
        model.parameters.lyapunovDerivative = 3
        model.parameters.lyapunovMapping = 2
        model.parameters.antiAlias = 2
        model.parameters.colors.offset = [3, 7, 11]
        let original = model.parameters
        XCTAssertFalse(model.isLyapunovEnabled)

        model.chooseLyapunovMap(4)
        try await waitForRender(model)
        XCTAssertTrue(model.isLyapunovEnabled)
        XCTAssertEqual(model.parameters.formula, 104)
        XCTAssertEqual(model.parameters.render, 30)
        model.chooseLyapunovMap(8)
        try await waitForRender(model)
        model.chooseRender(32)
        try await waitForRender(model)
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertFalse(model.isLyapunovEnabled)
        XCTAssertEqual(model.parameters, original)

        model.setLyapunovEnabled(true)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.formula, 108, "Re-enabling remembers the last map")
        XCTAssertEqual(model.parameters.render, 30)
        XCTAssertEqual(model.parameters.lyapunovDerivative, 3)
        XCTAssertEqual(model.parameters.lyapunovMapping, 2)
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters, original)
        model.setLyapunovEnabled(false)
        XCTAssertEqual(model.parameters, original, "Off is harmless when already off")
    }

    @MainActor
    func testLyapunovOffHandlesImportedAndMixedFormulaRenderChoices() async throws {
        let model = try await renderedModel()
        model.parameters.formula = 18
        model.parameters.render = 6
        let ordinary = model.parameters
        var imported = ordinary
        imported.formula = 120
        imported.render = 31
        model.parameters = imported
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters, ordinary)

        // A Lyapunov render alone also needs to be switchable off.
        model.chooseRender(31)
        try await waitForRender(model)
        XCTAssertTrue(model.isLyapunovEnabled)
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters, ordinary)

        model.chooseLyapunovMap(2)
        try await waitForRender(model)
        model.chooseRender(7)
        try await waitForRender(model)
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.formula, 18)
        XCTAssertEqual(model.parameters.render, 7, "Keep an explicitly selected ordinary render")

        model.chooseLyapunovMap(3)
        try await waitForRender(model)
        model.chooseFormula(1)
        try await waitForRender(model)
        model.setLyapunovEnabled(false)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.formula, 1, "Keep an explicitly selected ordinary formula")
        XCTAssertEqual(model.parameters.render, 7)
    }

    @MainActor
    func testClearLyapunovResetsChoicesAndIsHarmlessWhenInactive() async throws {
        let model = try await renderedModel()
        model.parameters.formula = 18
        model.parameters.render = 6
        let original = model.parameters
        model.clearLyapunovSettings()
        XCTAssertEqual(model.parameters, original)
        XCTAssertFalse(model.isRendering)

        model.chooseLyapunovMap(8)
        try await waitForRender(model)
        model.parameters.lyapunovDerivative = 3
        model.parameters.lyapunovMapping = 2
        model.clearLyapunovSettings()
        try await waitForRender(model)
        var expected = original
        expected.lyapunovDerivative = FractalParameters().lyapunovDerivative
        expected.lyapunovMapping = FractalParameters().lyapunovMapping
        XCTAssertEqual(model.parameters, expected)
        XCTAssertFalse(model.isLyapunovEnabled)
        model.clearLyapunovSettings()
        XCTAssertFalse(model.isRendering)
        model.setLyapunovEnabled(true)
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.formula, 101, "Clear forgets the previous map")
        XCTAssertEqual(model.parameters.lyapunovDerivative, expected.lyapunovDerivative)
        XCTAssertEqual(model.parameters.lyapunovMapping, expected.lyapunovMapping)
    }

    @MainActor
    func testLyapunovMapRejectsInvalidIDs() {
        let model = FractalModel(defaults: nil)
        let original = model.parameters
        for id in [0, -1, 21, 100] { model.chooseLyapunovMap(id) }
        XCTAssertEqual(model.parameters, original)
        XCTAssertFalse(model.isRendering)
    }

    @MainActor
    func testClickZoomBackRestoresExactViewsInOrder() async throws {
        let model = try await renderedModel()
        model.parameters.viewport.xMin = -2.123456789012345
        model.draw()
        try await waitForRender(model)
        let original = model.parameters.viewport
        let originalRendered = model.renderedViewport
        XCTAssertFalse(model.canGoBack)

        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        let firstZoom = model.parameters.viewport
        let firstRendered = model.renderedViewport
        XCTAssertTrue(model.canGoBack)

        model.zoom(atImagePoint: CGPoint(x: 21, y: 16), factor: 2)
        try await waitForRender(model)
        model.parameters.colors.offset = [3, 7, 11]
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, firstZoom)
        XCTAssertEqual(model.renderedViewport, firstRendered)

        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, original)
        XCTAssertEqual(model.renderedViewport, originalRendered)
        XCTAssertEqual(model.parameters.colors.offset, [3, 7, 11])
        XCTAssertFalse(model.canGoBack)
        model.goBack()
        XCTAssertEqual(model.parameters.viewport, original)
    }

    @MainActor
    func testRectangleAndZoomOutAlsoRecordHistory() async throws {
        let model = try await renderedModel()
        model.clickZoomBehavior = .centerClickedPoint
        model.parameters.fitAspect = false
        model.draw()
        try await waitForRender(model)
        let original = model.renderedViewport

        model.selection = CGRect(x: 3, y: 4, width: 17, height: 11)
        model.zoomToSelection()
        try await waitForRender(model)
        let rectangle = model.renderedViewport
        XCTAssertNil(model.selection)

        model.zoom(atImagePoint: CGPoint(x: 8, y: 10), factor: 0.5)
        try await waitForRender(model)
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.renderedViewport, rectangle)
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.renderedViewport, original)
        XCTAssertFalse(model.parameters.fitAspect)
    }

    @MainActor
    func testInvalidAndInProgressZoomsDoNotAddHistory() async throws {
        let model = try await renderedModel()
        let original = model.parameters.viewport
        for factor in [0, -1, 1, .infinity, .nan] {
            model.zoom(atImagePoint: .zero, factor: factor)
        }
        model.selection = CGRect(x: 0, y: 0, width: 1, height: 1)
        model.zoomToSelection()
        model.isRendering = true
        model.zoom(atImagePoint: .zero, factor: 2)
        model.isRendering = false
        XCTAssertFalse(model.canGoBack)
        XCTAssertEqual(model.parameters.viewport, original)
    }

    @MainActor
    func testResetCoordinatesKeepsCurrentAndEarlierViewsInHistory() async throws {
        let model = try await renderedModel()
        model.parameters.fitAspect = false
        model.draw()
        try await waitForRender(model)
        let original = model.parameters.viewport
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        let zoomed = model.parameters.viewport
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        XCTAssertTrue(model.parameters.fitAspect)

        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, zoomed)
        XCTAssertFalse(model.parameters.fitAspect)
        XCTAssertTrue(model.canGoBack)
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, original)
        XCTAssertFalse(model.parameters.fitAspect)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testResetDuringRenderSavesDisplayedViewNotPendingParameters() async throws {
        let model = try await renderedModel()
        let displayed = model.parameters.viewport
        model.parameters.viewport = displayed.zoomed(about: (x: 0, y: 0), factor: 4)
        model.draw()
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, displayed)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testResetWithoutAnImageDoesNotAddHistory() async throws {
        let model = FractalModel(defaults: nil)
        model.parameters.width = 32
        model.parameters.height = 24
        model.parameters.maxIterations = 8
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testJuliaModeClearsHistory() async throws {
        let model = try await renderedModel()
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        model.setJuliaMode(true)
        try await waitForRender(model)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testResetToInitialDefaultsClearsHistoryAndReplacesImage() async throws {
        let model = try await renderedModel()
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        model.selection = CGRect(x: 1, y: 2, width: 10, height: 10)
        model.updateCanvasMetrics(availableSize: CGSize(width: 200, height: 150), displayScale: 1)

        model.resetToInitialDefaults()
        XCTAssertFalse(model.canGoBack)
        XCTAssertNil(model.selection)
        XCTAssertTrue(model.isRendering)
        try await waitForRender(model)
        XCTAssertEqual(model.image?.width, model.parameters.width)
        XCTAssertEqual(model.image?.height, model.parameters.height)
        XCTAssertEqual(model.parameters.formula, ExampleCatalog.startupParameters.formula)
        XCTAssertEqual(model.progress, 1)
    }

    @MainActor
    func testResetJuliaCoordinatesPreservesOtherParametersAndHistory() async throws {
        let model = try await renderedModel()
        model.renderingBackend = .cpu
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        for juliaMode in [false, true] {
            model.parameters.juliaMode = juliaMode
            model.parameters.juliaX = 1.2
            model.parameters.juliaY = -1.3
            var expected = model.parameters
            expected.juliaX = FractalParameters().juliaX
            expected.juliaY = FractalParameters().juliaY
            model.resetJuliaCoordinates()
            XCTAssertTrue(model.isRendering)
            try await waitForRender(model)
            XCTAssertEqual(model.parameters, expected)
            XCTAssertTrue(model.canGoBack)
        }
    }

    @MainActor
    func testResetCenterChoiceAppliesOnlyToNonJuliaResets() async throws {
        let model = try await renderedModel()
        model.parameters.juliaMode = false
        let original = model.parameters.viewport
        model.resetCenter = .symmetric
        XCTAssertEqual(model.parameters.viewport, original)
        model.parameters.fitAspect = false
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, Viewport(xMin: -2, xMax: 2, yMin: -1.5, yMax: 1.5))
        XCTAssertTrue(model.parameters.fitAspect)

        model.resetCenter = .classicMandelbrot
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, .default)

        model.parameters.juliaMode = true
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, Viewport(xMin: -2, xMax: 2, yMin: -1.5, yMax: 1.5))
        model.resetCenter = .symmetric
        model.resetCoordinates()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters.viewport, Viewport(xMin: -2, xMax: 2, yMin: -1.5, yMax: 1.5))
    }

    @MainActor
    func testOpeningParametersClearsHistory() async throws {
        let model = try await renderedModel()
        let data = model.parametersData()
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        model.open(urls: [url])
        try await waitForRender(model)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testRecentFilesPersistAndUserFilesCanBeReopened() async throws {
        let suite = "ArgenticRecentFilesTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = FractalModel(defaults: defaults)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Recent Fractal.loo")
        try model.looData().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        model.open(urls: [url])
        try await waitForRender(model)
        XCTAssertEqual(model.recentFiles.map(\.name), ["Recent Fractal.loo"])

        let restored = FractalModel(defaults: defaults)
        XCTAssertEqual(restored.recentFiles.map(\.name), ["Recent Fractal.loo"])
        let recent = try XCTUnwrap(restored.recentFiles.first)
        restored.openRecentFile(recent)
        try await waitForRender(restored)
        XCTAssertEqual(restored.loadedDocumentName, "Recent Fractal")

        let example = BundledExample(url: url, previewURL: nil)
        restored.chooseExample(example)
        try await waitForRender(restored)
        XCTAssertEqual(restored.recentFiles.map(\.name), ["Recent Fractal.loo"])

        let savedURL = FileManager.default.temporaryDirectory.appendingPathComponent("Saved Fractal.loo")
        try restored.looData().write(to: savedURL)
        defer { try? FileManager.default.removeItem(at: savedURL) }
        restored.savedFile(at: savedURL)
        XCTAssertEqual(restored.recentFiles.map(\.name), ["Saved Fractal.loo", "Recent Fractal.loo"])

        restored.clearRecentFiles()
        XCTAssertTrue(restored.recentFiles.isEmpty)
        XCTAssertTrue(FractalModel(defaults: defaults).recentFiles.isEmpty)
    }

    @MainActor
    func testSavingImageOrLooUpdatesNameAndClearsModifiedIndicator() async throws {
        let model = try await renderedModel()
        let originalURL = FileManager.default.temporaryDirectory.appendingPathComponent("Original Image.png")
        try XCTUnwrap(model.imageData(as: .png)).write(to: originalURL)
        defer { try? FileManager.default.removeItem(at: originalURL) }
        model.savedFile(at: originalURL)

        model.parameters.maxIterations += 1
        model.draw()
        try await waitForRender(model)
        XCTAssertTrue(model.loadedDocumentIsModified)

        let imageURL = FileManager.default.temporaryDirectory.appendingPathComponent("Saved Image.png")
        try XCTUnwrap(model.imageData(as: .png)).write(to: imageURL)
        defer { try? FileManager.default.removeItem(at: imageURL) }
        model.savedFile(at: imageURL)
        XCTAssertEqual(model.loadedDocumentName, "Saved Image")
        XCTAssertFalse(model.loadedDocumentIsModified)

        model.parameters.maxIterations += 1
        XCTAssertTrue(model.loadedDocumentIsModified)
        let looURL = FileManager.default.temporaryDirectory.appendingPathComponent("Saved Parameters.loo")
        try model.looData().write(to: looURL)
        defer { try? FileManager.default.removeItem(at: looURL) }
        model.savedFile(at: looURL)
        XCTAssertEqual(model.loadedDocumentName, "Saved Parameters")
        XCTAssertFalse(model.loadedDocumentIsModified)
    }

    @MainActor
    func testOpenedDocumentNameAndModifiedStateTrackTheLoadedParameters() async throws {
        let model = try await renderedModel()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Named Fractal.loo")
        try Data(model.looData()).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        model.open(urls: [url])
        try await waitForRender(model)
        let loaded = model.parameters
        let loadedBackend = model.renderingBackend
        XCTAssertEqual(model.loadedDocumentName, "Named Fractal")
        XCTAssertFalse(model.loadedDocumentIsModified)

        model.parameters.colors.offset[0] += 1
        model.draw()
        try await waitForRender(model)
        XCTAssertTrue(model.loadedDocumentIsModified)

        model.setUseMetal(model.renderingBackend != .metal)
        try await waitForRender(model)
        XCTAssertTrue(model.loadedDocumentIsModified)

        model.setUseMetal(loadedBackend == .metal)
        try await waitForRender(model)
        model.parameters = loaded
        model.draw()
        try await waitForRender(model)
        XCTAssertFalse(model.loadedDocumentIsModified)
    }

    @MainActor
    func testChoosingBundledExampleShowsItsNameWithoutNamingTheStartupImage() async throws {
        let model = try await renderedModel()
        XCTAssertNil(model.loadedDocumentName)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("example12a.loo")
        try model.looData().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let source = url
        let example = BundledExample(url: source, previewURL: nil)
        model.chooseExample(example)
        try await waitForRender(model)

        XCTAssertEqual(model.loadedDocumentName, example.title)
        XCTAssertFalse(model.loadedDocumentIsModified)
        model.chooseFormula(model.parameters.formula == 1 ? 2 : 1)
        XCTAssertTrue(model.loadedDocumentIsModified)
    }

    @MainActor
    func testPNGAndJPEGEmbedExactSettingsAndReopenForZooming() async throws {
        let model = try await renderedModel()
        model.parameters.viewport.xMin = -2.123456789012345
        model.parameters.title1 = "Fractal <settings> & café 🌈"
        model.parameters.antiAlias = 2
        model.parameters.colors.offset = [3, 7, 11]
        model.draw()
        try await waitForRender(model)
        let expected = model.parameters

        for format in [ImageFormat.png, .jpeg] {
            let data = try XCTUnwrap(model.imageData(as: format))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            XCTAssertEqual(ImageSettings.parameters(from: source), expected, "\(format)")

            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).image")
            try data.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let reopened = FractalModel(defaults: nil)
            reopened.open(urls: [url])
            XCTAssertNotNil(reopened.image)
            XCTAssertEqual(reopened.loadedDocumentName, url.deletingPathExtension().lastPathComponent)
            XCTAssertFalse(reopened.loadedDocumentIsModified)
            XCTAssertTrue(reopened.pictureHasParameters)
            XCTAssertEqual(reopened.parameters, expected)
            XCTAssertFalse(reopened.isRendering, "Opening must preserve the saved picture")
            reopened.resetCoordinates()
            try await waitForRender(reopened)
            XCTAssertTrue(reopened.canGoBack)
            reopened.goBack()
            try await waitForRender(reopened)
            XCTAssertEqual(reopened.parameters, expected)
            reopened.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
            try await waitForRender(reopened)
            XCTAssertTrue(reopened.canGoBack)
            reopened.goBack()
            try await waitForRender(reopened)
            XCTAssertEqual(reopened.parameters, expected)
        }
    }

    @MainActor
    func testExportUsesDisplayedSettingsNotUnappliedEdits() async throws {
        let model = try await renderedModel()
        // Let the final asynchronous recolour settle before making un-applied edits.
        try await Task.sleep(for: .milliseconds(100))
        let expected = model.parameters
        model.parameters.viewport = .default.zoomed(about: (x: 0, y: 0), factor: 8)
        model.parameters.formula = 1
        model.parameters.width = 100
        let data = try XCTUnwrap(model.imageData(as: .png))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(ImageSettings.parameters(from: source), expected)
    }

    @MainActor
    func testPlainPicturesDoNotAcquireInventedSettings() async throws {
        let model = try await renderedModel()
        let data = try XCTUnwrap(model.imageData(as: .bmp))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).bmp")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let reopened = FractalModel(defaults: nil)
        reopened.open(urls: [url])
        XCTAssertEqual(reopened.loadedDocumentName, url.deletingPathExtension().lastPathComponent)
        XCTAssertFalse(reopened.loadedDocumentIsModified)
        XCTAssertFalse(reopened.pictureHasParameters)
        XCTAssertFalse(reopened.canZoom)
        reopened.smallZoom(inward: true)
        reopened.panHorizontally(right: true)
        XCTAssertFalse(reopened.canGoBack)
        let png = try XCTUnwrap(reopened.imageData(as: .png))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        XCTAssertNil(ImageSettings.parameters(from: source))
        reopened.resetCoordinates()
        try await waitForRender(reopened)
        XCTAssertFalse(reopened.canGoBack, "A picture without parameters cannot be restored by Back")
        reopened.draw()
        try await waitForRender(reopened)
        XCTAssertTrue(reopened.loadedDocumentIsModified)
    }

    @MainActor
    func testSmallZoomStepsKeepCentreAndWorkWithBackHistory() async throws {
        for step in SmallZoomStep.allCases {
            for behavior in ClickZoomBehavior.allCases {
                let model = try await renderedModel()
                model.smallZoomStep = step
                model.clickZoomBehavior = behavior
                model.zoomMode = .rectangle
                model.selection = CGRect(x: 3, y: 4, width: 12, height: 10)
                let original = model.parameters.viewport
                let view = model.renderedViewport
                XCTAssertTrue(model.canZoom)

                model.smallZoom(inward: true)
                try await waitForRender(model)
                let zoomed = model.parameters.viewport
                let zoomedView = model.renderedViewport
                XCTAssertEqual(zoomedView.width, view.width / step.factor, accuracy: 1e-12)
                XCTAssertEqual(zoomedView.height, view.height / step.factor, accuracy: 1e-12)
                if step == .fifty {
                    XCTAssertEqual(zoomedView.width, view.width / 1.5, accuracy: 1e-12)
                    XCTAssertEqual(zoomedView.height, view.height / 1.5, accuracy: 1e-12)
                }
                XCTAssertEqual((zoomedView.xMin + zoomedView.xMax) / 2, (view.xMin + view.xMax) / 2, accuracy: 1e-12)
                XCTAssertEqual((zoomedView.yMin + zoomedView.yMax) / 2, (view.yMin + view.yMax) / 2, accuracy: 1e-12)
                XCTAssertNil(model.selection)

                model.smallZoom(inward: false)
                try await waitForRender(model)
                XCTAssertEqual(model.renderedViewport.width, view.width, accuracy: 1e-12)
                XCTAssertEqual(model.renderedViewport.height, view.height, accuracy: 1e-12)
                model.goBack()
                try await waitForRender(model)
                XCTAssertEqual(model.parameters.viewport, zoomed)
                model.goBack()
                try await waitForRender(model)
                XCTAssertEqual(model.parameters.viewport, original)
                XCTAssertFalse(model.canGoBack)
            }
        }
    }

    @MainActor
    func testSmallZoomDoesNothingWithoutAnImageOrWhileRendering() async throws {
        let empty = FractalModel(defaults: nil)
        XCTAssertFalse(empty.canZoom)
        empty.smallZoom(inward: true)
        XCTAssertFalse(empty.canGoBack)

        let model = try await renderedModel()
        let original = model.parameters.viewport
        model.isRendering = true
        XCTAssertFalse(model.canZoom)
        model.smallZoom(inward: true)
        model.smallZoom(inward: false)
        model.isRendering = false
        XCTAssertEqual(model.parameters.viewport, original)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testHorizontalPanUsesVisibleWidthAndBackHistory() async throws {
        for step in SmallZoomStep.allCases {
            let model = try await renderedModel()
            model.parameters.viewport = Viewport(xMin: -2, xMax: 2, yMin: -2, yMax: 2)
            model.parameters.fitAspect = true
            model.draw()
            try await waitForRender(model)
            model.smallZoomStep = step
            model.selection = CGRect(x: 3, y: 4, width: 12, height: 10)
            let original = model.parameters.viewport
            let visible = model.renderedViewport
            let distance = visible.width * Double(step.rawValue) / 100

            model.panHorizontally(right: false)
            try await waitForRender(model)
            let left = model.renderedViewport
            XCTAssertEqual(left.xMin, visible.xMin - distance, accuracy: 1e-12)
            XCTAssertEqual(left.xMax, visible.xMax - distance, accuracy: 1e-12)
            XCTAssertEqual(left.yMin, visible.yMin, accuracy: 1e-12)
            XCTAssertEqual(left.yMax, visible.yMax, accuracy: 1e-12)
            XCTAssertNil(model.selection)

            model.panHorizontally(right: true)
            try await waitForRender(model)
            XCTAssertEqual(model.renderedViewport.xMin, visible.xMin, accuracy: 1e-12)
            XCTAssertEqual(model.renderedViewport.xMax, visible.xMax, accuracy: 1e-12)
            model.goBack()
            try await waitForRender(model)
            XCTAssertEqual(model.renderedViewport.xMin, left.xMin, accuracy: 1e-12)
            model.goBack()
            try await waitForRender(model)
            XCTAssertEqual(model.parameters.viewport, original)
            XCTAssertFalse(model.canGoBack)
        }
    }

    @MainActor
    func testHorizontalPanDoesNothingWithoutAnImageOrWhileRendering() async throws {
        let empty = FractalModel(defaults: nil)
        empty.panHorizontally(right: true)
        XCTAssertFalse(empty.canGoBack)

        let model = try await renderedModel()
        let original = model.parameters.viewport
        model.isRendering = true
        model.panHorizontally(right: false)
        model.panHorizontally(right: true)
        model.isRendering = false
        XCTAssertEqual(model.parameters.viewport, original)
        XCTAssertFalse(model.canGoBack)
    }

    @MainActor
    func testClickZoomBehaviorsForZoomInAndOut() async throws {
        for behavior in ClickZoomBehavior.allCases {
            for factor in [2.0, 0.5] {
                let model = try await renderedModel()
                model.clickZoomBehavior = behavior
                let original = model.parameters.viewport
                let viewport = model.renderedViewport
                let point = CGPoint(x: 8, y: 6)
                let x = viewport.xMin + viewport.width * 0.25
                let y = viewport.yMin + viewport.height * 0.25

                model.zoom(atImagePoint: point, factor: factor)
                try await waitForRender(model)
                let zoomed = model.renderedViewport
                XCTAssertEqual(zoomed.width, viewport.width / factor, accuracy: 1e-12)
                XCTAssertEqual(zoomed.height, viewport.height / factor, accuracy: 1e-12)
                switch behavior {
                case .keepPosition:
                    XCTAssertEqual((x - zoomed.xMin) / zoomed.width, 0.25, accuracy: 1e-12)
                    XCTAssertEqual((y - zoomed.yMin) / zoomed.height, 0.25, accuracy: 1e-12)
                case .centerClickedPoint:
                    XCTAssertEqual((zoomed.xMin + zoomed.xMax) / 2, x, accuracy: 1e-12)
                    XCTAssertEqual((zoomed.yMin + zoomed.yMax) / 2, y, accuracy: 1e-12)
                }
                model.goBack()
                try await waitForRender(model)
                XCTAssertEqual(model.parameters.viewport, original)
            }
        }
    }

    @MainActor
    func testClickZoomPreferencePersistsBetweenModels() throws {
        let suite = "ArgenticTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = FractalModel(defaults: defaults)
        XCTAssertEqual(model.clickZoomBehavior, .centerClickedPoint)
        model.clickZoomBehavior = .centerClickedPoint
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .centerClickedPoint)
        model.clickZoomBehavior = .keepPosition
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .keepPosition)
        defaults.set("unknown-future-value", forKey: "clickZoomBehavior")
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .keepPosition)
    }

    @MainActor
    func testMissingAndInvalidLegacyClickPreferencesDefaultToCenter() throws {
        let suite = "ArgenticDefaultClickZoom.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(FractalModel(defaults: nil).clickZoomBehavior, .centerClickedPoint)
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .centerClickedPoint)
        defaults.set("unknown-future-value", forKey: "clickZoomBehavior")
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .centerClickedPoint)

        let model = FractalModel(defaults: nil)
        let data = try JSONEncoder().encode(SavedAppSettings(model: model, groups: [.zoom]))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "clickZoomBehavior")
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "savedAppSettings")
        XCTAssertEqual(FractalModel(defaults: defaults).clickZoomBehavior, .centerClickedPoint)
    }

    @MainActor
    func testSwitchingBetweenCPUAndMetalPreservesParametersAndZoomHistory() async throws {
        let model = try await renderedModel()
        let original = model.parameters
        model.setUseMetal(false)
        try await waitForRender(model)
        XCTAssertEqual(model.renderingBackend, .cpu)
        XCTAssertEqual(model.parameters, original)
        XCTAssertNotNil(model.image)
        model.zoom(atImagePoint: CGPoint(x: 9, y: 7), factor: 2)
        try await waitForRender(model)
        XCTAssertTrue(model.canGoBack)
        model.setUseMetal(true)
        try await waitForRender(model)
        XCTAssertEqual(model.renderingBackend, .metal)
        model.goBack()
        try await waitForRender(model)
        XCTAssertEqual(model.parameters, original)
    }

    @MainActor
    func testExplicitParametersOverrideEmbeddedSettingsInEitherSelectionOrder() async throws {
        let model = try await renderedModel()
        let data = try XCTUnwrap(model.imageData(as: .png))
        let pictureURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        let settingsURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
        try data.write(to: pictureURL)
        var override = model.parameters
        override.formula = 1
        try JSONEncoder().encode(override).write(to: settingsURL)
        defer {
            try? FileManager.default.removeItem(at: pictureURL)
            try? FileManager.default.removeItem(at: settingsURL)
        }
        for urls in [[pictureURL, settingsURL], [settingsURL, pictureURL]] {
            let reopened = FractalModel(defaults: nil)
            reopened.open(urls: urls)
            XCTAssertEqual(reopened.parameters, override)
            XCTAssertTrue(reopened.pictureHasParameters)
        }
    }
}
