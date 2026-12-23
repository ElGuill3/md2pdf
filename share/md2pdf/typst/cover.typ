#import "theme.typ": literal-arrows

// Every cover is drawn for a portrait A4 sheet of 595.28 by 841.89 points.
// Positions follow the real sheet on each axis; type and strokes scale evenly.
#let sheet(size) = {
  let (across, down) = (size.width / 595.28pt, size.height / 841.89pt)
  let scale = calc.min(across, down)
  (
    width: size.width,
    height: size.height,
    x: value => value * across * 1pt,
    y: value => value * down * 1pt,
    z: value => value * scale * 1pt,
  )
}

#let at(x, y, body) = place(top + left, dx: x, dy: y, body)
#let fade(color, opacity) = color.transparentize(100% - opacity)
#let blend(start, end, ratio) = color.mix((start, 100% - ratio * 100%), (end, ratio * 100%), space: rgb)

// A repeatable value from 0 to 1, so the same document gives the same cover.
#let noise(seed) = {
  let value = calc.sin(seed * 12.9898 + 4.1) * 43758.5453
  value - calc.floor(value)
}

// --- Artwork: page backgrounds, which PDF readers skip as decoration ---

// One ribbon sweeps the sheet and frames the text.
#let general-art(theme, s) = {
  let (x, y, z) = (s.x, s.y, s.z)
  let lines = 46
  for line in range(lines) {
    let t = line / (lines - 1)
    let ink = blend(theme.colors.accent-light, theme.colors.accent-gold, calc.pow(t, 1.4))
    at(0pt, 0pt, curve(
      stroke: z(0.9) + fade(ink, 46%),
      curve.move((x(150 + 330 * t), y(-10))),
      curve.cubic((x(760 - 60 * t), y(170 - 120 * t)), (x(640 + 60 * t), y(420 + 170 * t)), (x(330 + 60 * t), y(560 + 70 * t))),
      curve.cubic((x(138 + 60 * t), y(647 + 8 * t)), (x(60), y(520 + 200 * t)), (x(-10), y(585 + 125 * t))),
    ))
  }
}

// A source file whose listing leaves the room of the title.
#let technical-art(theme, s) = {
  let (x, y, z) = (s.x, s.y, s.z)
  let row = 23.4
  at(0pt, 0pt, rect(width: x(58), height: s.height, fill: rgb("#dfe9f0")))
  for number in range(36) {
    at(x(24), y(14 + number * row), rect(
      width: x(if number < 9 { 7 } else { 13 }),
      height: z(5),
      radius: z(2.5),
      fill: rgb("#b3c6d4"),
    ))
  }
  let code(number, indent, opacity) = {
    let left = 82 + indent * 28
    for token in range(2 + calc.floor(noise(number * 7 + 2) * 4)) {
      let width = 34 + noise(number * 13 + token * 5) * 112
      let kind = noise(number * 3 + token * 11)
      let ink = if kind > 0.88 { theme.colors.accent-gold } else if kind > 0.6 { theme.colors.accent } else { theme.colors.accent-light }
      if left + width < 540 {
        at(x(left), y(12 + number * row), rect(width: x(width), height: z(9), radius: z(4.5), fill: fade(ink, opacity)))
      }
      left += width + 10
    }
  }
  for (number, indent) in (0, 0, 1, 1, 2, 2, 3, 2).enumerate() { code(number, indent, 27%) }
  // The listing fades out before it reaches the authors.
  for (number, indent) in (1, 1, 2, 2, 3, 3, 2, 1, 1, 2, 2, 3).enumerate() {
    code(18 + number, indent, 25% - number * 1.5%)
  }
}

