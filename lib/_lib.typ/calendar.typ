#import "util.typ": _match
#import "record.typ": record
#import "todo.typ": todos as _todos
#import "enum.typ": enumerator
#import "time.typ": _range, month, occurrences, overlaps, scale, stamp

#let _entry = enumerator(
  normal: record(
    label: label,
    interval: _range,
  ),
  repeated: record(
    label: label,
    interval: _range,
    index: int, // Zero-based occurrence index.
  ),
)

#let _view = enumerator(
  calendar: record(
    month: datetime,
    week-start: int, // 1 = Monday, ..., 7 = Sunday.
  ),
  timeline: _range,
)

#let _request = record(
  todos: array, // Explicit selection: array<label>.
  view: _view,
  as-of: datetime,
)

#let _data = record(
  request: _request,
  range: _range,
  entries: array, // array<_entry>, in chronological order.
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

#let _entries(tasks, window) = {
  let entries = ()
  for task in tasks {
    let kind = task.kind
    if kind.variant == "summary" { continue }
    if kind.variant == "repeated" {
      let rule = kind.payload
      for occurrence in occurrences(rule.start, rule.freq, rule.times, window) {
        let at = occurrence.at
        entries.push((_entry.repeated)(label: task.label, index: occurrence.index, interval: (_range.new)(
          start: at,
          end: at,
        )))
      }
    } else {
      let state = kind.payload.status
      let data = state.payload
      let start = if state.variant in ("done", "failed", "cancelled") { data.closed } else if (
        state.variant == "restart"
      ) { data.opened } else if state.variant == "todo" { data.scheduled } else { data.started }
      let end = if state.variant in ("done", "failed", "cancelled", "restart") { start } else { data.deadline }
      let interval = (_range.new)(start: stamp(start), end: stamp(end))
      assert(interval.end >= interval.start, message: "task interval ends before it starts: " + repr(task.label))
      if overlaps(interval, window) {
        entries.push((_entry.normal)(label: task.label, interval: interval))
      }
    }
  }
  entries.sorted(key: entry => entry.payload.interval.start)
}

#let _caption(task) = {
  let state = if task.kind.variant == "normal" { task.kind.payload.status.variant } else { "repeated" }
  link(task.loc, [#upper(state) #task.title])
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
      let data = entry.payload
      let a = day(data.interval.start)
      let b = day(data.interval.end)
      if b < first or a > last { continue }
      let left = int((calc.max(a, first) - first).days())
      let right = int((calc.min(b, last) - first).days())
      let task = active.find(task => task.label == data.label)
      let segment = (task: task, left: left, right: right,
        before: a < first, after: b > last, point: a == b)
      let lane = lanes.position(items => items.last().right < left)
      if lane == none { lanes.push((segment,)) } else { lanes.at(lane).push(segment) }
    }
    weeks.push((start: first, lanes: lanes))
  }
  weeks
}

