#import "util.typ": _match
#import "record.typ": record
#import "todo.typ": todos as _todos
#import "enum.typ": enumerator
#import "time.typ": month, occurrences, overlaps, range, scale, stamp

#let _entry = enumerator(
  normal: record(
    label: label,
    interval: range,
  ),
  repeated: record(
    label: label,
    interval: range,
    index: int, // Zero-based occurrence index.
  ),
)

#let _view = enumerator(
  calendar: record(
    month: datetime,
    week-start: int, // 1 = Monday, ..., 7 = Sunday.
  ),
  timeline: range,
)

#let _request = record(
  todos: array, // Explicit selection: array<label>.
  view: _view,
  as-of: datetime,
)

#let _data = record(
  request: _request,
  range: range,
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
        entries.push((_entry.repeated)(label: task.label, index: occurrence.index, interval: (range.new)(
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
      let interval = (range.new)(start: stamp(start), end: stamp(end))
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

// Only explicitly selected tasks appear. Headers start on week-start (1..7).
#let mkcalendar(month: datetime.today(), todos: (), week-start: 1) = context {
  assert(_match(int, week-start) and week-start >= 1 and week-start <= 7, message: "week-start must be 1..7")
  let month = month(month)
  let start = month.start
  let end = month.end
  let tasks = _select(todos)
  let entries = _entries(tasks, (range.new)(start: start, end: end))
  let offset = calc.rem(start.weekday() - week-start + 7, 7)
  let days = int((end - start).days())
  let weekdays = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
  let cells = range(7).map(i => strong(weekdays.at(calc.rem(week-start - 1 + i, 7))))
  for slot in range(int(calc.ceil((offset + days) / 7)) * 7) {
    let day = slot - offset
    if day < 0 or day >= days {
      cells.push([])
    } else {
      let at = start + duration(days: day)
      let window = (range.new)(start: at, end: at + duration(days: 1))
      let items = entries.filter(entry => overlaps(entry.payload.interval, window))
      let lines = items.map(entry => {
        let task = tasks.find(task => task.label == entry.payload.label)
        let interval = entry.payload.interval
        let marker = if interval.start == interval.end { "•" } else { "─" }
        [#marker #_caption(task)]
      })
      cells.push(block(width: 100%, above: 0pt, below: 0pt)[
        #strong(str(day + 1))
        #if lines.len() > 0 { linebreak() + text(size: 8pt, lines.join(linebreak())) }
      ])
    }
  }
  block(width: 100%)[
    #strong(start.display("[year]-[month padding:zero]"))
    #v(0.5em)
    #std.table(
      columns: (1fr,) * 7, align: left + top, inset: 5pt,
      stroke: 0.35pt + luma(180), ..cells
    )
  ]
}

// One row per visible occurrence; horizontal position preserves time of day.
// Windows under two days use a fixed 24-column grid that fills the width;
// longer windows fall back to one column per day. from inclusive, to exclusive.
#let mktimeline(from, to, todos: (), label-width: 12em) = context {
  let window = (range.new)(start: stamp(from), end: stamp(to))
  assert(window.end > window.start, message: "timeline to must be later than from")
  let tasks = _select(todos)
  let entries = _entries(tasks, window)
  let length = window.end - window.start
  let scale = scale(window)
  let ticks = scale.ticks
  let tick-stroke = 0.2pt + luma(210)
  let start-label = text(size: 8pt, window.start.display(scale.format))
  let end-label = text(size: 8pt, window.end.display(scale.format))
  let tick-labels = scale.labels.map(tick => (pos: tick.pos, label: text(size: 8pt, tick.label)))

  let label-h = measure(start-label).height
  let em = measure(block(width: 1pt, height: 1em)).height
  let header-height = label-h + 0.6 * em

  // 顶部刻度行: 时间标签标在线顶, 竖线从标签下方露出并贯穿。
  let header = block(width: 100%, height: header-height, above: 0pt, below: 0pt)[
    #for pos in ticks {
      place(left + top, dx: pos * 100%, dy: label-h, line(
        start: (0pt, 0pt),
        end: (0pt, header-height - label-h),
        stroke: tick-stroke,
      ))
    }
    #place(left + top, dx: 0pt, dy: 0pt, start-label)
    #place(left + top, dx: 100% - measure(end-label).width, dy: 0pt, end-label)
    #for (pos, label) in tick-labels {
      place(left + top, dx: pos * 100% - measure(label).width / 2, dy: 0pt, label)
    }
  ]

  let rows = ([Task], header)
  let points = entries
    .filter(entry => entry.payload.interval.start == entry.payload.interval.end)
    .map(entry => (entry.payload.interval.start - window.start) / length)
    .dedup()
  for entry in entries {
    let task = tasks.find(task => task.label == entry.payload.label)
    let interval = entry.payload.interval
    let start = calc.max(interval.start, window.start)
    let end = calc.min(interval.end, window.end)
    let offset = (start - window.start) / length
    let width = (end - start) / length
    let caption = text(size: 9pt, _caption(task))
    let row-height = calc.max(
      measure(block(width: 1pt, height: 1.8em)).height,
      measure(block(width: label-width - 8pt, caption)).height + 8pt,
    )
    rows.push(block(width: 100%, height: row-height, above: 0pt, below: 0pt)[
      #align(left + horizon, pad(x: 4pt, caption))
    ])
    rows.push(block(width: 100%, height: row-height, above: 0pt, below: 0pt)[
      // 贯穿的刻度竖线
      #for pos in ticks {
        place(left + top, dx: pos * 100%, line(
          start: (0pt, 0pt),
          end: (0pt, row-height),
          stroke: tick-stroke,
        ))
      }
      #if interval.start != interval.end {
        place(left + top, dx: offset * 100%, block(
          width: width * 100%,
          height: row-height,
          fill: luma(160),
          above: 0pt,
          below: 0pt,
        ))
      }
      #for point in points {
        place(left + top, dx: point * 100%, line(start: (0pt, 0pt), end: (0pt, row-height), stroke: (
          paint: luma(60),
          thickness: 0.8pt,
          dash: "dashed",
        )))
      }
    ])
  }
  block(width: 100%)[
    #std.table(
      columns: (label-width, 1fr),
      inset: 0pt,
      align: left + horizon,
      // 三线表: 顶部/底部粗线, 表头下细线, 无列间横线。
      stroke: (top: 0.08em, bottom: 0.08em, x: none, y: none),
      std.table.hline(y: 1, stroke: 0.05em),
      ..rows,
    )
  ]
}
