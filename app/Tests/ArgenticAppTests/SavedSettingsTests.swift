import ArgenticCore
import XCTest
@testable import Argentic

final class SavedSettingsTests: XCTestCase {
    @MainActor
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "ArgenticSavedSettingsTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @MainActor
    func testRestoredLyapunovSettingsCanBeTurnedOffAndStayOff() async throws {
        let suite = "ArgenticLyapunovSettingsTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = FractalModel(defaults: defaults)
        model.savedSettingGroups = [.fractal, .size]
        model.parameters.width = 16
        model.parameters.height = 12
        model.parameters.maxIterations = 4
        model.parameters.formula = 112
        model.parameters.render = 32
        model.parameters.lyapunovDerivative = 3
        model.parameters.lyapunovMapping = 2

        let restored = FractalModel(defaults: defaults)
        XCTAssertTrue(restored.isLyapunovEnabled)
        let active = restored.parameters
        restored.setLyapunovEnabled(false)
        let deadline = Date().addingTimeInterval(30)
        while restored.isRendering && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(restored.isRendering)
        XCTAssertFalse(restored.isLyapunovEnabled)
        XCTAssertTrue(FractalImage.isFormulaAvailable(restored.parameters.formula))
        XCTAssertTrue((1...29).contains(restored.parameters.render))
        XCTAssertEqual(restored.parameters.viewport, active.viewport)
        XCTAssertEqual(restored.parameters.lyapunovDerivative, 3)
        XCTAssertEqual(restored.parameters.lyapunovMapping, 2)
        let reopened = FractalModel(defaults: defaults)
        XCTAssertFalse(reopened.isLyapunovEnabled)
        XCTAssertEqual(reopened.parameters, restored.parameters)
    }

    private var customParameters: FractalParameters {
        // Start from app defaults, including metadata carried by the current startup example.
        var p = ExampleCatalog.startupParameters
        p.width = 800
        p.height = 600
        p.antiAlias = 2
        p.viewport = Viewport(xMin: -1, xMax: 0, yMin: -0.5, yMax: 0.5)
        p.fitAspect = false
        p.formula = 1
        p.maxIterations = 250
        p.juliaMode = true
        p.juliaX = 0.1
        p.juliaY = -0.4
        p.insideOut = true
        p.orbitTransform = 2
        p.coordinateFlag = 3
        p.scaleFactor = 2
        p.lyapunovMapping = 2
        p.lyapunovDerivative = 3
        p.render = 6
        p.trapRadius = 0.25
        p.renderScale = 2
        p.blend = 4
        p.rgbOrder = 3
        p.colors.step = [20, 30, 40]
        p.colors.start = [50, 60, 70]
        p.colors.saturation = [0.5, 1.5, 2]
        p.colors.offset = [10, 20, 30]
        return p
    }

