## UI controls

The app draws Material controls on Android and iOS controls on iPhone (issue #124). Read the "Controls" table in CONTRIBUTING.md before you write or change any UI.

- Never use a raw `AlertDialog`, `showDialog`, `PopupMenuButton`, `TextField`, `SegmentedButton`, `DropdownButton`, `Slider`, `SwitchListTile(`, `CircularProgressIndicator(`, `LinearProgressIndicator`, `Icons.share` or any `Cupertino*` widget outside `lib/widgets/adaptive/`. Use `confirmDialog`, `AppDialog`, `AppMenuButton`, `AppTextField`, `AppSegments`, `AppPickerTile`, `AppSlider`, `AppProgressBar`, the `.adaptive` constructors and `Icons.adaptive`.
- A page never checks the platform (`Platform.isIOS`, `defaultTargetPlatform`, `context.appleLook`) to look different, and has no `Theme(` or switch colour of its own. That belongs in `lib/widgets/adaptive/` or `lib/theme/app_theme.dart`.
- A Material widget the app has not used before needs a decision about its look on iPhone first: see the steps under "Controls" in CONTRIBUTING.md.
- A control that has no shared version yet gets one in `lib/widgets/adaptive/` with both looks, tests for both platforms in `test/adaptive_controls_test.dart`, and a line in both tables.
- `test/shared_controls_test.dart` enforces this. When it fails, change the page. Do not weaken a rule, extend a list or add an exception just to make it pass; ask the user first.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
