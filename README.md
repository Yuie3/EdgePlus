# EdgePlus

Quality-of-life additions for **older iOS Microsoft Edge** (jailbreak tweak).

## Features

### Favorites web-page count
Shows the recursive web-page (URL) count next to each folder in the favorites
list, e.g. `工作 (12)`. Folders themselves are **not** counted — only pages,
counted all the way down through any nested sub-folders to the leaves. An empty
folder shows `(0)`; URL rows show nothing.

## How it works

Edge's favorites screen is Chromium's native bookmarks UI. Each row's model item
is a `BookmarksHomeNodeItem`, which holds the C++ `BookmarkNode` and configures the
`TableViewBookmarksFolderCell`. The tweak hooks its `configureCell:withStyler:` to
read the `BookmarkNode` tree directly (the bookmark C++ symbols are stripped, so it uses
fixed struct offsets — `type_` and the `children_` vector — which are stable
because this build is permanently pinned to `125.0.2535.96`), recursively counts
URL nodes, and renders the number into the folder cell.

## Build

```sh
THEOS=~/theos make package FINALPACKAGE=1   # output in packages/
```

## Compatibility

- Microsoft Edge for iOS `125.0.2535.96` (bundle `com.microsoft.msedge`).
- rootless jailbreak (Dopamine / ElleKit).
- **Make sure tweak injection into Edge is enabled** (e.g. don't exclude Edge in Choicy),
  otherwise the tweak has no effect.
- Coexists with [EdgeSyncFix](https://github.com/Yuie3/EdgeSyncFix).

## License

MIT
