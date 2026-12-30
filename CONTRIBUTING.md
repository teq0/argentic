# Contributing to Argentic

## Development requirements

- macOS with the full Xcode installation and its command-line tools selected.
  `xcode-select -p` should point to Xcode's `Contents/Developer` directory,
  rather than the standalone Command Line Tools directory.
- Mise and XcodeGen available on your `PATH`. With Homebrew, install them with
  `brew install mise xcodegen`.
- Python 3 for regenerating icons and renderer sources. Generated assets and
  source files are included, so regeneration is not needed for an ordinary
  build.

The Xcode project and build outputs are generated or ignored by Git. A fresh
clone does not contain `app/Argentic.xcodeproj`; Mise tasks generate it from
`app/project.yml` before building or running app tests. If Mise asks you to
trust the repository configuration, review `mise.toml` and run `mise trust`.

## Build and run

From the repository root, use Mise as the canonical macOS workflow:

```sh
mise run run
```

This generates the Xcode project, builds Debug and opens
`app/.build/DerivedData/Build/Products/Debug/Argentic.app`. Use `mise run build`
to build without launching, or `mise run generate` to generate only the Xcode
project.

Quit all running Argentic instances with Command-Q before launching a rebuilt
app; `open` can otherwise activate an existing process. Avoid mixing this
workflow with other DerivedData locations or using `open -n` to create another
instance.

## Tests

```sh
mise run test       # ArgenticCore package tests
mise run test-app   # macOS app tests
```

App tests use the same project-generation step, Debug configuration and
DerivedData directory as the build/run workflow. `mise run clean` cleans the
package and Xcode build outputs; it is not normally needed between builds.

App tests isolate the main app model from saved preferences. The native
full-screen regression test is opt-in because it opens test windows and changes
macOS Spaces. On an interactive Mac, run it from the repository root:

```sh
TEST_RUNNER_ARGENTIC_NATIVE_FULLSCREEN_TEST=1 mise run test-app -- \
  -only-testing:ArgenticAppTests/FullScreenWindowTests/testNativeFullScreenPersistsAndRestores
```

Leave the test windows open until the test completes. If macOS does not
activate the test app automatically, bring its regression-test window to the
foreground. The test requires an interactive desktop and does not change saved
app preferences.

## Generated sources and assets

Both rendering backends use the same formula, orbit-reduction, Lyapunov and
colour algorithms. `app/Tools/generate_cpu_renderer.py` generates the portable
C++ renderer from the Metal source, generated formulas and shared render
header. Rerun it after changing those inputs.

Shared formula IDs are declared in
`app/Sources/ArgenticCore/FormulaConstants.swift`. Metal embeds those constants
and the CPU generator reads the same declarations. Rerun the CPU generator
after editing the constants; IDs are stored in parameter files and must remain
stable.

The independent C++ oracle and Swift colour reference in the tests help verify
both renderer implementations.

To regenerate app icons after changing `icons/argentic.icon.png`, run this on
macOS from the repository root:

```sh
python3 app/Tools/generate_app_icon.py
```

The source must remain an opaque 1024 × 1024 PNG. The generator uses the Xcode
Swift toolchain and `sips`, without third-party image libraries.

## VS Code

Open the repository root in VS Code. Its generate, build and core-test tasks
call the corresponding Mise tasks from that directory. **Debug Argentic
(macOS)** builds through Mise before launching; **Debug Argentic (macOS, no
rebuild)** uses the existing executable. These launch configurations require a
debugger extension supporting the `lldb-dap` launch type, alongside Swift
language support.

If VS Code cannot find `mise` or `xcodegen`, restart it from a terminal where
those commands work, using `code .`.

## Local preferences

To clear saved defaults for the macOS developer build, quit all Argentic
instances first, then run:

```sh
mise run reset-defaults
```

Relaunch to use the startup preset without saved overrides. This removes
Argentic preferences, not exported images or parameter files. For the
non-destructive alternative, see **Clearing saved defaults** in
[FEATURES.md](FEATURES.md) or in-app Help.

## Releases

Release workflows, signing setup and release-note fragments are documented in
[docs/RELEASING.md](docs/RELEASING.md).