#let mkcalendar(m: datetime.today(), todos: (), week-start: 1) = context {
  let weeks = _calendar-weeks(m, _select(todos), week-start)
  let web = target() != "paged"
  let ink = rgb("426b8a")
  let weekdays = range(7).map(i => upper((weeks.first().start + duration(days: i)).display("[weekday repr:short]")))
  let caption(segment) = link(segment.task.loc)[
    #if segment.before { [← ] }#segment.task.title#if segment.after { [ →] }
  ]
  let title = m.display("[month repr:long] [year]")
  if web {
    html.elem("div", attrs: (style: "font-weight:bold;text-align:center;padding:1em;"), title)
    html.elem("div", attrs: (style: "display:grid;grid-template-columns:repeat(7,minmax(0,1fr));text-align:center;"))[
      #for name in weekdays { html.elem("div", name) }
    ]
  } else {
    align(center, strong(title))
    grid(columns: (1fr,) * 7, ..weekdays.map(name => align(center, name)))
  }
  for week in weeks {
    let dates = range(7).map(i => {
      let at = week.start + duration(days: i)
      let label = at.display("[day padding:zero]")
      if at.month() == m.month() { label } else { text(fill: gray, label) }
    })
    if web {
      html.elem("div", attrs: (style: "display:grid;grid-template-columns:repeat(7,minmax(0,1fr));border:1px solid #aaa;gap:.3em 0;padding-bottom:.4em;"))[
        #for date in dates { html.elem("div", attrs: (style: "padding:.3em;border-right:1px solid #ddd;"), date) }
        #for (i, lane) in week.lanes.enumerate() {
          for segment in lane {
            html.elem("div", attrs: (style: "grid-row:" + str(i + 2) + ";grid-column:"
              + str(segment.left + 1) + " / span " + str(segment.right - segment.left + 1)
              + ";margin:0 .2em;padding:.3em;overflow-wrap:anywhere;"
              + if segment.point { "" } else { "background:#e5edf2;border-radius:3px;" }), caption(segment))
          }
        }
        #if week.lanes.len() == 0 { html.elem("div", attrs: (style: "grid-column:1 / -1;min-height:2em;"), []) }
      ]
    } else {
      let cells = dates
      for lane in week.lanes {
        let column = 0
        for segment in lane {
          while column < segment.left { cells.push([]); column += 1 }
          cells.push(table.cell(colspan: segment.right - segment.left + 1)[
            #block(width: 100%, inset: 0.3em, radius: 2pt,
              fill: if segment.point { none } else { ink.lighten(88%) }, caption(segment))
          ])
          column = segment.right + 1
        }
        while column < 7 { cells.push([]); column += 1 }
      }
      if week.lanes.len() == 0 { cells += ([],) * 7 }
      block(breakable: false, above: 0pt, below: 0pt)[
        #table(columns: (1fr,) * 7, stroke: (x: 0.4pt + luma(75%), y: none),
          inset: 0.3em, table.hline(stroke: 0.4pt + luma(75%)), ..cells,
          table.hline(stroke: 0.4pt + luma(75%)))
      ]
    }
  }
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
    let next = stamp(if state.variant in ("todo", "restart") { data.opened }
      else if state.variant == "wip" { data.started }
      else if state.variant == "waiting" { data.suspended }
      else if state.variant == "deferred" { data.deferred }
      else { data.closed })
    assert(next >= at, message: "task history must be chronological: " + repr(task.label))
    if next > at { segments.push((start: at, end: next, mode: mode, projected: false)) }
    if state.variant != "deferred" { mode = state.variant }
    if state.variant == "wip" and first-wip == none { first-wip = next }
    if "deadline" in (data.fields)() { deadline = stamp(data.deadline) }
    at = next
  }
  let terminal = mode in ("done", "failed", "cancelled")
  let start = if terminal or first-wip == none { opened } else { first-wip }
  let end = if terminal { at } else { calc.max(at, today, deadline) }
  if end > at { segments.push((start: at, end: end, mode: mode, projected: true)) }
  (segments: if first-wip == none and not terminal { () } else { segments },
    start: start, end: end, deadline: deadline,
    days: if terminal { (at - opened).days() }
      else if first-wip != none { (deadline - first-wip).days() } else { none })
}

