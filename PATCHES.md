# MTMR-J patches to upstream files

MTMR-J keeps its own code in separate files and changes upstream files only where it must.
Every such change is marked `MTMR-J:` in the code and listed here, so upstream merges stay easy to check.

| File | Change | Why |
|---|---|---|
| `MTMR/AppDelegate.swift` | Sparkle updater is not started; the "Check for Updates…" menu item is hidden | Sparkle's feed is the official MTMR; an update would replace this fork with the official build. The fork follows upstream with git. |
| `MTMR/ItemsParsing.swift` | `ItemType.plugin(type:config:)`; `SupportedTypesHolder.lookup` asks `JPlugins` first for `j.*` types | The single entry for MTMR-J widgets: presets use `"type": "j.<name>"`. |
| `MTMR/TouchBarController.swift` | `identifierBase` and `createItem` handle `.plugin` by calling `JPlugins` | Same entry, on the item-building side. |
| `MTMR.xcodeproj/project.pbxproj` | Synchronized folders: `MTMR/J` in the MTMR target; `MTMR/J/Base`, `MTMR/J/Core/Shared`, `MTMRTests/J` in the test target | New MTMR-J files are compiled without further project edits, so upstream merges of the project file stay small. |
