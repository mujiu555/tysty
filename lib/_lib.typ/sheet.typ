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
  pending: record(),
  formula: record(deps: array, fun: function),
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
  headers: array, // array(str)
  cells: array,
  formulas: array, // array(expression), structural formula
)

// A small arithmetic language: names, numbers, parentheses and + - * /.
// Recursive children contain expression enum instances. The current type
// system has no recursive type declaration, so child slots use dictionary.
#let _expr = enumerator(
  inum: int,
  dec: decimal,
  name: str,
  argument: int,
  unary: record(op: str, operand: dictionary),
  binary: record(op: str, left: dictionary, right: dictionary),
)
#let _bind-result = record(tree: _expr, deps: array)
#let _column-formula = record(target: int, tree: _expr, deps: array)
#let _operator = enumerator(
  group: record(),
  unary: str,
  binary: str,
)
#let _precedence(op) = {
  if op.variant == "unary" { 3 }
  else if op.payload in ("*", "/") { 2 }
  else { 1 }
}

#let _reduce-expr(values, op) = {
  if op.variant == "unary" {
    assert(values.len() >= 1, message: "missing unary operand")
    let operand = values.pop()
    values.push((_expr.unary)(op: op.payload, operand: operand))
  } else {
    assert(values.len() >= 2, message: "missing binary operand")
    let right = values.pop()
    let left = values.pop()
    values.push((_expr.binary)(op: op.payload, left: left, right: right))
  }
  values
}

// Operators and expressions form explicit stacks. A group marker isolates
// each parenthesized environment; prefix operators associate right-to-left.
#let _parse-expr(tokens, start) = {
  let operators = ()
  let values = ()
  let expect-operand = true
  for token in tokens.slice(start) {
    if token == "(" {
      assert(expect-operand, message: "expected operator before parenthesis")
      operators.push((_operator.group)())
    } else if token == ")" {
      assert(not expect-operand, message: "expected expression before closing parenthesis")
      while operators.len() > 0 and operators.last().variant != "group" {
        values = _reduce-expr(values, operators.pop())
      }
      assert(operators.len() > 0, message: "unmatched closing parenthesis")
      let marker = operators.pop()
    } else if token in ("+", "-", "*", "/") {
      if expect-operand {
        assert(token in ("+", "-"), message: "expected operand")
        operators.push((_operator.unary)(token))
      } else {
        let op = (_operator.binary)(token)
        while operators.len() > 0 and operators.last().variant != "group" {
          if _precedence(operators.last()) < _precedence(op) { break }
          values = _reduce-expr(values, operators.pop())
        }
        operators.push(op)
        expect-operand = true
      }
    } else {
      assert(expect-operand, message: "expected operator between operands")
      if token.match(regex("^[0-9]+(\\.[0-9]+)?$")) != none {
        values.push(if token.contains(".") { (_expr.dec)(decimal(token)) } else { (_expr.inum)(int(token)) })
      } else {
        assert(token.match(regex("^[A-Za-z_][A-Za-z_0-9]*$")) != none,
          message: "expected a number or column name")
        values.push((_expr.name)(token))
      }
      expect-operand = false
    }
  }
  assert(not expect-operand, message: "expected expression")
  while operators.len() > 0 {
    let op = operators.pop()
    assert(op.variant != "group", message: "expected closing parenthesis")
    values = _reduce-expr(values, op)
  }
  assert(values.len() == 1, message: "expected one expression")
  values.first()
}

#let _bind-expr(tree, headers, deps) = {
  if tree.variant == "name" {
    let column = headers.position(name => name == tree.payload)
    assert(column != none, message: "unknown column: " + tree.payload)
    if not (column in deps) { deps.push(column) }
    let argument = (_expr.argument)(deps.position(item => item == column))
    return (_bind-result.new)(tree: argument, deps: deps)
  }
  if tree.variant in ("inum", "dec") { return (_bind-result.new)(tree: tree, deps: deps) }
  if tree.variant == "unary" {
    let bound = _bind-expr(tree.payload.operand, headers, deps)
    return (_bind-result.new)(
      tree: (_expr.unary)( op: tree.payload.op, operand: bound.tree),
      deps: bound.deps,
    )
  }
  let left = _bind-expr(tree.payload.left, headers, deps)
  let right = _bind-expr(tree.payload.right, headers, left.deps)
  (_bind-result.new)(
    tree: (_expr.binary)( op: tree.payload.op, left: left.tree, right: right.tree),
    deps: right.deps,
  )
}

