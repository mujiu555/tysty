# Changelog

## 0.2.1

### Added

- Customize calendar weekday and month labels with `header` and `month`.
- Recurring tasks support per-occurrence status changes through `occurrence`. Calendar, agenda, and timeline views show each occurrence as a point or a time span, depending on its duration.
- Spreadsheet cells accept inline equations starting with `=`. Equations can reference named columns in the current row or cells by coordinate.
- `table` accepts a `format-value` function to customize how evaluated cells render.

### Changed

- Column formulas fill cells set to `auto`, so explicit values and individual cell formulas can override the column formula.
- Expanded the English and Simplified Chinese documentation with examples and screenshots for checklists, task tracking, and spreadsheet calculations.

### Upgrading from 0.2.0

- `mksheet` now returns a sheet. Call `(sheet.evaluate)()` to get the evaluated data cells before mapping or spreading them into a table.
- The package no longer exports `flatten`. Use Typst's built-in array method `items.flatten()`.

## 0.2.0

### Added

- Task tracking with `task`, `todo`, and `todo-list`, plus monthly calendar, agenda, and timeline views.
- Calculated tables with `table` and `mksheet`, including cell and column formulas.
- Document metadata lookup with `documents()`.

### Upgrading from 0.1.0

- Replace `#show: template` with `#show: chrome`. Add `#show: doc-heading` to display source links and document details. For explicit renderers, use `pdf.chrome` or `html.chrome`.
- Use `backlinkref(label)` to find backlinks to a specific label and `backlinks()` to retrieve all backlinks in the document.
- Pass the child outline title by name with `render-children(title: [Children])`.
- Update direct document metadata access from `parent_id` and `file_path` to `parent-id` and `file-path`.

## 0.1.2 (release branch)

- Split rendering setup and document heading details into `chrome` and `doc-heading`.
- Added `backlinkref(label)` and changed `backlinks()` to return all backlinks.
- Improved mobile HTML rendering and expanded the English and Simplified Chinese API references.

## 0.1.1

- Added per-document section numbering with `num` and exposed `mkdoc` at the package entry point.
- Fixed cover rendering and recursive rendering calls.
- Made renderer APIs more consistent and improved error messages.

## 0.1.0

- Initial Typst Universe release with linked notes, document metadata, tags, cross-references, and outlines.
- Supported PDF, single-file HTML, and static site bundles with navigation and reusable document bodies.
- Used deterministic FNV-1a identifiers.