// Layers of data curves reach the foot of the sheet, with one series on top.
#let report-art(theme, s) = {
  let (x, y, z) = (s.x, s.y, s.z)
  let layers = 13
  let outline(layer) = range(0, 121).map(step => {
    let across = step / 120
    let rise = range(6).map(peak => {
      let center = noise(layer * 1.7 + peak * 9) * 1.1 - 0.05
      let spread = 0.06 + 0.09 * noise(layer * 3 + peak * 4)
      (14 + 58 * noise(layer * 5 + peak * 13)) * calc.exp(-calc.pow((across - center) / spread, 2) / 2)
    }).sum()
    (across * 595.28, 470 + layer * 33 - rise * (0.55 + 0.6 * across))
  })
  let trace(stroke, points) = at(0pt, 0pt, curve(
    stroke: stroke,
    curve.move((x(points.first().at(0)), y(points.first().at(1)))),
    ..points.slice(1).map(((across, down)) => curve.line((x(across), y(down)))),
  ))
  for layer in range(layers) {
    let points = outline(layer)
    let tone = blend(rgb("#e9eef4"), rgb("#7089a5"), calc.pow(layer / (layers - 1), 1.2))
    at(0pt, 0pt, curve(
      fill: tone,
      curve.move((0pt, s.height)),
      ..points.map(((across, down)) => curve.line((x(across), y(down)))),
      curve.line((s.width, s.height)),
    ))
    trace(z(0.8) + fade(white, 85%), points)
  }
  trace(
    (paint: theme.colors.accent-gold, thickness: z(2.2), join: "round"),
    outline(5).map(((across, down)) => (across, down + 6)),
  )
}

// The cloth and spine of a bound thesis.
#let academic-art(theme, s) = {
  at(0pt, 0pt, rect(width: (s.x)(22), height: s.height, fill: rgb("#1b2a3e")))
  at((s.x)(22), 0pt, line(angle: 90deg, length: s.height, stroke: (s.z)(0.6) + fade(theme.colors.accent-gold, 60%)))
}

// --- Text ---

#let soft-ink = rgb("#465260")

// The largest version of `make` that fits the room, as a factor of its size.
// `words` gives the width of the longest word, which must not be cut, and
// `stuck` tells whether a word is too wide and has no place to be cut.
#let fit(width, height, make, words: _ => 0pt, stuck: _ => false) = {
  let sizes = range(0, 38).map(step => 1 - step * 0.02)
  let fits(body) = measure(body, width: width).height <= height
  let whole = sizes.find(factor => factor >= 0.5 and words(factor) <= width and fits(make(factor)))
  if whole != none { return make(whole) }
  // A word that would need tiny type is hyphenated instead.
  let cut(factor) = text(hyphenate: true, make(factor))
  let factor = sizes.find(factor => not stuck(factor) and fits(cut(factor)))
  cut(if factor == none { sizes.last() } else { factor })
}

// The narrowest width that keeps the same number of lines balances a title.
#let balanced(width, floor, body) = {
  let height = measure(body, width: width).height
  let (low, high) = (calc.max(width * 0.4, calc.min(floor, width)), width)
  for _ in range(9) {
    let middle = (low + high) / 2
    if measure(body, width: middle).height > height { low = middle } else { high = middle }
  }
  block(width: high, body)
}

// Title and subtitle. `wrap` draws what surrounds a title that is present.
#let heading-text(config, titled, s, width, height, size, ink, soft, weight: "bold", style: "normal", wrap: it => it, gap: 28, extra: _ => none, extra-word: _ => 0pt) = {
  let z = s.z
  let title(factor) = text(size: z(size * factor), weight: weight, fill: ink, config.title)
  // Scripts written without spaces can break anywhere, so only the rest counts.
  let words = if titled {
    config.title.split(regex("[\s\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}\p{Thai}-]+")).filter(word => word != "")
  } else { () }
  let longest(factor) = calc.max(0pt, ..words.map(word => {
    measure(text(size: z(size * factor), weight: weight, word)).width
  }))
  // An identifier such as `long_name_2` has no hyphenation points.
  let stuck(factor) = words.any(word => {
    let body = text(size: z(size * factor), weight: weight, word)
    let line = measure(body)
    let cut = measure(text(hyphenate: true, body), width: width)
    line.width > width and cut.height < line.height * 1.5
  })
  // The text below the title shrinks later than the title.
  let second(factor) = calc.min(1, factor * 1.5)
  let widest(factor) = calc.max(longest(factor), extra-word(second(factor)))
  let blocked(factor) = stuck(factor) or extra-word(second(factor)) > width
  fit(width, height, words: widest, stuck: blocked, factor => {
    let second = second(factor)
    if titled { wrap(balanced(width, longest(factor), title(factor))) }
    if config.subtitle != "" {
      if titled { v(z(gap * second), weak: true) }
      text(size: z(17 * second), fill: soft, style: style, config.subtitle)
    }
    extra(second)
  })
}