#let _compile-columns(headers, formulas) = {
  let names = ()
  for name in headers {
    assert(type(name) == str, message: "headers must be strings")
    assert(not (name in names), message: "duplicate header: " + name)
    names.push(name)
  }
  let compiled = ()
  for source in formulas {
    assert(type(source) == str, message: "column formulas must be strings")
    let matches = source.matches(regex("[A-Za-z_][A-Za-z_0-9]*|[0-9]+(\\.[0-9]+)?|[=()+*/-]"))
    let tokens = matches.map(item => item.text)
    assert(tokens.join("") == source.replace(regex("\\s+"), ""), message: "invalid formula token: " + source)
    assert(tokens.len() >= 3 and tokens.at(1) == "=", message: "expected column = expression")
    let target = headers.position(name => name == tokens.at(0))
    assert(target != none, message: "unknown target column: " + tokens.at(0))
    assert(not compiled.any(item => item.target == target), message: "duplicate column formula: " + tokens.at(0))
    let parsed = _parse-expr(tokens, 2)
    let bound = _bind-expr(parsed, headers, ())
    compiled.push((_column-formula.new)(target: target, tree: bound.tree, deps: bound.deps))
  }
  compiled
}

#let _eval-expr(tree, args) = {
  let kind = tree.variant
  if kind in ("inum", "dec") { return tree.payload }
  if kind == "argument" {
    let value = args.at(tree.payload)
    assert(value.variant in ("inum", "dec"), message: "column arithmetic requires numeric cells")
    return value.payload
  }
  let op = tree.payload.op
  if kind == "unary" {
    let operand = _eval-expr(tree.payload.operand, args)
    return if op == "-" { -operand } else { operand }
  }
  let left = _eval-expr(tree.payload.left, args)
  let right = _eval-expr(tree.payload.right, args)
  if type(left) == decimal or type(right) == decimal or op == "/" {
    left = decimal(left)
    right = decimal(right)
  }
  if op == "+" { left + right } else if op == "-" { left - right } else if op == "*" { left * right } else {
    assert(right != 0, message: "division by zero in column formula")
    left / right
  }
}

#let _expand-columns(self) = {
  let compiled = _compile-columns(self.headers, self.formulas)
  self.cells.map(node => {
    let formula = compiled.find(item => item.target == node.x)
    if formula == none {
      assert(node.ctnt.variant != "pending", message: "auto cell has no column formula")
      node
    } else {
      assert(node.ctnt.variant == "pending", message: "column formula requires auto cells")
      (cell.new)(x: node.x, y: node.y, ctnt: (_cell-cont.formula)(
        deps: formula.deps.map(x => (coord.new)(x: x, y: node.y)),
        fun: args => _eval-expr(formula.tree, args),
      ))
    }
  })
}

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
      if value.variant == "formula" {
        let args = self.deps.at(index).map(target => values.at(target))
        let errors = args.filter(arg => arg.variant == "error")
        value = if errors.len() > 0 { errors.first() } else { _wrap-value((value.payload.fun)(args)) }
        assert(not (value.variant in ("formula", "pending")), message: "formula cannot return a formula")
      }
      values.at(index) = value
    }
    values
  },
)

#let _resolve(self) = {
  let nodes = ()
  for node in _expand-columns(self) {
    assert(_match(cell, node), message: "sheet cells must be cell instances")
    assert(_node-index(nodes, node) == none, message: "duplicate cell coordinate: " + repr((node.x, node.y)))
    nodes.push(node)
  }
  let deps = nodes.map(node => ())
  let users = nodes.map(node => ())
  let remaining = nodes.map(node => 0)
  for (index, node) in nodes.enumerate() {
    if node.ctnt.variant != "formula" { continue }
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
  if value == auto { return (_cell-cont.pending)() }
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
    return (_cell-cont.formula)(..value)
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

// Returns header contents followed by row-major data contents for table(..result).
#let mksheet(columns: auto, headers: auto, formulas: auto, format-value: _display-value, ..entries) = {
  assert(entries.named().len() == 0, message: "pass table styling options to the native table")
  let headers = if headers == auto { () } else { headers }
  let formulas = if formulas == auto { () } else { formulas }
  assert(type(headers) == array and type(formulas) == array, message: "headers and formulas must be arrays or auto")
  assert(formulas.len() == 0 or headers.len() > 0, message: "column formulas require headers")
  if columns == auto { columns = if headers.len() > 0 { headers.len() } else { 1 } }
  assert(type(columns) == int or type(columns) == array, message: "columns must be auto, an integer or track array")
  let width = if type(columns) == int { columns } else { columns.len() }
  assert(width > 0, message: "mksheet requires at least one column")
  assert(headers.len() == 0 or headers.len() == width, message: "headers and columns must have the same width")
  assert(calc.rem(entries.pos().len(), width) == 0, message: "each row must contain one entry per column")
  let cells = entries
    .pos()
    .enumerate()
    .map(((index, value)) => {
      (cell.new)(x: calc.rem(index, width), y: calc.floor(index / width), ctnt: _table-value(value))
    })
  let source = (sheet.new)(headers: headers, formulas: formulas, cells: cells)
  let values = (source.evaluate)()
  headers.map(name => [#name]) + values.map(format-value)
}
