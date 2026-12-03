# Tysty

[![standard-readme compliant](https://img.shields.io/badge/readme%20style-standard-brightgreen.svg?style=flat-square)](https://github.com/RichardLitt/standard-readme)
[![conventional commit compliant](https://img.shields.io/badge/git%20commit-conventional%20commit-brightgreen.svg?style=flat-square)](https://www.conventionalcommits.org/en/v1.0.0/#specification)
[![git flow compliant](https://img.shields.io/badge/branch-git%20flow-brightgreen.svg?style=flat-square)](./doc/README.gitflow.md)

## Introduction

Tysty is a programmable document management and publishing framework for Typst, originally developed as part of [Wishful Thinking](https://github.com/mujiu555/Wishful-Thinking).

It provides a unified document model for organizing, composing, referencing, and publishing documents across PDF, HTML, and static websites. Inspired by Emacs Org-mode, Tysty extends this foundation with knowledge management, task management, and spreadsheet-style computation.

Its main features include:

- **Document management:** structured metadata, document hierarchies, hierarchical tags, cross-references, backlinks, and document navigation.
- **Multi-backend publishing:** compose and publish the same document collection as PDF, HTML, or a static website.
- **Task management:** task states and histories, dependencies, priorities, recurring tasks, progress summaries, calendars, agendas, and timelines.
- **Spreadsheet computation:** cell references, structured column formulas, automatic dependency resolution, and user-defined Typst expressions.
- **Experimental programming utilities:** records, enumerations, method implementations, and UUID generation.

Tysty is designed as a collection of composable abstractions rather than a standalone application or a prescribed workflow. Its components can be used independently within ordinary Typst documents, allowing users to build their own notebooks, knowledge bases, project documentation, and publishing workflows.

### Referencing

<!-- Reserved for references to be documented. -->

### Credit: Code/Library

<!-- Reserved for code and library acknowledgements to be documented. -->

## Structure

The project is organized as follows:

```txt
Root: /                         ; Project root
+- .git/                        ; git repository
+- doc/                         ; documentation & copyright information
|  +- LICENSE                   ; copy of the LICENSE
|  +- LICENSE.apache            ; copy of the original LICENSE
|  +- README                    ; README for directory `doc`
|  +- README.commit.md          ; git commit convention
|  +- README.gitflow.md         ; git flow convention
|  +- README.release.md         ; semantic versioning 
+- lib/                         ; libraries
|  +- _lib.typ/                 ; source code
+- .gitignore
+- LICENSE
+- README.md
+- typst.toml                   ; library spec
```

## Usage

API reference: [English](doc/README.api.en.md) · [简体中文](doc/README.api.zh_cn.md)

```typst
// Save this example as notebook.typ.
// Compile with: typst compile --root . notebook.typ
// Requires Typst 0.15.0 or later.
#import "@preview/tysty:0.2.1": *
// Top-level APIs automatically select PDF or HTML at the call site.
// Explicit pdf.* and html.* APIs remain available.
// Export this source as HTML with: typst compile --features html notebook.typ notebook.html
#show: chrome
// Display source links and authors, date, and tags below document titles.
#show: doc-heading

// Set the prefix for document file-path links.
#set-base("file:///path/to/project/")

// Register a namespace and its nested tags.
#let topics = (tag.register)("notebook", (
  science: (physics: (:),),
))
#let physics = topics.children.science.children.physics.tag
// Attach a tag to a document by adding tags: (physics,) to its entry call.

// Declare and render a document with entry.
// use cover to render cover instead of heading
// id, title, and authors are required; authors is an array of names or author records.
// Each document id must be unique within one compilation.
// Omitting parent-id inherits the current document, if one exists.
// Use parent-id: auto to declare an independent root.
#entry(
  id: "notebook",
  file-path: "notebook.typ",
  cover: true,
  title: [Book],
  authors: ("Alice",),
  date: datetime(year: 2026, month: 10, day: 30),
  tags: (physics,),
)[
  // Automatic outline: headings in PDF/single HTML, document routes in bundles.
  #mkoutline()
]

// entry renders a heading and body, registers the document as a reference
// target, and adds it to the prev/next reading sequence.
#entry(
  id: "note 1",
  file-path: "notebook.typ",
  parent-id: auto,
  title: [Note 1],
  authors: ("Alice",),
  date: datetime(year: 2026, month: 10, day: 30),
)[
  // Query children before a nested entry changes the current document.
  #render-children(title: [Children])

  // embed increases the heading offset in PDF and restores the outer document context.
  // For a separate source file, use #embed(include "child.typ").
  // Semantic parent relationships are declared explicitly with parent-id.
  #embed[
    #entry(
      id: "sub note 1",
      file-path: "notebook.typ",
      parent-id: "note 1",
      title: [Sub Note 1],
      authors: ("Alice",),
      date: datetime(year: 2026, month: 10, day: 30, hour: 23, minute: 46, second: 0),
    )[
      sub note 1 content
    ]
  ]
  // entry can declare and render a document directly, without embed.
  #entry(
    id: "sub note 2",
    file-path: "notebook.typ",
    parent-id: "note 1",
    title: [Sub Note 2],
    authors: ("Alice",),
    date: datetime(year: 2026, month: 10, day: 30, hour: 23, minute: 46, second: 0),
  )[
    sub note 2 content
    #mkindex("label")[content shown]
  ]

]

// A semantic child can also appear outside an embedded body.
#entry(
  id: "sub note 3",
  file-path: "notebook.typ",
  parent-id: "note 1",
  title: [Sub Note 3],
  authors: ("Alice",),
  date: datetime(year: 2026, month: 10, day: 30, hour: 23, minute: 46, second: 0),
)[
  sub note 3 content
  #lookup("label")[reference]
]

#let alice = (author.new)(
  name: "Alice",
  home: "https://example.com/",
  email: "no.reply@github.com",
  affiliation: "",
  orcid: "",
)

#let topics2 = (tag.register)(
  // register tag namespace
  "topics:root",
  (
  // two sub tag
    index: (:),
    about: (:),
  ),
)

#let index = topics2.children.index.tag
#let about = topics2.children.about.tag

#entry(
  id: "note 2",
  file-path: "notebook.typ",
  parent-id: auto,
  title: [Note 2],
  authors: (alice,),
  date: datetime(year: 2026, month: 10, day: 30, hour: 23, minute: 46, second: 0),
  // you can define category for a document
  category: (category.book)(
    publisher: "github",
    isbn: "(none)",
    edition: "0.2.1",
  ),
  tags: (index,),
)[
  // Apply num inside the entry body to number its section headings.
  #show: num.with(pattern: "1.")
  = Overview
  Create and render a new document.
  == Details
  Section numbers omit the surrounding document heading.
]

#render-tags(topics)

// Reference a registered target with #lookup("sub note 1", [Sub Note 1]).
// In a context block, backlinkref("sub note 1") returns its recorded references.
// render-children(title: [Child notes]) lists children of the current document.
// render-tags(topics) renders the registered tag tree and its rendered notes.
// These views resolve registered targets even when they appear later in the source.
```

### Static site generation

```typst
// Save as site.typ. Requires Typst 0.15.0 or later.
// Compile with: typst compile --root . --features html,bundle --format bundle site.typ output
#import "@preview/tysty:0.2.1": *
#show: chrome
// Display source links and authors, date, and tags below document titles.
#show: doc-heading

// Declare and render the root page explicitly, just like the child pages below.
#entry(id: "home", file-path: "site.typ", title: [Notebook], authors: ())[Entry page]

// An embed can declare and emit its own child page. The route is computed
// from the document ID; nested ancestors become route directories.
// In bundle mode, keep page-producing entry calls outside another page's body.
#embed[
  #entry(id: "research", file-path: "site.typ", parent-id: "home", title: [Research], authors: ())[
    // Number sections within this page, including when this is its first content.
    #show: num.with(pattern: "1.")
    = Research questions
    Research notes.
    == Open problems
    More to explore.
    // The automatic mkoutline selects the route-aware document tree in bundles.
    #mkoutline()
  ]

  #embed[
    #entry(id: "review", file-path: "site.typ", parent-id: "research", title: [Review], authors: ())[
      Literature review.
      // Reuse the research page's body in this page.
      #ssg.ref("research")
    ]
  ]
]

// Outputs: index.html, research/index.html,
// research/review/index.html, and tysty.css.
// entry uses each document's metadata and parent chain to determine its route.
// Navigation and breadcrumbs are in the top bar; the current title and section links appear in the right sidebar.
// mkoutline() uses Typst's outline for PDF/single HTML and SSG routes for bundles.
// Keep page-producing entry calls outside another page's entry body.
```

### Checklists and progress

Use `checkbox` to render a checklist. Mark items with `[ ]` or `[X]` and
use `[%]` on the parent item to display completion progress.

```typst
#import "@preview/tysty:0.2.1": checkbox
#show: checkbox

- [%] Release checklist
  - [X] Update the documentation
  - [ ] Review the examples
```

![Release checklist with one of two items complete](doc/imgs/checklist-progress.png)

See the [`checkbox` API reference](doc/README.api.en.md#checkbox) for
cancelled items and custom progress formatting.

### Todo list and monthly calendar

Use `task` to give each item a label and `todo` to set its opening date,
scheduled start, and deadline. The `todo-list` show rule displays each task's
current status. Pass the same labels to `mkcalendar` to show their schedules
on a monthly calendar.

```typst
#import "@preview/tysty:0.2.1": *
#let dec(day) = datetime(year: 2026, month: 12, day: day)
#show list: todo-list

= Tasks

- #task(<draft>, todo(dec(1), dec(3), dec(8)), wip(dec(4)), [Draft release notes])
- #task(<review>, todo(dec(2), dec(7), dec(10)), [Review the documentation])

= December 2026

#mkcalendar(m: dec(1), todos: (<draft>, <review>))
```

The list shows the draft as `WIP` and the review as `TODO`. The calendar shows
the draft from December 4 through 8 and the review from December 7 through 10.

![Task statuses and the December 2026 calendar with both scheduled tasks](doc/imgs/todo-calendar.png)

See the API reference for [`todo-list`](doc/README.api.en.md#todo-list) and
[`mkcalendar`](doc/README.api.en.md#mkcalendar).

The following issue tracker combines entry metadata, task dependencies, progress summaries, acceptance checkboxes, and a timeline.

```typst
#import "@preview/tysty:0.2.1": *

#show: chrome
#show: doc-heading

#let tags = (tag.register)("tysty", (
  enhancement: (:),
  module: (
    sheet: (:),
    render: (:),
  ),
))

#let nov(d) = datetime(year: 2026, month: 11, day: d)
#let dec(d) = datetime(year: 2026, month: 12, day: d)

#entry(
  id: "tysty-issue-18",
  title: [Enhanced Table Calculation],
  authors: ("mujiu555",),
  date: nov(8),
  file-path: "https://github.com/mujiu555/tysty/issues/18",
  tags: (
    tags.children.enhancement.tag,
    tags.children.module.children.sheet.tag,
  ),
  tlb: (
    issue: 18,
    repository: "mujiu555/tysty",
    assignee: "mujiu555",
  ),
)[
  #show: num.with(pattern: "1.")
  = #task(
    <issue-18>,
    todo(nov(8), nov(27), dec(15)),
    wip(nov(27)),
    [Enhanced Table Calculation],
  )

  == Motivation

  Provide Excel-like table calculation in Typst,
  including cell dependency graphs and function
  evaluation.

  == Implementation

  #show list: todo-list

  - #task(
      <sheet-summary>,
      summary("{done}/{total} ({percent})"),
      [Enhanced Table Calculation],
    )

    - #task(
        <sheet-model>,
        todo(nov(8), nov(27), nov(28)),
        wip(nov(27)),
        done(nov(28)),
        [Cell and sheet data model],
      )

    - #task(
        <sheet-graph>,
        todo(nov(8), nov(27), nov(28)),
        wip(nov(27)),
        done(nov(28)),
        deps: (<sheet-model>,),
        [Dependency graph and evaluation order],
      )

    - #task(
        <sheet-formula>,
        todo(nov(8), nov(27), nov(28)),
        wip(nov(27)),
        done(nov(28)),
        deps: (<sheet-graph>,),
        [Formula evaluation and function support],
      )

    - #task(
        <sheet-columns>,
        todo(nov(8), nov(28), nov(29)),
        wip(nov(28)),
        done(nov(29)),
        deps: (<sheet-formula>,),
        [Named-column formulas],
      )

    - #task(
        <sheet-table>,
        todo(nov(8), nov(28), nov(30)),
        wip(nov(28)),
        done(nov(30)),
        [Integration with table and mksheet],
      )

    - #task(
        <sheet-explicit>,
        todo(dec(2), dec(2), dec(5)),
        wip(dec(2)),
        [Explicit cell value support],
      )

    - #task(
        <sheet-verification>,
        todo(dec(2), dec(5), dec(15)),
        deps: (<sheet-explicit>,),
        [Final verification],
      )

  == Acceptance Criteria

  #[
    #show: checkbox

    - [%] Spreadsheet calculation
      - [X] Cell dependencies
      - [X] Topological evaluation
      - [X] Cycle detection
      - [X] Named-column references
      - [X] Custom functions
      - [X] Error propagation
      - [ ] Explicit cell overrides verified
      - [ ] Final regression verification
  ]

  == Timeline

  #mktimeline(
    nov(27),
    dec(15),
    todos: (
      <sheet-model>,
      <sheet-graph>,
      <sheet-formula>,
      <sheet-columns>,
      <sheet-table>,
      <sheet-explicit>,
      <sheet-verification>,
    ),
  )
]
```

![Enhanced Table Calculation issue with task progress, acceptance criteria, and its November–December timeline](doc/imgs/issue-timeline.png)

### Spreadsheet calculations

Use a named-column formula to calculate each line amount in a purchase order.
An `auto` cell uses the column formula, and an explicit value takes precedence.
The pen row uses the agreed price of 18 for the line amount, overriding the
calculated amount of 20.

Save this example as a `.typ` file at the repository root to use the current
checkout.

```typst
#import "lib/_lib.typ/lib.typ": table

#table(
  columns: 4,
  headers: ("item", "qty", "price", "amount"),
  formulas: ("@amount = @qty * @price",),

  [Notebook], 3, 12, auto,
  [Pen], 5, 4, 18,
  [Total], [], [], (
    deps: ((3, 0), (3, 1)),
    fun: amounts => amounts.at(0).payload + amounts.at(1).payload,
  ),
)
```

The amount column displays 36, 18, and 54. The total references both amount
cells by zero-based `(column, data row)` coordinates, excluding the header.

![Rendered purchase table showing 36 for Notebook, the explicit 18 for Pen, and a total of 54](doc/imgs/spreadsheet-calculations.png)

### Output previews

These previews were generated from the examples above using the current repository source.

#### Static site generation

The generated site includes page navigation, breadcrumbs, section outlines, and reusable page content.

| Home | Research | Review with reused research content |
| --- | --- | --- |
| ![SSG home page](doc/imgs/site-home.png) | ![SSG research page with document tree and section outline](doc/imgs/research-html.png) | ![SSG review page reusing the research page body](doc/imgs/review-html.png) |

#### PDF

The PDF output includes a cover, an automatic contents page, document headings, and nested notes.

| Cover | Contents |
| --- | --- |
| ![PDF book cover](doc/imgs/notebook-pdf-1.png) | ![PDF contents page](doc/imgs/notebook-pdf-2.png) |

| Note | Nested note |
| --- | --- |
| ![PDF note heading and metadata](doc/imgs/notebook-pdf-3.png) | ![PDF nested note and navigation](doc/imgs/notebook-pdf-4.png) |

#### Single-file HTML

The same notebook rendered as HTML, with a cover, automatic outline, and document navigation.

![Single-file HTML notebook showing its cover and automatic contents](doc/imgs/notebook-html.png)

### UID identifiers

`uid(namespace, name)` uses pure Typst FNV-1a 32 with native integer bit
operations. These identifiers are **non-standard UUIDs that borrow the UUID
container**, not UUID v5. The input is the namespace's 16 bytes followed by the
name's UTF-8 bytes (or raw bytes). Names are preserved without normalization.
The initial hash is 2166136261; each byte is XORed into it, then multiplied by
16777619 modulo 2^32.

The result is `hhhhhhhh-0000-8000-8000-000000000000`, where `hhhhhhhh` is the
lowercase, zero-padded 32-bit hash. The remaining fields are fixed formatting;
they add no entropy. The effective hash space is only 32 bits, so collisions are
possible; this is not a cryptographic hash or a uniqueness guarantee. Namespace
strings remain case-insensitive, and 16-byte namespaces are also accepted.
Existing UUID v5 values and all derived IDs change with this algorithm.

Built-in identifiers use the precomputed FNV-1a 32 table in
`lib/_lib.typ/uid.builtin.json`. Cache keys include the complete namespace and
name; inputs absent from the table are computed with the same pure Typst
implementation. The cache is available during module initialization.

## Plans

- Enhanced tables, calculations, and cell management
- Calendar generation and TODO management
- Ledger management and automatic billing generation

## Related Efforts

<!-- Reserved for related projects to be documented. -->

## Maintainers

[github@mujiu555(暮玖)](https://github.com/mujiu555)

## Contributing

Explore the repository and open a pull request to fix a problem or suggest an improvement.

## License

[Apache License 2.0](LICENSE).
