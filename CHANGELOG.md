## 1.0.2

- Fix the sheet being slightly moved when the pointer is cancelled by the system (e.g. iOS home indicator swipe / app switcher). The sheet now returns to the position it had before the cancelled gesture.

## 1.0.1

- Rename `LICENSE.txt` to `LICENSE` so the MIT license is picked up by Flutter's `LicenseRegistry`.
- Remove the `non_uniform_border` dependency in favor of Flutter's built-in `Border`.
- Convert the project from a Flutter module to a plain package.

## 1.0.0

- Initial release of `ScrollableBottomSheet`: a draggable bottom sheet with min/max height, optional snap positions, fling handling and support for nested (including horizontal) scrolling.
- `ScrollableBottomSheetData` exposes the current height and animation value to descendants.
