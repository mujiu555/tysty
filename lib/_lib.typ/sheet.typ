#import "record.typ": impl_record, record
#import "enum.typ": enumerator
#import "util.typ": _match

#let coord = record(x: int, y: int)
#let coord-key(x, y) = str(x) + "," + str(y)

#let _cell-cont = enumerator(
  inum: int,
  dec: decimal,
  text: content,
  logic: bool,
  error: int,
  formular: record(deps: array, fun: function),
)

// Normalize constants and formula results using the same value types.
#let _wrap-value(value) = {
  if _match(_cell-cont, value) { return value }
  if type(value) == int { return (_cell-cont.inum)(value) }
  if type(value) == decimal { return (_cell-cont.dec)(value) }
  if type(value) == bool { return (_cell-cont.logic)(value) }
  if type(value) == str { return (_cell-cont.text)([#value]) }
  assert(type(value) == content, message: "expected content, a string, integer, decimal, boolean, or cell value")
  (_cell-cont.text)(value)
}

#let cell = record(
  ctnt: _cell-cont,
  x: int,
  y: int,
)

#let sheet = record(
  cells: array,
)

// Formulas declare coordinate dependencies and receive their values in order.
#let graph = record(nodes: dictionary, deps: dictionary, users: dictionary, order: array)
#let graph = impl_record(
  graph,
  evaluate: self => {
    let values = (:)
    for key in self.order {
      let value = self.nodes.at(key).ctnt
      if value.variant == "formular" {
        let args = value.payload.deps.map(dep => values.at(coord-key(dep.x, dep.y)))
        let errors = args.filter(arg => arg.variant == "error")
        value = if errors.len() > 0 { errors.first() } else { _wrap-value((value.payload.fun)(args)) }
        assert(value.variant != "formular", message: "formula cannot return a formula")
      }
      values.insert(key, value)
    }
    values
  },
)

#let _resolve(self) = {
  let nodes = (:)
  let edges = (:)
  let users = (:)
  for node in self.cells {
    assert(_match(cell, node), message: "sheet cells must be cell instances")
    let key = coord-key(node.x, node.y)
    assert(not (key in nodes), message: "duplicate cell coordinate: " + key)
    nodes.insert(key, node)
    edges.insert(key, ())
    users.insert(key, ())
  }
  for (key, node) in nodes {
    if node.ctnt.variant != "formular" { continue }
    let references = node.ctnt.payload.deps
    let targets = ()
    for reference in references {
      assert(_match(coord, reference), message: "dependencies must be coord instances")
      let target = coord-key(reference.x, reference.y)
      assert(target in nodes, message: "missing dependency " + target + " referenced by " + key)
      if not (target in targets) {
        targets.push(target)
        users.insert(target, users.at(target) + (key,))
      }
    }
    edges.insert(key, targets)
  }
  let remaining = (:)
  let queue = ()
  for (key, node) in nodes {
    let count = edges.at(key).len()
    remaining.insert(key, count)
    if count == 0 { queue.push(key) }
  }
  let order = ()
  let cursor = 0
  while cursor < queue.len() {
    let key = queue.at(cursor)
    cursor += 1
    order.push(key)
    for user in users.at(key) {
      let count = remaining.at(user) - 1
      remaining.insert(user, count)
      if count == 0 { queue.push(user) }
    }
  }
  let blocked = nodes.keys().filter(key => remaining.at(key) > 0)
  assert(blocked.len() == 0, message: "cyclic dependencies; blocked cells: " + blocked.join(", "))
  (graph.new)(nodes: nodes, deps: edges, users: users, order: order)
}

#let sheet = impl_record(
  sheet,
  resolve: _resolve,
  evaluate: self => {
    let resolved = (self.resolve)()
    (resolved.evaluate)()
  },
)

// Plain table entries become constants; enum entries can also be formulas.
#let _table-value(value) = {
  if _match(_cell-cont, value) { return value }
  // Formula dictionaries use coordinate pairs instead of record constructors.
  if type(value) == dictionary and "deps" in value and "fun" in value {
    assert(type(value.deps) == array, message: "formula deps must be an array of (x, y) pairs")
    let deps = value.deps.map(pair => {
      assert(type(pair) == array, message: "formula dependency must be an (x, y) pair")
      assert(pair.len() == 2, message: "formula dependency must contain exactly x and y")
      (coord.new)(x: pair.at(0), y: pair.at(1))
    })
    value.insert("deps", deps)
    return (_cell-cont.formular)(..value)
  }
  _wrap-value(value)
}

#let _display-value(value) = {
  if value.variant == "text" {
    value.payload
  } else if value.variant == "error" {
    [#text("#ERROR(" + str(value.payload) + ")")]
  } else {
    [#str(value.payload)]
  }
}

#let mksheet(columns: 1, format-value: _display-value, ..entries) = {
  assert(
    type(columns) == int or type(columns) == array,
    message: "mksheet columns must be an integer or an array of track sizes",
  )
  let width = if type(columns) == int { columns } else { columns.len() }
  assert(width > 0, message: "mksheet requires at least one column")
  let cells = entries
    .pos()
    .enumerate()
    .map(((index, value)) => {
      (cell.new)(
        x: calc.rem(index, width),
        y: calc.floor(index / width),
        ctnt: _table-value(value),
      )
    })
  let source = (sheet.new)(cells: cells)
  let values = (source.evaluate)()
  let rendered = cells.map(node => format-value(values.at(coord-key(node.x, node.y))))
  return rendered
}
