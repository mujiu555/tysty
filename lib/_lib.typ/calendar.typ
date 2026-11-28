#import "record.typ": record
#import "todo.typ": todos as _todos
#import "enum.typ": enumerator

// Half-open selection interval [start, end).
#let _range = record(
  start: datetime,
  end: datetime,
)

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

// Normalize date-only values and full datetimes to a shared time basis.
#let _stamp(value) = {
  assert(type(value) == datetime and value.year() != none, message: "calendar dates require a year, month and day")
  datetime(
    year: value.year(),
    month: value.month(),
    day: value.day(),
    hour: if value.hour() == none { 0 } else { value.hour() },
    minute: if value.minute() == none { 0 } else { value.minute() },
    second: if value.second() == none { 0 } else { value.second() },
  )
}

#let _select(labels) = {
  assert(type(labels) == array, message: "todos must be an array of task labels")
  let available = _todos()
  labels
    .dedup()
    .map(id => {
      assert(type(id) == label, message: "todos must contain labels")
      let matches = available.filter(task => task.label == id)
      assert(matches.len() == 1, message: "expected exactly one task for " + repr(id))
      matches.first()
    })
}

#let _overlaps(interval, window) = {
  if interval.start == interval.end {
    interval.start >= window.start and interval.start < window.end
  } else {
    interval.start < window.end and interval.end >= window.start
  }
}

#let _entries(tasks, window) = {
  let entries = ()
  for task in tasks {
    let kind = task.kind
    if kind.variant == "summary" { continue }
    if kind.variant == "repeated" {
      let rule = kind.payload
      assert(rule.freq > 0 and rule.times >= 0, message: "repeat freq must be positive and times nonnegative")
      let start = _stamp(rule.start)
      let step = duration(days: rule.freq)
      let first = calc.max(0, calc.ceil((window.start - start) / step))
      let stop = calc.max(first, calc.ceil((window.end - start) / step))
      if rule.times != 0 { stop = calc.min(stop, rule.times) }
      for index in range(first, calc.max(first, stop)) {
        let at = start + index * step
        entries.push((_entry.repeated)(label: task.label, index: index, interval: (_range.new)(start: at, end: at)))
      }
    } else {
      let state = kind.payload.status
      let data = state.payload
      let start = if state.variant in ("done", "failed", "cancelled") { data.closed } else if (
        state.variant == "restart"
      ) { data.opened } else if state.variant == "todo" { data.scheduled } else { data.started }
      let end = if state.variant in ("done", "failed", "cancelled", "restart") { start } else { data.deadline }
      let interval = (_range.new)(start: _stamp(start), end: _stamp(end))
      assert(interval.end >= interval.start, message: "task interval ends before it starts: " + repr(task.label))
      if _overlaps(interval, window) {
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
  assert(type(week-start) == int and week-start >= 1 and week-start <= 7, message: "week-start must be 1..7")
  let month = _stamp(month)
  let start = datetime(year: month.year(), month: month.month(), day: 1, hour: 0, minute: 0, second: 0)
  let end = if month.month() == 12 {
    datetime(year: month.year() + 1, month: 1, day: 1, hour: 0, minute: 0, second: 0)
  } else {
    datetime(year: month.year(), month: month.month() + 1, day: 1, hour: 0, minute: 0, second: 0)
  }
  let tasks = _select(todos)
  let entries = _entries(tasks, (_range.new)(start: start, end: end))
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
      let window = (_range.new)(start: at, end: at + duration(days: 1))
      let items = entries.filter(entry => _overlaps(entry.payload.interval, window))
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
  let window = (_range.new)(start: _stamp(from), end: _stamp(to))
  assert(window.end > window.start, message: "timeline to must be later than from")
  let tasks = _select(todos)
  let entries = _entries(tasks, window)
  let length = window.end - window.start
  let hours = length.hours()
  // Windows under two days use a fixed 24-column grid that fills the width,
  // so a 12h window splits each hour in two and an 8h window in three.
  // Longer windows fall back to one column per day.
  let ncols = if hours < 48 { 24 } else { int(calc.ceil(hours / 24)) }
  let step = length / ncols
  // Daily headers are thinned so they stay readable; sub-day ticks all show.
  let stride = if hours < 48 { 1 } else { calc.max(1, int(calc.ceil(ncols / 12))) }
  // 刻度竖线的横坐标(比例 0..1), 含两端共 ncols+1 条, 贯穿整个时间轴。
  let ticks = range(ncols + 1).map(i => i / ncols)
  let tick-stroke = 0.2pt + luma(210)

  // 起止时间直接标在时间轴两端的刻度线上。
  let time-fmt = if window.start.day() == window.end.day() {
    "[hour repr:24]:[minute padding:zero]"
  } else {
    "[month padding:zero]-[day padding:zero] [hour repr:24]:[minute padding:zero]"
  }
  let start-label = text(size: 8pt, window.start.display(time-fmt))
  let end-label = text(size: 8pt, window.end.display(time-fmt))

  // 中间刻度标签: 整点(或天数档的日期)标在对应线上。
  // 跳过最左一格(由 start 标签占据)。
  let tick-labels = ()
  for i in range(ncols) {
    if i == 0 { continue }
    let at = window.start + i * step
    let visible = if hours < 48 {
      at.minute() == 0 and at.second() == 0
    } else {
      calc.rem(i, stride) == 0
    }
    if visible {
      let fmt = if hours < 48 { "[hour repr:24]" } else { "[day padding:zero]" }
      tick-labels.push((pos: i / ncols, label: text(size: 8pt, at.display(fmt))))
    }
  }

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
