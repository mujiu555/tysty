#import "record.typ": record
#import "enum.typ": enumerator
#import "util.typ": _match
#import "time.typ": stamp
#import "state.typ": _mkstate

#let _task-state-names = (
  todo: "TODO",
  want: "WANT",
  about: "ABOUT",
  begin: "BEGIN",
  wip: "WIP",
  waiting: "WAITING",
  done: "DONE",
  failed: "FAILED",
  deferred: "DEFERRED",
  cancelled: "CANCELLED",
  restart: "RESTART",
  repeated: "REPEATED",
)

#let todo-labels = _mkstate("todo-labels", _task-state-names)

#let _status = enumerator(
  "make a target, but don't know when to do and when to archive",
  want: record(
    opened: datetime,
  ),
  "make a plan",
  todo: record(
    opened: datetime,
    scheduled: datetime,
    deadline: datetime,
  ),
  "make a plan, but only know when to archive",
  about: record(
    opened: datetime,
    deadline: datetime,
  ),
  "start a task",
  begin: record(
    opened: datetime,
    started: datetime,
  ),
  "in progress",
  wip: record(
    opened: datetime,
    started: datetime,
    deadline: datetime,
  ),
  "waiting for information",
  waiting: record(
    opened: datetime,
    started: datetime,
    suspended: datetime,
    deadline: datetime,
    reason: str,
  ),
  "everything done",
  done: record(
    opened: datetime,
    started: datetime,
    closed: datetime,
  ),
  "due to some reason, we must give up",
  failed: record(
    opened: datetime,
    started: datetime,
    closed: datetime,
    deadline: datetime,
    reason: str,
  ),
  "due to some reason, it is less necessary",
  deferred: record(
    opened: datetime,
    started: datetime,
    deferred: datetime,
    deadline: datetime,
    reason: str,
  ),
  "due to some reason, it is no need to start",
  cancelled: record(
    opened: datetime,
    closed: datetime,
    reason: str,
  ),
  "due to some reasom, it opened again",
  restart: record(
    opened: datetime,
    reason: str,
  ),
)

#let _occurrence = record(
  index: int,
  transitions: array,
)

#let _kinds = enumerator(
  normal: record(
    status: _status,
    history: array, // array of status
  ),
  repeated: record(
    start: datetime,
    period: duration,
    times: int, // 0 means forever
    freq: int, // days between occurrences
    traces: array, // records with index, status, and history
  ),
  summary: record(
    format: str,
  ),
)

#let _task = record(
  label: label,
  title: content,
  priority: int,
  deps: array, // Labels of prerequisite tasks.
  kind: _kinds,
)

#let _expected = enumerator(
  want: record(
    opened: datetime,
  ),
  todo: record(
    opened: datetime,
    scheduled: datetime,
    deadline: datetime,
  ),
  about: record(
    opened: datetime,
    deadline: datetime,
  ),
  begin: record(
    started: datetime,
  ),
  wip: record(
    started: datetime,
  ),
  waiting: record(
    suspended: datetime,
    reason: str,
  ),
  done: record(
    closed: datetime,
  ),
  failed: record(
    closed: datetime,
    reason: str,
  ),
  deferred: record(
    deadline: datetime,
    deferred: datetime,
    reason: str,
  ),
  cancelled: record(
    closed: datetime,
    reason: str,
  ),
  restart: record(
    opened: datetime,
    reason: str,
  ),
  repeated: record(
    start: datetime,
    period: duration,
    times: int,
    freq: int,
  ),
  summary: record(
    format: str,
  ),
)

