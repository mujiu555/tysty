#import "calendar.typ": _select, _calendar-weeks, _calendar-headings, _week-dates, _timeline-data, _timeline-title, _timeline-duration-label, _timeline-names, _agenda-data, _agenda-cells, _agenda-labels, _agenda-date

#let mkcalendar(m: datetime.today(), todos: (), week-start: 1, header: auto, month: auto, title: auto) = context {
  let weeks = _calendar-weeks(m, _select(todos), week-start)
  let (title, weekdays) = _calendar-headings(m, weeks.first().start, header, month, title)
  let caption(segment) = link(segment.task.loc)[
    #if segment.before { [← ] }#segment.task.title#if segment.after { [ →] }
  ]
  html.elem("div", attrs: (style: "font-weight:bold;text-align:center;padding:1em;"), title)
  html.elem("div", attrs: (style: "display:grid;grid-template-columns:repeat(7,minmax(0,1fr));text-align:center;"))[
    #for name in weekdays { html.elem("div", [#name]) }
  ]
  for week in weeks {
    let dates = _week-dates(week.start, m.month())
    html.elem("div", attrs: (class: "tysty-calendar-week"))[
      #for date in dates {
        let label = if date.in-month { date.label } else {
          html.elem("span", attrs: (class: "tysty-calendar-outside-month"), date.label)
        }
        html.elem("div", attrs: (class: "tysty-calendar-day"), label)
      }
      #for (i, lane) in week.lanes.enumerate() {
        for segment in lane {
          let class = "tysty-calendar-event" + if segment.point { "" } else { " tysty-calendar-span" }
          html.elem("div", attrs: (class: class, style: "grid-row:" + str(i + 2) + ";grid-column:"
            + str(segment.left + 1) + " / span " + str(segment.right - segment.left + 1)), caption(segment))
        }
      }
      #if week.lanes.len() == 0 { html.elem("div", attrs: (style: "grid-column:1 / -1;min-height:2em;"), []) }
    ]
  }
}

#let mkagenda(date: datetime.today(), todos: (), names: (:), labels: (:), date-formatter: auto) = context {
  let labels = _agenda-labels + labels
  let data = _agenda-data(date, _select(todos))
  let heading(left, right) = {
    html.elem("div", attrs: (style: "display:flex;justify-content:space-between;border-bottom:1px solid;padding:1em 0;"))[
      #html.elem("strong", left)#html.elem("span", right)
    ]
  }
  let rows(items, overdue: false) = {
    if items.len() == 0 { return labels.empty }
    let cells = _agenda-cells(items, overdue, names, labels, date-formatter)
    let cells = cells.map(((at, state, task, elapsed)) => (at, state, link(task.loc, task.title), elapsed))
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

#let mktimeline(from, to, todos: (), label-width: 12em, names: (:), title: auto, duration-label: auto) = context {
  assert(type(label-width) == length, message: "label-width must be a length")
  let names = _timeline-names + names
  let title = if title == auto { _timeline-title } else { title }
  let (window, today, axis, label-ticks, rows) = _timeline-data(from, to, _select(todos))
  let span = window.end - window.start
  let offset(at) = 100 * ((at - window.start) / span)
  let css-percent(n) = str(n) + "%"
  let mark(at, class: "tysty-timeline-marker") = {
    if at >= window.start and at <= window.end {
      html.elem("span", attrs: (class: class, style: "left:" + css-percent(offset(at))))
    }
  }
  let show-today = today >= window.start and today < window.end
  let label-size = str(label-width.to-absolute().pt()) + "pt"
  let columns = ("display:grid;grid-template-columns:" + label-size
    + " minmax(20em,1fr) 5em;gap:1em;align-items:center;")
  let track = "position:relative;min-height:2em;"
  html.elem("div", attrs: (style: "overflow-x:auto;"))[
    #html.elem("div", attrs: (style: "text-align:center;font-weight:bold;"), title(from, to))
    #html.elem("div", attrs: (style: columns))[
      #html.elem("span", names.task)
      #html.elem("div", attrs: (style: track + "border-bottom:1px solid;"))[
        #for pos in axis.ticks {
          html.elem("span", attrs: (style: "position:absolute;bottom:0;height:.3em;left:"
            + css-percent(100 * pos) + ";border-left:1px solid;"))
        }
        #for pos in label-ticks {
          let at = window.start + span * pos
          html.elem("span", attrs: (style: "position:absolute;bottom:.4em;left:" + css-percent(100 * pos)
            + ";transform:translateX(-50%);font-size:.75em;white-space:nowrap;"), at.display(axis.short-format))
        }
        #if show-today {
          html.elem("span", attrs: (style: "position:absolute;left:" + css-percent(offset(today))
            + ";top:0;font-size:.75em;"), names.today)
        }
      ]
      #html.elem("span", names.duration)
    ]
    #for row in rows {
      let history = row.history
      html.elem("div", attrs: (style: columns))[
        #html.elem("div", link(row.task.loc, row.task.title))
        #html.elem("div", attrs: (style: track))[
          #if show-today { mark(today, class: "tysty-timeline-marker tysty-timeline-today") }
          #for point in row.points { mark(point) }
          #for bar in row.bars {
            let class = ("tysty-timeline-bar"
              + (if bar.light { " tysty-timeline-projected" } else { "" })
              + (if bar.waiting { " tysty-timeline-waiting" } else { "" }))
            html.elem("span", attrs: (class: class, style: "left:" + css-percent(offset(bar.start))
              + ";width:" + css-percent(offset(bar.end) - offset(bar.start))))
          }
          #if history != none {
            if history.deadline != none { mark(history.deadline, class: "tysty-timeline-marker tysty-timeline-deadline") }
            if history.start == history.end { mark(history.end) }
          }
        ]
        #html.elem("span", _timeline-duration-label(row, duration-label))
      ]
    }
  ]
}
