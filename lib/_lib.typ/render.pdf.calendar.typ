#import "calendar.typ": _select, _calendar-weeks, _calendar-headings, _week-dates, _timeline-data, _timeline-title, _timeline-duration-label, _timeline-names, _agenda-data, _agenda-cells, _agenda-labels, _agenda-date

#let mkcalendar(m: datetime.today(), todos: (), week-start: 1, header: auto, month: auto, title: auto) = context {
  let weeks = _calendar-weeks(m, _select(todos), week-start)
  let (title, weekdays) = _calendar-headings(m, weeks.first().start, header, month, title)
  let ink = rgb("426b8a")
  let caption(segment) = link(segment.task.loc)[
    #if segment.before { [← ] }#segment.task.title#if segment.after { [ →] }
  ]
  align(center, strong(title))
  grid(columns: (1fr,) * 7, ..weekdays.map(name => align(center, [#name])))
  for week in weeks {
    let dates = _week-dates(week.start, m.month())
    let dates = dates.map(date => if date.in-month { date.label } else { text(fill: gray, date.label) })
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

#let mktimeline(from, to, todos: (), label-width: 12em, names: (:), title: auto, duration-label: auto) = context {
  assert(type(label-width) == length, message: "label-width must be a length")
  let names = _timeline-names + names
  let title = if title == auto { _timeline-title } else { title }
  let (window, today, axis, label-ticks, rows) = _timeline-data(from, to, _select(todos))
  layout(size => {
    let label-size = label-width.to-absolute()
    let width = size.width - label-size - (7em).to-absolute()
    assert(width > 0pt, message: "timeline has no room for the time axis")
    let x(t) = label-size + 1em + width * ((t - window.start) / (window.end - window.start))
    let header = 5em
    let row-height = 2em
    let ink = rgb("426b8a")
    let show-today = today >= window.start and today < window.end
    let today-line(top-offset, height) = {
      if show-today {
        place(top + left, dx: x(today), dy: top-offset,
          line(start: (0pt, 0pt), end: (0pt, height),
            stroke: (paint: ink, thickness: 0.6pt, dash: "dotted")))
      }
    }
    let marker(t, y, color) = {
      if t >= window.start and t <= window.end { place(top + left, dx: x(t), dy: y - 0.35em,
        line(start: (0pt, 0pt), end: (0pt, 0.7em), stroke: color + 0.8pt)) }
    }
    let heading = block(width: 100%, height: header, breakable: false)[
      #place(top + left, dx: label-size + 1em, block(width: width)[
        #align(center, text(weight: "bold", title(from, to)))
      ])
      #place(top + left, dx: label-size + 1em, dy: header - 0.5em, line(length: width, stroke: 0.5pt))
      #for pos in label-ticks {
        let at = window.start + (window.end - window.start) * pos
        place(top + left, dx: x(at) - 2em, dy: header - 1.9em,
          block(width: 4em, align(center, text(size: 8pt, at.display(axis.short-format)))))
      }
      #for pos in axis.ticks {
        let at = window.start + (window.end - window.start) * pos
        place(top + left, dx: x(at), dy: header - 0.75em,
          line(start: (0pt, 0pt), end: (0pt, 0.5em), stroke: 0.5pt))
      }
      #place(top + left, dy: header - 1.9em, text(size: 8pt, names.task))
      #place(top + right, dy: header - 1.9em, text(size: 8pt, names.duration))
      #if show-today {
        place(top + left, dx: x(today) - 2em, dy: 1.5em,
          block(width: 4em, align(center, text(size: 8pt, [#names.today \ ▾]))))
      }
      #today-line(header - 0.5em, 0.5em)
    ]
    let task-row(row) = block(width: 100%, height: row-height, breakable: false, {
      let y = row-height / 2
      place(top + left, dy: y - 0.6em, block(width: label-size, clip: true, height: 1.4em,
        link(row.task.loc, row.task.title)))
      for point in row.points { marker(point, y, ink) }
      for bar in row.bars {
        let color = if bar.light { ink.lighten(65%) } else { ink }
        if bar.waiting {
          place(top + left, dx: x(bar.start), dy: y, line(length: x(bar.end) - x(bar.start),
            stroke: (paint: color, thickness: 1.2pt, dash: "dashed")))
        } else {
          place(top + left, dx: x(bar.start), dy: y - 0.22em,
            rect(width: x(bar.end) - x(bar.start), height: 0.44em, fill: color, stroke: none))
        }
      }
      if row.history != none {
        let history = row.history
        if history.deadline != none { marker(history.deadline, y, rgb("b47731")) }
        if history.start == history.end { marker(history.end, y, ink) }
      }
      place(top + right, dy: y - 0.6em, text(size: 9pt, _timeline-duration-label(row, duration-label)))
      today-line(0pt, row-height)
    })
    table(columns: (1fr,), inset: 0pt, stroke: none,
      table.header(heading), ..rows.map(task-row))
  })
}

#let mkagenda(date: datetime.today(), todos: (), names: (:), labels: (:), date-formatter: auto) = context {
  let labels = _agenda-labels + labels
  let data = _agenda-data(date, _select(todos))
  let heading(left, right) = {
    block(width: 100%, above: 1em, below: 0.8em)[
      #grid(columns: (1fr, auto), strong(left), right)
      #v(0.5em)
      #line(length: 100%, stroke: 0.5pt)
    ]
  }
  let rows(items, overdue: false) = {
    if items.len() == 0 { return labels.empty }
    let cells = _agenda-cells(items, overdue, names, labels, date-formatter)
    let cells = cells.map(((at, state, task, elapsed)) => (at, state, link(task.loc, task.title), elapsed))
    table(columns: (5em, auto, 1fr, auto), stroke: none,
      inset: (x: 0.5em, y: 0.4em), align: (left, left, left, right), ..cells.flatten())
  }
  heading(labels.agenda, _agenda-date(date, "agenda", date-formatter))
  heading(labels.overdue, (labels.task-count)(data.overdue.len()))
  rows(data.overdue, overdue: true)
  for (i, name) in (labels.today, labels.tomorrow).enumerate() {
    let at = date + duration(days: i)
    heading(name, _agenda-date(at, "daily", date-formatter))
    rows(data.daily.at(i))
  }
}
