#import "util.typ": _match
#import "record.typ": record
#import "todo.typ": todos as _todos, _transition-at, todo-labels
#import "time.typ": _range, month, occurrences, overlaps, scale, stamp

#let _entry = record(
  label: label,
  interval: _range,
)

#let _select(labels) = {
  assert(_match(array, labels), message: "todos must be an array of task labels")
  let available = _todos()
  labels
    .dedup()
    .map(id => {
      assert(_match(label, id), message: "todos must contain labels")
      let matches = available.filter(task => task.label == id)
      assert(matches.len() == 1, message: "expected exactly one task for " + repr(id))
      matches.first()
    })
}

#let _repeat-intervals(rule, window) = {
  let zero = duration(seconds: 0)
  assert(rule.period >= zero, message: "repeat period must be nonnegative")
  let starts = (_range.new)(start: window.start - rule.period, end: window.end)
  occurrences(rule.start, rule.freq, rule.times, starts)
    .map(o => (index: o.index, start: o.at, end: o.at + rule.period))
    .filter(o => o.start == o.end or o.end > window.start)
}

#let _point(state) = {
  let data = state.payload
  if state.variant in ("want", "restart") { data.opened }
  else if state.variant == "about" { data.deadline }
  else if state.variant == "begin" { data.started }
  else if state.variant == "todo" and stamp(data.scheduled) == stamp(data.deadline) { data.scheduled }
}

#let _entries(tasks, window) = {
  let entries = ()
  for task in tasks {
    let kind = task.kind
    if kind.variant == "summary" { continue }
    if kind.variant == "repeated" {
      let rule = kind.payload
      for occurrence in _repeat-intervals(rule, window) {
        entries.push((_entry.new)(label: task.label, interval: (_range.new)(
          start: occurrence.start,
          end: occurrence.end,
        )))
      }
    } else {
      let state = kind.payload.status
      let data = state.payload
      let point = _point(state)
      let start = if point != none { point }
        else if state.variant == "todo" { data.scheduled } else { data.started }
      let end = if point != none { point } else { data.deadline }
      let interval = (_range.new)(start: stamp(start), end: stamp(end))
      assert(interval.end >= interval.start, message: "task interval ends before it starts: " + repr(task.label))
      if overlaps(interval, window) {
        entries.push((_entry.new)(label: task.label, interval: interval))
      }
    }
  }
  entries.sorted(key: entry => entry.interval.start)
}

#let _calendar-weeks(m, tasks, week-start) = {
  assert(type(week-start) == int and week-start >= 1 and week-start <= 7,
    message: "calendar week-start must be an integer from 1 to 7")
  let day(t) = stamp(datetime(year: t.year(), month: t.month(), day: t.day()))
  let selected = month(m)
  let start = selected.start - duration(days: calc.rem(selected.start.weekday() - week-start + 7, 7))
  let end = selected.end + duration(days: calc.rem(week-start - selected.end.weekday() + 7, 7))
  let active = tasks.filter(task => task.kind.variant != "normal" or
    not (task.kind.payload.status.variant in ("done", "failed", "cancelled")))
  let entries = _entries(active, (_range.new)(start: start, end: end))
  let weeks = ()
  for index in range(int((end - start).days() / 7)) {
    let first = start + duration(days: index * 7)
    let last = first + duration(days: 6)
    let lanes = ()
    for entry in entries {
      let task = active.find(task => task.label == entry.label)
      let a = day(entry.interval.start)
      let timed-repeat = task.kind.variant == "repeated" and entry.interval.end > entry.interval.start
      let b = day(if timed-repeat { entry.interval.end - duration(seconds: 1) } else { entry.interval.end })
      if b < first or a > last { continue }
      let left = int((calc.max(a, first) - first).days())
      let right = int((calc.min(b, last) - first).days())
      let segment = (task: task, left: left, right: right,
        before: a < first, after: b > last, point: a == b and not timed-repeat)
      let lane = lanes.position(items => items.last().right < left)
      if lane == none { lanes.push((segment,)) } else { lanes.at(lane).push(segment) }
    }
    weeks.push((start: first, lanes: lanes))
  }
  weeks
}