#let mktimeline(from, to, todos: (), label-width: 12em) = context {
  assert(type(label-width) == length, message: "label-width must be a length")
  let window = (_range.new)(start: stamp(from), end: stamp(to))
  assert(window.end > window.start, message: "timeline to must be later than from")
  let today = stamp(datetime.today())
  let axis = scale(window)
  let rows = ()
  for task in _select(todos) {
    if task.kind.variant == "summary" { continue }
    if task.kind.variant == "repeated" {
      let rule = task.kind.payload
      let points = occurrences(rule.start, rule.freq, rule.times, window).map(o => o.at)
      if points.len() > 0 { rows.push((task: task, points: points, history: none)) }
    } else {
      let history = _timeline-history(task, today)
      if overlaps((_range.new)(start: history.start, end: history.end), window) {
        rows.push((task: task, points: (), history: history))
      }
    }
  }
  layout(size => {
    let names = label-width.to-absolute()
    let width = size.width - names - (7em).to-absolute()
    assert(width > 0pt, message: "timeline has no room for the time axis")
    let x(t) = names + 1em + width * ((t - window.start) / (window.end - window.start))
    let header = 5em
    let row-height = 2em
    let height = header + rows.len() * row-height + 0.5em
    let ink = rgb("426b8a")
    let visible(t) = t >= window.start and t < window.end
    let marker(t, y, color) = {
      if t >= window.start and t <= window.end { place(top + left, dx: x(t), dy: y - 0.35em,
        line(start: (0pt, 0pt), end: (0pt, 0.7em), stroke: color + 0.8pt)) }
    }
    block(width: 100%, height: height, breakable: false)[
      #place(top + left, dx: names + 1em, block(width: width)[
        #align(center, text(weight: "bold", if from.year() == to.year() and from.month() == to.month() {
          from.display("[month repr:long] [year]")
        } else { from.display("[month repr:long] [year]") + " – " + to.display("[month repr:long] [year]") }))
      ])
      #place(top + left, dx: names + 1em, dy: header - 0.5em, line(length: width, stroke: 0.5pt))
      #for pos in axis.ticks {
        let at = window.start + (window.end - window.start) * pos
        place(top + left, dx: x(at) - 2em, dy: header - 1.9em,
          block(width: 4em, align(center, text(size: 8pt, at.display(axis.short-format)))))
        place(top + left, dx: x(at), dy: header - 0.75em,
          line(start: (0pt, 0pt), end: (0pt, 0.5em), stroke: 0.5pt))
      }
      #place(top + right, dy: header - 1.9em, text(size: 8pt, "Duration"))
      #for (i, row) in rows.enumerate() {
        let y = header + i * row-height + row-height / 2
        place(top + left, dy: y - 0.6em, block(width: names, clip: true, height: 1.4em,
          link(row.task.loc, row.task.title)))
        for point in row.points { marker(point, y, ink) }
        if row.history != none {
          let history = row.history
          for segment in history.segments {
            if segment.mode in ("done", "failed", "cancelled", "restart") { continue }
            let a = calc.max(segment.start, history.start, window.start)
            let b = calc.min(segment.end, window.end)
            if b <= a { continue }
            let cuts = if a < today and today < b { (a, today, b) } else { (a, b) }
            for j in range(cuts.len() - 1) {
              let a = cuts.at(j)
              let b = cuts.at(j + 1)
              let color = if (segment.projected and a >= today) or segment.mode == "todo" {
                ink.lighten(65%)
              } else { ink }
              if segment.mode == "waiting" {
                place(top + left, dx: x(a), dy: y, line(length: x(b) - x(a),
                  stroke: (paint: color, thickness: 1.2pt, dash: "dashed")))
              } else {
                place(top + left, dx: x(a), dy: y - 0.22em,
                  rect(width: x(b) - x(a), height: 0.44em, fill: color, stroke: none))
              }
            }
          }
          if history.deadline != none { marker(history.deadline, y, rgb("b47731")) }
          if history.start == history.end { marker(history.end, y, ink) }
          place(top + right, dy: y - 0.6em, text(size: 9pt,
            if history.days == none { "–" } else { str(calc.round(history.days, digits: 2)) + "d" }))
        } else { place(top + right, dy: y - 0.6em, [–]) }
      }
      #if visible(today) {
        place(top + left, dx: x(today) - 2em, dy: 1.5em,
          block(width: 4em, align(center, text(size: 8pt, [Today \ ▾]))))
        place(top + left, dx: x(today), dy: header - 0.5em,
          line(start: (0pt, 0pt), end: (0pt, height - header + 0.5em),
            stroke: (paint: ink, thickness: 0.6pt, dash: "dotted")))
      }
    ]
  })
}