// Helpers describe only the fields supplied at this transition.
#let want(opened) = (_expected.want)(opened: opened)
#let todo(opened, scheduled, deadline) = (_expected.todo)(opened: opened, scheduled: scheduled, deadline: deadline)
#let about(opened, deadline) = (_expected.about)(opened: opened, deadline: deadline)
#let begin(started) = (_expected.begin)(started: started)
#let wip(started) = (_expected.wip)(started: started)
#let waiting(suspended, reason) = (_expected.waiting)(suspended: suspended, reason: reason)
#let done(closed) = (_expected.done)(closed: closed)
#let failed(closed, reason) = (_expected.failed)(closed: closed, reason: reason)
#let deferred(deadline, deferred, reason) = (_expected.deferred)(deadline: deadline, deferred: deferred, reason: reason)
#let cancelled(closed, reason) = (_expected.cancelled)(closed: closed, reason: reason)
#let restart(opened, reason) = (_expected.restart)(opened: opened, reason: reason)
#let repeated(start, period, times, freq) = (_expected.repeated)(start: start, period: period, times: times, freq: freq)
#let summary(format) = (_expected.summary)(format: format)

#let occurrence(index, ..transitions) = {
  assert(transitions.named().len() == 0, message: "occurrence expects positional state declarations")
  (_occurrence.new)(index: index, transitions: transitions.pos())
}

#let _transition-at(state) = {
  let data = state.payload
  stamp(if state.variant in ("todo", "restart", "want", "about") { data.opened }
    else if state.variant in ("wip", "begin") { data.started }
    else if state.variant == "waiting" { data.suspended }
    else if state.variant == "deferred" { data.deferred }
    else { data.closed })
}

#let _lifecycle(label, declarations) = {
  let history = ()
  let at = none
  for expected in declarations {
    assert(_match(_expected, expected), message: "task expects declarations from its state helpers")
    assert(expected.variant in _status._variants, message: "expected a lifecycle state declaration")
    let provided = (expected.payload.fields)()
    let previous = if history.len() == 0 { (:) } else { (history.last().payload.fields)() }
    let fields = (:)
    for name in _status._variants.at(expected.variant)._fields.keys() {
      assert(
        name in provided or name in previous,
        message: "discontinuous transition to " + expected.variant + ": missing " + name,
      )
      fields.insert(name, if name in provided { provided.at(name) } else { previous.at(name) })
    }
    let state = (_status.new)(expected.variant, ..fields)
    let next = _transition-at(state)
    assert(next >= if at == none { stamp(state.payload.opened) } else { at },
      message: "task history must be chronological: " + repr(label))
    at = next
    history.push(state)
  }
  let current = history.pop()
  (status: current, history: history)
}

#let mktask(label, priority: 0, supplied, ..status, deps: auto, title) = {
  let deps = if deps == auto { () } else { deps }
  assert(_match(array, deps), message: "task deps must be an array of labels or auto")
  for dependency in deps {
    assert(_match(std.label, dependency), message: "task dependencies must be labels")
  }
  assert(status.named().len() == 0, message: "task expects positional state declarations")
  assert(_match(_expected, supplied), message: "task expects a declaration from its state helpers")
  let declarations = status.pos()
  let kind = if supplied.variant == "repeated" {
    let rule = supplied.payload
    assert(rule.freq > 0 and rule.times >= 0, message: "repeat freq must be positive and times nonnegative")
    let start = stamp(rule.start)
    let traces = ()
    let indices = (:)
    for item in declarations {
      assert(_match(_occurrence, item), message: "repeated tasks expect occurrence declarations")
      let index = item.index
      assert(index >= 0 and (rule.times == 0 or index < rule.times), message: "occurrence index out of range")
      let key = str(index)
      assert(key not in indices, message: "duplicate occurrence index: " + key)
      indices.insert(key, true)
      let at = start + index * duration(days: rule.freq)
      let initial = todo(at, at, at + rule.period)
      traces.push((index: index) + _lifecycle(label, (initial,) + item.transitions))
    }
    (_kinds.repeated)(..(rule.fields)(), traces: traces)
  } else if supplied.variant == "summary" {
    assert(declarations.len() == 0, message: "summary tasks accept only one declaration")
    (_kinds.summary)(format: supplied.payload.format)
  } else {
    (_kinds.normal)(.._lifecycle(label, (supplied,) + declarations))
  }
  let value = (_task.new)(label: label, title: title, priority: priority, deps: deps, kind: kind)
  [#metadata(value)<tysty-todos>]
}

#let todos() = query(<tysty-todos>).map(item => item.value + (loc: item.location()))
#let todoref(label) = todos().filter(item => item.label == label)