// Deferred changes the deadline while retaining the preceding execution mode.
#let _timeline-history(task, today) = {
  let today = stamp(today)
  let states = task.kind.payload.history + (task.kind.payload.status,)
  let segments = ()
  let mode = "todo"
  let at = stamp(states.first().payload.opened)
  let opened = at
  let first-wip = none
  let deadline = none
  for state in states {
    let data = state.payload
    let next = _transition-at(state)
    if next > at { segments.push((start: at, end: next, mode: mode, projected: false)) }
    if state.variant != "deferred" { mode = state.variant }
    if state.variant in ("wip", "begin") and first-wip == none { first-wip = next }
    if "deadline" in (data.fields)() { deadline = stamp(data.deadline) }
    at = next
  }
  let terminal = mode in ("done", "failed", "cancelled")
  let point = _point(states.last())
  if point != none {
    let point = stamp(point)
    return (segments: (), start: point, end: point, deadline: none, duration: none)
  }
  let start = if terminal or first-wip == none { opened } else { first-wip }
  let end = if terminal { at } else { calc.max(at, today, deadline) }
  if end > at { segments.push((start: at, end: end, mode: mode, projected: true)) }
  (segments: if first-wip == none and not terminal { () } else { segments },
    start: start, end: end, deadline: deadline,
    duration: if terminal { at - opened }
      else if first-wip != none { deadline - first-wip } else { none })
}

#let _timeline-bars(history, window, today) = {
  let bars = ()
  for segment in history.segments {
    if segment.mode in ("done", "failed", "cancelled", "restart") { continue }
    let start = calc.max(segment.start, history.start, window.start)
    let end = calc.min(segment.end, window.end)
    if end <= start { continue }
    let cuts = if start < today and today < end { (start, today, end) } else { (start, end) }
    for i in range(cuts.len() - 1) {
      bars.push((
        start: cuts.at(i),
        end: cuts.at(i + 1),
        light: segment.mode == "todo" or (segment.projected and cuts.at(i) >= today),
        waiting: segment.mode == "waiting",
      ))
    }
  }
  bars
}

#let _timeline-data(from, to, tasks) = {
  let window = (_range.new)(start: stamp(from), end: stamp(to))
  assert(window.end > window.start, message: "timeline to must be later than from")
  let today = stamp(datetime.today())
  let axis = scale(window)
  let label-ticks = if axis.ticks.len() > 10 {
    let last = axis.ticks.len() - 1
    range(8).map(i => axis.ticks.at(int(calc.round(i * last / 7))))
  } else { axis.ticks }
  let rows = ()
  for task in tasks {
    if task.kind.variant == "summary" { continue }
    if task.kind.variant == "repeated" {
      let rule = task.kind.payload
      let intervals = _repeat-intervals(rule, window)
      let points = intervals.filter(o => o.start == o.end).map(o => o.start)
      let bars = intervals.filter(o => o.start < o.end).map(o => (
        start: calc.max(o.start, window.start), end: calc.min(o.end, window.end),
        light: false, waiting: false,
      ))
      if intervals.len() > 0 {
        rows.push((task: task, points: points, bars: bars, history: none,
          duration: rule.period))
      }
    } else {
      let history = _timeline-history(task, today)
      if overlaps((_range.new)(start: history.start, end: history.end), window) {
        rows.push((task: task, points: (), bars: _timeline-bars(history, window, today),
          history: history, duration: history.duration))
      }
    }
  }
  (window: window, today: today, axis: axis, label-ticks: label-ticks, rows: rows)
}

// Current-state events; date selects the view, not a historical snapshot.
#let _agenda-data(date, tasks) = {
  let day(value) = datetime(year: value.year(), month: value.month(), day: value.day())
  let today = day(date)
  let tomorrow = today + duration(days: 1)
  let overdue = ()
  let daily = ((), ())
  let add(daily, task, state, at, deadline: false, end: none) = {
    let index = if day(at) == today { 0 } else if day(at) == tomorrow { 1 } else { return daily }
    daily.at(index).push((task: task, state: state, at: at, deadline: deadline, end: end))
    daily
  }
  for task in tasks {
    if task.kind.variant == "summary" { continue }
    if task.kind.variant == "repeated" {
      let rule = task.kind.payload
      let window = (_range.new)(start: stamp(today), end: stamp(tomorrow + duration(days: 1)))
      for o in _repeat-intervals(rule, window) {
        let trace = rule.traces.find(trace => trace.index == o.index)
        let state = if trace == none { "repeated" } else { trace.status.variant }
        if o.start == o.end {
          let at = if rule.start.hour() == none { day(o.start) } else { o.start }
          daily = add(daily, task, state, at)
        } else {
          for date in (today, tomorrow) {
            let start = calc.max(o.start, stamp(date))
            let end = calc.min(o.end, stamp(date + duration(days: 1)))
            if start < end { daily = add(daily, task, state, start, end: end) }
          }
        }
      }
      continue
    }
    let status = task.kind.payload.status
    let state = status.variant
    let data = status.payload
    let terminal = state in ("done", "failed", "cancelled")
    let point = _point(status)
    let at = if point != none { point }
      else if state == "todo" { data.scheduled }
      else if terminal { data.closed }
      else if state == "waiting" { data.suspended }
      else if state == "deferred" { data.deferred }
      else { data.started }
    daily = add(daily, task, state, at)
    if not terminal and "deadline" in (data.fields)() {
      if day(data.deadline) < today {
        overdue.push((task: task, state: state, at: data.deadline,
          days: (today - day(data.deadline)).days()))
      } else if point == none { daily = add(daily, task, state, data.deadline, deadline: true) }
    }
  }
  (overdue: overdue.sorted(key: row => stamp(row.at)),
    daily: daily.map(rows => rows.sorted(key: row => (
      if row.deadline { 2 } else if row.at.hour() == none { 1 } else { 0 }, stamp(row.at),
    ))))
}