// Current-state events; date selects the view, not a historical snapshot.
#let _agenda-data(date, tasks) = {
  let day(value) = datetime(year: value.year(), month: value.month(), day: value.day())
  let today = day(date)
  let tomorrow = today + duration(days: 1)
  let overdue = ()
  let daily = ((), ())
  let add(daily, task, state, at, deadline: false) = {
    let index = if day(at) == today { 0 } else if day(at) == tomorrow { 1 } else { return daily }
    daily.at(index).push((task: task, state: state, at: at, deadline: deadline))
    daily
  }
  for task in tasks {
    if task.kind.variant == "summary" { continue }
    if task.kind.variant == "repeated" {
      let rule = task.kind.payload
      let window = (_range.new)(start: stamp(today), end: stamp(tomorrow + duration(days: 1)))
      for occurrence in occurrences(rule.start, rule.freq, rule.times, window) {
        let at = if rule.start.hour() == none { day(occurrence.at) } else { occurrence.at }
        daily = add(daily, task, "repeated", at)
      }
      continue
    }
    let state = task.kind.payload.status.variant
    let data = task.kind.payload.status.payload
    let terminal = state in ("done", "failed", "cancelled")
    let at = if state == "todo" { data.scheduled }
      else if state == "restart" { data.opened }
      else if terminal { data.closed }
      else if state == "waiting" { data.suspended }
      else if state == "deferred" { data.deferred }
      else { data.started }
    daily = add(daily, task, state, at)
    if not terminal and state != "restart" {
      if day(data.deadline) < today {
        overdue.push((task: task, state: state, at: data.deadline,
          days: (today - day(data.deadline)).days()))
      } else { daily = add(daily, task, state, data.deadline, deadline: true) }
    }
  }
  (overdue: overdue.sorted(key: row => stamp(row.at)),
    daily: daily.map(rows => rows.sorted(key: row => (
      if row.deadline { 2 } else if row.at.hour() == none { 1 } else { 0 }, stamp(row.at),
    ))))
}

#let mkagenda(date: datetime.today(), todos: ()) = context {
  let data = _agenda-data(date, _select(todos))
  let web = target() != "paged"
  let heading(left, right) = {
    if web {
      html.elem("div", attrs: (style: "display:flex;justify-content:space-between;border-bottom:1px solid;padding:1em 0;"))[
        #html.elem("strong", left)#html.elem("span", right)
      ]
    } else {
      block(width: 100%, above: 1em, below: 0.8em)[
        #grid(columns: (1fr, auto), strong(left), right)
        #v(0.5em)
        #line(length: 100%, stroke: 0.5pt)
      ]
    }
  }
  let rows(items, overdue: false) = {
    if items.len() == 0 { return [No tasks] }
    let cells = items.map(row => (
      if overdue { row.at.display("[month repr:short] [day padding:none]") }
      else if row.deadline { "Deadline" }
      else if row.at.hour() == none { "All day" }
      else { row.at.display("[hour repr:24 padding:zero]:[minute padding:zero]") },
      "[" + upper(row.state) + "]",
      link(row.task.loc, row.task.title),
      if overdue { "+" + str(row.days) + "d" } else { "" },
    ))
    if web {
      html.elem("table", attrs: (style: "width:100%;border-collapse:collapse;"))[
        #for row in cells {
          html.elem("tr")[
            #for (i, cell) in row.enumerate() {
              html.elem("td", attrs: (style: if i == 2 { "padding:.4em;width:100%;" }
                else { "padding:.4em;white-space:nowrap;" }), cell)
            }
          ]
        }
      ]
    } else {
      table(columns: (5em, auto, 1fr, auto), stroke: none,
        inset: (x: 0.5em, y: 0.4em), align: (left, left, left, right), ..cells.flatten())
    }
  }
  heading([AGENDA], date.display("[month repr:long] [day padding:none], [year]"))
  heading([OVERDUE], str(data.overdue.len()) + if data.overdue.len() == 1 { " task" } else { " tasks" })
  rows(data.overdue, overdue: true)
  for (i, name) in ("TODAY", "TOMORROW").enumerate() {
    let at = date + duration(days: i)
    heading(name, at.display("[weekday repr:long], [month repr:long] [day padding:none]"))
    rows(data.daily.at(i))
  }
}

#let mkkanban(todos: ()) = {}

#let mkmatrix(when: datetime.today(), todos: ()) = {}

#let mkdepgraph(todos: ()) = {}