#let author-text(author, s, factor, ink, soft, names: 14, places: 12, weight: "bold", suffix: "") = {
  let place = (author.affiliation, suffix).filter(part => part != "").join("  ·  ")
  stack(
    spacing: (s.z)(7 * factor),
    text(size: (s.z)(names * factor), weight: weight, fill: ink, author.name),
    ..if place != none { (text(size: (s.z)(places * factor), fill: soft, place),) },
  )
}

// The widest word of all names and affiliations, which must not be cut.
#let author-word(config, s, factor, names: 14, places: 12, weight: "bold") = {
  let widest(value, size, weight) = calc.max(0pt, ..value.split().map(word => {
    measure(text(size: (s.z)(size * factor), weight: weight, word)).width
  }))
  calc.max(0pt, ..config.authors.map(author => calc.max(
    widest(author.name, names, weight),
    widest(author.affiliation, places, "regular"),
  )))
}

// Few authors stand in columns; more than six run as one paragraph.
#let author-list(config, s, factor, width, ink, soft, names: 14, places: 12, weight: "bold", centered: false) = {
  let authors = config.authors
  if authors.len() == 0 { return none }
  if authors.len() > 6 {
    return text(size: (s.z)(places * factor), fill: soft, authors.map(author => {
      text(weight: weight, fill: ink, author.name)
      if author.affiliation != "" [ (#author.affiliation)]
    }).join(", "))
  }
  let gutter = (s.z)(16 * factor)
  let word = author-word(config, s, factor, names: names, places: places, weight: weight)
  let most = if authors.len() == 4 { 2 } else { calc.min(authors.len(), 3) }
  let columns = range(most, 1, step: -1).find(count => {
    count * word + (count - 1) * gutter <= width
  })
  if columns == none { columns = 1 }
  stack(spacing: (s.z)(12 * factor), ..authors.chunks(columns).map(row => grid(
    columns: (1fr,) * if centered { row.len() } else { columns },
    column-gutter: gutter,
    ..row.map(author => author-text(
      author, s, factor, ink, soft, names: names, places: places, weight: weight,
    )),
  )))
}

// Authors on the left and date on the right, under a rule near the foot.
#let foot(config, theme, s, start, rule) = {
  if config.authors.len() == 0 and config.date == "" { return }
  let width = (s.x)(539.28 - start)
  at((s.x)(start), (s.y)(742), block(width: width, {
    line(length: 100%, stroke: (s.z)(0.9) + rule)
    v((s.z)(11), weak: true)
    let date(factor) = text(size: (s.z)(14 * factor), fill: theme.colors.accent, config.date)
    let taken(factor) = (s.z)(20) + measure(date(factor)).width
    fit(width, (s.y)(68), words: factor => author-word(config, s, factor) + taken(factor), factor => grid(
      columns: (1fr, auto),
      column-gutter: (s.z)(20),
      author-list(config, s, factor, width - taken(factor), theme.colors.accent, soft-ink),
      date(factor),
    ))
  }))
}


#let general-text(config, theme, titled, s) = {
  let width = (s.x)(430)
  at((s.x)(56), (s.y)(216), block(width: width, heading-text(
    config, titled, s, width, (s.y)(250), 46, theme.colors.accent, soft-ink,
  )))
  foot(config, theme, s, 56, theme.colors.accent-gold)
}