#let _calendar-headings(m, start, header, month, title) = {
  assert(header == auto or (type(header) == array and header.len() == 7),
    message: "calendar header must contain seven labels in Monday–Sunday order")
  assert(month == auto or (type(month) == array and month.len() == 12),
    message: "calendar month must contain twelve labels in January–December order")
  assert(title == auto or type(title) == function, message: "calendar title must be a function or auto")
  let title = if title != auto { title(m) }
    else if month == auto { m.display("[month repr:long] [year]") }
    else { [#month.at(m.month() - 1) #m.display("[year]")] }
  let weekdays = range(7).map(i => {
    let date = start + duration(days: i)
    if header == auto { upper(date.display("[weekday repr:short]")) }
    else { header.at(date.weekday() - 1) }
  })
  (title, weekdays)
}

#let _week-dates(start, month) = range(7).map(i => {
  let at = start + duration(days: i)
  (label: at.display("[day padding:zero]"), in-month: at.month() == month)
})

#let _agenda-labels = (
  agenda: [AGENDA],
  overdue: [OVERDUE],
  today: [TODAY],
  tomorrow: [TOMORROW],
  empty: [No tasks],
  deadline: "Deadline",
  all-day: "All day",
  end-of-day: "24:00",
  task-count: count => str(count) + if count == 1 { " task" } else { " tasks" },
  elapsed: days => "+" + str(days) + "d",
)

#let _agenda-date(at, part, formatter) = {
  if formatter != auto { return formatter(at) }
  let formats = (
    agenda: "[month repr:long] [day padding:none], [year]",
    daily: "[weekday repr:long], [month repr:long] [day padding:none]",
    overdue: "[month repr:short] [day padding:none]",
  )
  at.display(formats.at(part))
}

#let _agenda-cells(items, overdue, names, labels, date-formatter) = {
  let names = (todo-labels.final)() + names
  let clock(at) = at.display("[hour repr:24 padding:zero]:[minute padding:zero]")
  items.map(row => (
    if overdue { _agenda-date(row.at, "overdue", date-formatter) }
    else if row.deadline { labels.deadline }
    else if row.at.hour() == none { labels.all-day }
    else if row.end != none {
      [#clock(row.at)–#if row.at.day() != row.end.day() { labels.end-of-day } else { clock(row.end) }]
    } else { clock(row.at) },
    strong(names.at(row.state)),
    row.task,
    if overdue { (labels.elapsed)(row.days) } else { "" },
  ))
}

#let _timeline-names = (task: "Task", today: "Today", duration: "Duration")

#let _timeline-duration-label(row, formatter) = {
  let elapsed = row.duration
  if formatter != auto { return formatter(elapsed) }
  if elapsed == none { return "–" }
  let (value, unit) = if row.task.kind.variant != "repeated" or elapsed.days() >= 1 {
    (elapsed.days(), "d")
  } else if elapsed.hours() >= 1 { (elapsed.hours(), "h") }
  else if elapsed.minutes() >= 1 { (elapsed.minutes(), "min") }
  else { (elapsed.seconds(), "s") }
  str(calc.round(value, digits: 2)) + unit
}

#let _timeline-title(from, to) = {
  let format = "[month repr:long] [year]"
  let title = from.display(format)
  if from.year() == to.year() and from.month() == to.month() { title }
  else { title + " – " + to.display(format) }
}
