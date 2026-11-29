#import "util.typ": _match
#import "pdf.render.typ" as _pdf
#import "html.render.typ" as _html
#import "render.common.typ": lookup, set-base
#import "ssg.render.typ" as _ssg
#import "art.typ": current, meta
#import "sheet.typ": mksheet

// Resolve at the call site: a bundle may contain both HTML and paged documents.
// PNG/SVG export and HTML frames also use Typst's "paged" target.
#let _auto(paged, web) = (..args) => context {
  if target() == "paged" { paged(..args) } else { web(..args) }
}

#let mkcover = _auto(_pdf.mkcover, _html.mkcover)
#let doc-heading = _auto(_pdf.doc-heading, _html.doc-heading)
#let embed(..args) = context {
  if target() == "bundle" or _ssg.is-bundle-output() { _ssg.embed(..args) } else if target() == "paged" {
    _pdf.embed(..args)
  } else { _html.embed(..args) }
}

#let mkdoc(..args) = context {
  if target() == "bundle" {
    _ssg.mkdoc(..args)
  } else if target() == "paged" {
    _pdf.mkdoc(..args)
  } else {
    _html.mkdoc(..args)
  }
}

#let mkoutline(..args) = context {
  if target() == "bundle" or _ssg.is-bundle-output() {
    _ssg.mkoutline(..args)
  } else {
    outline(..args)
  }
}

#let render-children = _auto(_pdf.render-children, _html.render-children)

#let render-tags = _auto(_pdf.render-tags, _html.render-tags)

#let entry(..args, cover: false, content) = context {
  let fields = arguments.named(args)
  if not ("parent-id" in fields) {
    let parent = (current.get)().at("id", default: auto)
    if parent != auto {
      fields.insert("parent-id", parent)
    }
  }
  meta(..fields) + mkdoc(cover: cover, content)
}

// A bundle needs its shared assets; individual pages provide their own shell.
#let chrome(body, css: none, ..options) = {
  if css != none { (_html.stylesheet.update)(css) }
  context {
    if target() == "bundle" {
      _html.bundle(body, ..options)
    } else if target() == "html" {
      _html.chrome(body, ..options)
    } else {
      _pdf.chrome(body, ..options)
    }
  }
}

// #show: num.with(pattern: "1.")...
#let num(body, pattern: none, ..rest) = context {
  let base-level = heading.offset + 1

  counter(heading).update(0)
  set heading(
    offset: base-level,
    numbering: if pattern == none {
      none
    } else {
      (..nums) => numbering(
        pattern,
        ..nums.pos().slice(base-level),
      )
    },
    ..rest,
  )

  body
}

#let table(
  columns: 1,
  headers: auto,
  formulas: auto,
  scope: (:),
  ..entities,
) = {
  let cells = arguments.pos(entities)
  let args = arguments.named(entities)
  std.table(
    columns: columns,
    ..mksheet(
      columns: columns,
      headers: headers,
      formulas: formulas,
      scope: scope,
      ..cells,
    ),
    ..args
  )
}

// Read task metadata without crossing nested lists when collecting owners.
#let _list-tasks(body, descend: true) = {
  if body.func() == metadata {
    return if body.has("label") and body.label == <tysty-todos> { (body.value,) } else { () }
  }
  if not descend and body.func() in (list, list.item) { return () }
  if body.has("children") {
    let tasks = ()
    for child in body.children { tasks += _list-tasks(child, descend: descend) }
    return tasks
  }
  if body.has("body") { return _list-tasks(body.body, descend: descend) }
  ()
}

// #show list: todo-list.with(names: (todo: "待办", wip: "进行中"))
// Task metadata precedes its body and remains queryable through its show rule.
#let todo-list(body, names: (:)) = {
  let defaults = (
    todo: "TODO",
    wip: "WIP",
    waiting: "WAITING",
    done: "DONE",
    failed: "FAILED",
    deferred: "DEFERRED",
    cancelled: "CANCELLED",
    restart: "RESTART",
    repeated: "REPEATED",
  )
  assert(_match(dictionary, names), message: "task state names must be a dictionary")
  for (name, display) in names {
    assert(name in defaults, message: "unknown task state: " + name)
    assert(_match(str, display) or _match(content, display),
      message: "task state names must be strings or content")
  }
  let names = defaults + names
  let summaries = ()
  for child in body.children {
    let owners = _list-tasks(child.body, descend: false)
    let owner-labels = owners.map(task => task.label)
    let descendants = _list-tasks(child.body).filter(task => not (task.label in owner-labels) and task.kind.variant == "normal")
    let total = descendants.len()
    let done = descendants.filter(task => task.kind.payload.status.variant == "done").len()
    for owner in owners.filter(task => task.kind.variant == "summary") {
      let display = owner.kind.payload.format
        .replace("{done}", str(done))
        .replace("{total}", str(total))
        .replace("{percent}", if total == 0 { "—" } else { str(calc.round(100 * done / total)) + "%" })
      summaries.push((label: owner.label, display: display))
    }
  }
  show <tysty-todos>: item => {
    let kind = item.value.kind
    if kind.variant == "summary" {
      let summary = summaries.find(entry => entry.label == item.value.label)
      return [#strong(summary.display) ]
    }
    let state = if kind.variant == "normal" { kind.payload.status.variant } else { "repeated" }
    [#strong(names.at(state)) ]
  }
  body
}