#let technical-text(config, theme, titled, s) = {
  let width = (s.x)(458)
  let present = titled or config.subtitle != ""
  if present {
    at((s.x)(58), (s.y)(222), block(
      stroke: (left: (s.z)(4) + theme.colors.accent-gold),
      inset: (left: (s.x)(24), y: (s.z)(5)),
      block(width: width, heading-text(
        config, titled, s, width, (s.y)(178), 43, theme.colors.accent, soft-ink,
      )),
    ))
  }
  foot(config, theme, s, 82, theme.colors.accent-light)
}

#let report-text(config, theme, titled, s) = {
  let width = (s.x)(484)
  let details(factor) = {
    if config.authors.len() == 0 and config.date == "" { return }
    v((s.z)(44 * factor), weak: true)
    let ink = theme.colors.accent
    let date = text(size: (s.z)(12 * factor), fill: soft-ink, config.date)
    if config.authors.len() == 1 {
      author-text(config.authors.first(), s, factor, ink, soft-ink, suffix: config.date)
    } else if config.authors.len() > 1 {
      author-list(config, s, factor, width, ink, soft-ink)
      v((s.z)(14 * factor), weak: true)
      date
    } else { date }
  }
  at((s.x)(56), (s.y)(66), block(width: width, heading-text(
    config, titled, s, width, (s.y)(270), 48, theme.colors.accent, soft-ink,
    extra: details, extra-word: factor => author-word(config, s, factor),
  )))
}

#let academic-text(config, theme, titled, s) = {
  let cream = rgb("#f3ecdc")
  let muted = rgb("#cfc9bb")
  let rule = line(length: 100%, stroke: (s.z)(1) + rgb("#b89b55"))
  let width = (s.x)(441)
  at((s.x)(88), (s.y)(218), block(width: width, align(center, heading-text(
    config, titled, s, width, (s.y)(300), 38, cream, cream,
    weight: "semibold", style: "italic", gap: 26,
    wrap: title => stack(spacing: (s.z)(26), rule, align(center, title), rule),
  ))))
  if config.authors.len() == 0 and config.date == "" { return }
  place(bottom + left, dx: (s.x)(88), dy: -(s.y)(92), block(width: width, align(center, fit(width, (s.y)(150), words: factor => author-word(
    config, s, factor, names: 17, places: 13, weight: "regular",
  ), factor => {
    if config.authors.len() > 0 {
      author-list(
        config, s, factor, width, cream, muted,
        names: 17, places: 13, weight: "regular", centered: true,
      )
    }
    if config.date != "" {
      if config.authors.len() > 0 { v((s.z)(16 * factor), weak: true) }
      text(size: (s.z)(13 * factor), fill: muted, config.date)
    }
  }))))
}

// A block as large as the page, so that `place` can count from its foot.
#let on-sheet(draw) = layout(size => block(
  width: size.width,
  height: size.height,
  align(top + left, draw(sheet(size))),
))

#let covers = (
  general: (paper: rgb("#eef3f9"), art: general-art, text: general-text),
  technical: (paper: rgb("#edf3f7"), art: technical-art, text: technical-text),
  report: (paper: rgb("#f1f4f8"), art: report-art, text: report-text),
  academic: (paper: rgb("#22344b"), art: academic-art, text: academic-text),
)

#let cover-page(config, theme, title-supplied: false) = {
  let cover = covers.at(theme.cover-style)
  page(
    margin: 0pt,
    header: none,
    footer: none,
    fill: cover.paper,
    background: on-sheet(s => (cover.art)(theme, s)),
    {
      // Set outside `layout`, so its measurements use the same rules as the render.
      set par(justify: false, leading: 0.6em, spacing: 0.6em)
      set text(hyphenate: false)
      set align(left)
      show: literal-arrows
      on-sheet(s => (cover.text)(config, theme, title-supplied and config.title != "", s))
    },
  )
}
