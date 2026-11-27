#import "record.typ": impl_record, record
#import "enum.typ": enumerator
#import "util.typ": _match

#let coord = record(
  x: int,
  y: int,
)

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

// Coordinates identify cells; array indices identify graph edges.
#let _node-index(nodes, position) = nodes.position(node => node.x == position.x and node.y == position.y)

// All arrays share nodes' input order. deps retains argument order and
// duplicates; users contains each dependent only once.
#let graph = record(
  nodes: array,
  deps: array,
  users: array,
  order: array,
)
#let graph = impl_record(
  graph,
  evaluate: self => {
    let values = self.nodes.map(node => node.ctnt)
    for index in self.order {
      let value = values.at(index)
      if value.variant == "formular" {
        let args = self.deps.at(index).map(target => values.at(target))
        let errors = args.filter(arg => arg.variant == "error")
        value = if errors.len() > 0 { errors.first() } else { _wrap-value((value.payload.fun)(args)) }
        assert(value.variant != "formular", message: "formula cannot return a formula")
      }
      values.at(index) = value
    }
    values
  },
)

#let _resolve(self) = {
  let nodes = ()
  for node in self.cells {
    assert(_match(cell, node), message: "sheet cells must be cell instances")
    assert(_node-index(nodes, node) == none, message: "duplicate cell coordinate: " + repr((node.x, node.y)))
    nodes.push(node)
  }
  let deps = nodes.map(node => ())
  let users = nodes.map(node => ())
  let remaining = nodes.map(node => 0)
  for (index, node) in nodes.enumerate() {
    if node.ctnt.variant != "formular" { continue }
    let targets = ()
    let unique = ()
    for reference in node.ctnt.payload.deps {
      assert(_match(coord, reference), message: "dependencies must be coord instances")
      let target = _node-index(nodes, reference)
      assert(target != none, message: "missing dependency: " + repr((reference.x, reference.y)))
      targets.push(target)
      if not (target in unique) {
        unique.push(target)
        users.at(target) = users.at(target) + (index,)
      }
    }
    deps.at(index) = targets
    remaining.at(index) = unique.len()
  }
  let queue = range(nodes.len()).filter(index => remaining.at(index) == 0)
  let order = ()
  let cursor = 0
  while cursor < queue.len() {
    let index = queue.at(cursor)
    cursor += 1
    order.push(index)
    for user in users.at(index) {
      remaining.at(user) -= 1
      if remaining.at(user) == 0 { queue.push(user) }
    }
  }
  let blocked = range(nodes.len())
    .filter(index => remaining.at(index) > 0)
    .map(index => (nodes.at(index).x, nodes.at(index).y))
  assert(blocked.len() == 0, message: "cyclic dependencies; blocked cells: " + repr(blocked))
  (graph.new)(nodes: nodes, deps: deps, users: users, order: order)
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
  let rendered = values.map(format-value)
  return rendered
}