    @MainActor
    func testAllSelectedSettingsRestoreWithoutRenderingOrRestoringTransientState() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = Set(SavedSettingGroup.allCases)
            model.parameters = customParameters
            model.customImageWidth = 137
            model.customImageHeight = 91
            model.zoomMode = .rectangle
            model.zoomOutOnClick = true
            model.clickZoomBehavior = .centerClickedPoint
            model.smallZoomStep = .fifty
            model.showInspector = true
            model.inspectorTab = .size
            model.imageFormat = .jpeg
            model.renderingBackend = .cpu
            model.isFullScreen = true
            model.selection = CGRect(x: 1, y: 2, width: 30, height: 40)
            model.showingSavedSettings = true
            model.showingHelp = true

            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.savedSettingGroups, Set(SavedSettingGroup.allCases))
            XCTAssertEqual(restored.parameters, customParameters)
            XCTAssertEqual(restored.customImageWidth, 137)
            XCTAssertEqual(restored.customImageHeight, 91)
            XCTAssertEqual(restored.zoomMode, .rectangle)
            XCTAssertTrue(restored.zoomOutOnClick)
            XCTAssertEqual(restored.clickZoomBehavior, .centerClickedPoint)
            XCTAssertEqual(restored.smallZoomStep, .fifty)
            XCTAssertTrue(restored.showInspector)
            XCTAssertEqual(restored.inspectorTab, .size)
            XCTAssertEqual(restored.imageFormat, .jpeg)
            XCTAssertEqual(restored.renderingBackend, .cpu)
            XCTAssertTrue(restored.isFullScreen)
            XCTAssertNil(restored.image)
            XCTAssertNil(restored.selection)
            XCTAssertFalse(restored.canGoBack)
            XCTAssertFalse(restored.isRendering)
            XCTAssertFalse(restored.showingSavedSettings)
            XCTAssertFalse(restored.showingHelp)
        }
    }

    @MainActor
    func testResetToInitialDefaultsPreservesRecentFilesAndPersistsSettings() throws {
        try withDefaults { defaults in
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).loo")
            try Data().write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let model = FractalModel(defaults: defaults)
            model.savedFile(at: file)
            let recentFiles = model.recentFiles
            XCTAssertEqual(recentFiles.count, 1)
            model.savedSettingGroups = [.zoom]
            model.parameters = customParameters
            model.zoomMode = .rectangle
            model.zoomOutOnClick = true
            model.clickZoomBehavior = .keepPosition
            model.smallZoomStep = .fifty
            model.resetCenter = .classicMandelbrot
            model.randomiseOptions.juliaMode = true
            model.randomiseOptions.juliaCoordinates = true
            model.randomiseOptions.insideOut = false
            model.showInspector = true
            model.inspectorTab = .size
            model.showLoadedDocumentName = false
            model.imageDisplayMode = .fitToWindow
            model.imageFormat = .jpeg
            model.thumbnailSize = .extraLarge
            model.renderingBackend = .cpu
            model.selection = CGRect(x: 1, y: 2, width: 3, height: 4)
            model.updateCanvasMetrics(availableSize: CGSize(width: 200, height: 150), displayScale: 1)
            defaults.set(true, forKey: "randomiseJulia")

            model.resetToInitialDefaults()
            defer { model.abort() }
            let size = StartupSizing.imageSize(availableSize: CGSize(width: 200, height: 150), displayScale: 1)
            var expected = ExampleCatalog.startupParameters
            expected.width = Int(size.width)
            expected.height = Int(size.height)
            expected.antiAlias = 1
            XCTAssertEqual(model.parameters, expected)
            XCTAssertTrue(model.isRendering)
            XCTAssertNil(model.selection)
            XCTAssertNil(model.loadedDocumentName)
            XCTAssertEqual(model.recentFiles, recentFiles)
            XCTAssertEqual(model.savedSettingGroups, SavedSettingGroup.defaultSelectedGroups)
            XCTAssertEqual(model.zoomMode, .click)
            XCTAssertFalse(model.zoomOutOnClick)
            XCTAssertEqual(model.clickZoomBehavior, .defaultBehavior)
            XCTAssertEqual(model.smallZoomStep, .five)
            XCTAssertEqual(model.resetCenter, .symmetric)
            XCTAssertFalse(model.randomiseOptions.juliaMode)
            XCTAssertFalse(model.randomiseOptions.juliaCoordinates)
            XCTAssertTrue(model.randomiseOptions.insideOut)
            XCTAssertFalse(model.showInspector)
            XCTAssertEqual(model.inspectorTab, .color)
            XCTAssertTrue(model.showLoadedDocumentName)
            XCTAssertEqual(model.imageDisplayMode, .platformDefault)
            XCTAssertEqual(model.imageFormat, .png)
            XCTAssertEqual(model.thumbnailSize, .medium)
            XCTAssertEqual(model.renderingBackend, .metal)
            XCTAssertNil(defaults.object(forKey: "randomiseJulia"))

            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.parameters, expected)
            XCTAssertEqual(restored.recentFiles, recentFiles)
            XCTAssertEqual(restored.savedSettingGroups, SavedSettingGroup.defaultSelectedGroups)
            XCTAssertEqual(restored.zoomMode, .click)
            XCTAssertFalse(restored.randomiseOptions.juliaMode)
            XCTAssertTrue(restored.randomiseOptions.insideOut)
            XCTAssertEqual(restored.imageFormat, .png)
        }
    }

    @MainActor
    func testResetWithoutCanvasMetricsStartsDefaultImage() {
        let model = FractalModel(defaults: nil)
        model.parameters = customParameters
        model.resetToInitialDefaults()
        defer { model.abort() }
        XCTAssertEqual(model.parameters, ExampleCatalog.startupParameters)
        XCTAssertTrue(model.isRendering)
    }

    @MainActor
    func testOnlySelectedGroupsRestoreAndNestedEditsAreSaved() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = [.colour, .size]
            model.parameters = customParameters
            model.parameters.colors.offset[0] = 99
            model.parameters.width = 1024
            model.clickZoomBehavior = .keepPosition
            model.smallZoomStep = .twentyFive
            model.showInspector = true
            model.imageFormat = .bmp
            model.renderingBackend = .cpu
            model.isFullScreen = true

            var expected = ExampleCatalog.startupParameters
            expected.width = 1024
            expected.height = customParameters.height
            expected.antiAlias = customParameters.antiAlias
            expected.blend = customParameters.blend
            expected.rgbOrder = customParameters.rgbOrder
            expected.renderScale = customParameters.renderScale
            expected.colors = customParameters.colors
            expected.colors.offset[0] = 99
            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.parameters, expected)
            XCTAssertEqual(restored.savedSettingGroups, [.colour, .size])
            XCTAssertEqual(restored.clickZoomBehavior, .centerClickedPoint)
            XCTAssertEqual(restored.smallZoomStep, .five)
            XCTAssertFalse(restored.showInspector)
            XCTAssertEqual(restored.imageFormat, .png)
            XCTAssertEqual(restored.renderingBackend, .metal)
            XCTAssertFalse(restored.isFullScreen)
        }
    }

    @MainActor
    func testOptingOutClearsPreviousDefaultsWithoutChangingCurrentSession() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = Set(SavedSettingGroup.allCases)
            model.parameters = customParameters
            model.clickZoomBehavior = .keepPosition
            model.savedSettingGroups = []
            XCTAssertEqual(model.parameters, customParameters)
            XCTAssertEqual(model.clickZoomBehavior, .keepPosition)

            let restored = FractalModel(defaults: defaults)
            XCTAssertTrue(restored.savedSettingGroups.isEmpty)
            XCTAssertEqual(restored.parameters, ExampleCatalog.startupParameters)
            XCTAssertEqual(restored.clickZoomBehavior, .centerClickedPoint)
            restored.savedSettingGroups = Set(SavedSettingGroup.allCases)
            XCTAssertEqual(FractalModel(defaults: defaults).parameters, ExampleCatalog.startupParameters)
        }
    }

    @MainActor
    func testResetCenterIsRememberedOnlyWithZoomControls() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            XCTAssertEqual(model.resetCenter, .symmetric)
            model.savedSettingGroups = [.zoom]
            model.resetCenter = .classicMandelbrot
            XCTAssertEqual(FractalModel(defaults: defaults).resetCenter, .classicMandelbrot)
            model.savedSettingGroups = []
            XCTAssertEqual(model.resetCenter, .classicMandelbrot)
            XCTAssertEqual(FractalModel(defaults: defaults).resetCenter, .symmetric)
        }
    }

    @MainActor
    func testThumbnailSizeIsRestoredOnlyWhenExportSettingsAreSelected() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            XCTAssertEqual(model.thumbnailSize, .medium)
            model.savedSettingGroups = [.export]
            model.thumbnailSize = .extraLarge
            XCTAssertEqual(FractalModel(defaults: defaults).thumbnailSize, .extraLarge)
            model.savedSettingGroups = []
            XCTAssertEqual(model.thumbnailSize, .extraLarge)
            XCTAssertEqual(FractalModel(defaults: defaults).thumbnailSize, .medium)
        }
    }

    @MainActor
    func testOlderSettingsWithoutThumbnailSizeUseDefault() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = [.export]
            model.imageFormat = .jpeg
            let data = try XCTUnwrap(defaults.data(forKey: "savedAppSettings"))
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            object.removeValue(forKey: "thumbnailSize")
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "savedAppSettings")
            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.thumbnailSize, .medium)
            XCTAssertEqual(restored.imageFormat, .jpeg)
        }
    }

    @MainActor
    func testOlderZoomSettingsWithoutResetCenterUseSymmetricDefault() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = [.zoom]
            model.resetCenter = .classicMandelbrot
            let data = try XCTUnwrap(defaults.data(forKey: "savedAppSettings"))
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            object.removeValue(forKey: "resetCenter")
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "savedAppSettings")
            XCTAssertEqual(FractalModel(defaults: defaults).resetCenter, .symmetric)
        }
    }

    @MainActor
    func testDefaultPolicyAndLegacyZoomMigration() throws {
        try withDefaults { defaults in
            defaults.set("keepPosition", forKey: "clickZoomBehavior")
            let model = FractalModel(defaults: defaults)
            XCTAssertEqual(model.savedSettingGroups, SavedSettingGroup.defaultSelectedGroups)
            #if os(macOS)
            XCTAssertTrue(model.savedSettingGroups.contains(.fullScreen))
            #else
            XCTAssertFalse(model.savedSettingGroups.contains(.fullScreen))
            #endif
            XCTAssertEqual(model.clickZoomBehavior, .keepPosition)
            model.parameters = customParameters
            model.saveSettings()
            model.smallZoomStep = .one
            XCTAssertNil(defaults.object(forKey: "clickZoomBehavior"))
            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.clickZoomBehavior, .keepPosition)
            XCTAssertEqual(restored.smallZoomStep, .one)
            XCTAssertEqual(restored.parameters, customParameters)
        }
    }

    @MainActor
    func testFilenameDisplayDefaultsOnAndPersists() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            XCTAssertTrue(model.showLoadedDocumentName)

            model.showLoadedDocumentName = false
            XCTAssertFalse(FractalModel(defaults: defaults).showLoadedDocumentName)

            model.showLoadedDocumentName = true
            XCTAssertTrue(FractalModel(defaults: defaults).showLoadedDocumentName)
        }
    }

    @MainActor
    func testRandomiseOptionsPersistIndependentlyOfSavedGroups() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            XCTAssertTrue(model.randomiseOptions.view)
            XCTAssertFalse(model.randomiseOptions.juliaMode)
            XCTAssertFalse(model.randomiseOptions.juliaCoordinates)
            XCTAssertTrue(model.randomiseOptions.insideOut)
            model.savedSettingGroups = []
            model.randomiseOptions.view = false
            model.randomiseOptions.juliaMode = true
            model.randomiseOptions.juliaCoordinates = true
            model.randomiseOptions.insideOut = false
            let restored = FractalModel(defaults: defaults)
            XCTAssertFalse(restored.randomiseOptions.view)
            XCTAssertTrue(restored.randomiseOptions.juliaMode)
            XCTAssertTrue(restored.randomiseOptions.juliaCoordinates)
            XCTAssertFalse(restored.randomiseOptions.insideOut)
            restored.randomiseOptions.juliaMode = false
            XCTAssertFalse(FractalModel(defaults: defaults).randomiseOptions.juliaMode)
            XCTAssertTrue(FractalModel(defaults: defaults).randomiseOptions.juliaCoordinates)
        }
    }

    @MainActor
    func testLegacyRandomiseJuliaOptionRestoresBothJuliaOptions() throws {
        try withDefaults { defaults in
            defaults.set(true, forKey: "randomiseJulia")

            let model = FractalModel(defaults: defaults)

            XCTAssertTrue(model.randomiseOptions.juliaMode)
            XCTAssertTrue(model.randomiseOptions.juliaCoordinates)
        }
    }

    @MainActor
    func testFirstRunDefaultsRememberAllAvailableGroups() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            XCTAssertEqual(model.savedSettingGroups, Set(SavedSettingGroup.availableGroups))
            model.parameters = customParameters
            model.renderingBackend = .cpu
            model.showInspector = true
            model.inspectorTab = .fractal
            model.imageDisplayMode = ImageDisplayMode.platformDefault == .fitToWindow ? .actualPixels : .fitToWindow
            model.imageFormat = .jpeg

            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.savedSettingGroups, model.savedSettingGroups)
            XCTAssertEqual(restored.parameters, customParameters)
            XCTAssertEqual(restored.renderingBackend, .cpu)
            XCTAssertTrue(restored.showInspector)
            XCTAssertEqual(restored.inspectorTab, .fractal)
            XCTAssertEqual(restored.imageDisplayMode, model.imageDisplayMode)
            XCTAssertEqual(restored.imageFormat, .jpeg)
        }
    }

    @MainActor
    func testExistingSavedGroupSelectionIsNotExpandedByNewDefaults() throws {
        try withDefaults { defaults in
            defaults.set(["zoom"], forKey: "savedSettingGroups")
            let model = FractalModel(defaults: defaults)
            XCTAssertEqual(model.savedSettingGroups, [.zoom])
            model.showInspector = true
            model.imageFormat = .jpeg

            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.savedSettingGroups, [.zoom])
            XCTAssertFalse(restored.showInspector)
            XCTAssertEqual(restored.imageFormat, .png)
        }
    }

    @MainActor
    func testCorruptSnapshotAndUnknownGroupsFallBackSafely() throws {
        try withDefaults { defaults in
            defaults.set(["size", "future-setting"], forKey: "savedSettingGroups")
            defaults.set(Data("not JSON".utf8), forKey: "savedAppSettings")
            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.savedSettingGroups, [.size])
            XCTAssertEqual(restored.parameters, ExampleCatalog.startupParameters)
        }
    }

    @MainActor
    func testOlderSavedSettingsWithoutBackendStillRestore() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = [.colour]
            model.parameters.colors.offset = [11, 22, 33]
            let data = try XCTUnwrap(defaults.data(forKey: "savedAppSettings"))
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            object.removeValue(forKey: "renderingBackend")
            object.removeValue(forKey: "isFullScreen")
            object.removeValue(forKey: "smallZoomStep")
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "savedAppSettings")
            let restored = FractalModel(defaults: defaults)
            XCTAssertEqual(restored.parameters.colors.offset, [11, 22, 33])
            XCTAssertEqual(restored.renderingBackend, .metal)
            XCTAssertFalse(restored.isFullScreen)
            XCTAssertEqual(restored.smallZoomStep, .five)
        }
    }

    @MainActor
    func testFullScreenPreferenceCanBeSavedAndOptedOutIndependently() throws {
        try withDefaults { defaults in
            let model = FractalModel(defaults: defaults)
            model.savedSettingGroups = [.fullScreen]
            model.isFullScreen = true
            XCTAssertTrue(FractalModel(defaults: defaults).isFullScreen)
            model.isFullScreen = false
            XCTAssertFalse(FractalModel(defaults: defaults).isFullScreen)
            model.isFullScreen = true
            model.savedSettingGroups = []
            XCTAssertTrue(model.isFullScreen, "Opting out must not change the current window")
            XCTAssertFalse(FractalModel(defaults: defaults).isFullScreen)
        }
    }
}
