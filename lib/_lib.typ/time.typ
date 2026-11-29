#import "util.typ": _match
#import "record.typ": record

// Half-open selection interval [start, end).
#let range = record(
  start: datetime,
  end: datetime,
)

// Normalize date-only values and full datetimes to a shared time basis.
#let stamp(value) = {
  assert(_match(datetime, value) and value.year() != none, message: "stamp only padding time")
  datetime(
    year: value.year(),
    month: value.month(),
    day: value.day(),
    hour: if value.hour() == none { 0 } else { value.hour() },
    minute: if value.minute() == none { 0 } else { value.minute() },
    second: if value.second() == none { 0 } else { value.second() },
  )
}

#let overlaps(interval, window) = {
  if interval.start == interval.end {
    interval.start >= window.start and interval.start < window.end
  } else {
    interval.start < window.end and interval.end >= window.start
  }
}

#let month(month) = {
  let month = stamp(month)
  let start = datetime(year: month.year(), month: month.month(), day: 1, hour: 0, minute: 0, second: 0)
  let end = if month.month() == 12 {
    datetime(year: month.year() + 1, month: 1, day: 1, hour: 0, minute: 0, second: 0)
  } else {
    datetime(year: month.year(), month: month.month() + 1, day: 1, hour: 0, minute: 0, second: 0)
  }
  (range.new)(start: start, end: end)
}

#let _occurrence = record(index: int, at: datetime)

#let occurrences(start, freq, times, window) = {
  assert(freq > 0 and times >= 0, message: "repeat freq must be positive and times nonnegative")
  let start = stamp(start)
  let step = duration(days: freq)
  let first = calc.max(0, calc.ceil((window.start - start) / step))
  let stop = calc.max(first, calc.ceil((window.end - start) / step))
  if times != 0 { stop = calc.min(stop, times) }
  range(first, calc.max(first, stop)).map(index => (_occurrence.new)(index: index, at: start + index * step))
}

#let _tick = record(pos: float, label: str)
#let _axis = record(ticks: array, labels: array, format: str)

#let scale(window) = {
  let length = window.end - window.start
  let hours = length.hours()
  let ncols = if hours < 48 { 24 } else { int(calc.ceil(hours / 24)) }
  let step = length / ncols
  let stride = if hours < 48 { 1 } else { calc.max(1, int(calc.ceil(ncols / 12))) }
  let ticks = range(ncols + 1).map(i => i / ncols)
  let format = if window.start.day() == window.end.day() {
    "[hour repr:24]:[minute padding:zero]"
  } else { "[month padding:zero]-[day padding:zero] [hour repr:24]:[minute padding:zero]" }
  let labels = ()
  for i in range(1, ncols) {
    let at = window.start + i * step
    let visible = if hours < 48 { at.minute() == 0 and at.second() == 0 } else { calc.rem(i, stride) == 0 }
    if visible {
      let fmt = if hours < 48 { "[hour repr:24]" } else { "[day padding:zero]" }
      labels.push((_tick.new)(pos: i / ncols, label: at.display(fmt)))
    }
  }
  (_axis.new)(ticks: ticks, labels: labels, format: format)
}
