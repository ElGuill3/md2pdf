// Pandoc emits `#divider()` since 3.10 and `#horizontalrule` before that.
// A block with its own spacing takes the same room for both names.
#let horizontalrule = block(width: 100%, above: 1.6em, below: 1.6em, {
  let accent-gold = rgb("#c2a24a")
  let gray-light = rgb("#cccccc")
  grid(
    columns: (1fr, 10pt, 1fr),
    gutter: 0pt,
    align(horizon, line(length: 100%, stroke: gradient.linear(rgb("#ffffff00"), gray-light))),
    align(horizon, circle(radius: 2.5pt, fill: accent-gold)),
    align(horizon, line(length: 100%, stroke: gradient.linear(gray-light, rgb("#ffffff00")))),
  )
})

// Some fonts draw typed arrows (`->`, `=>`) as symbols, and smart
// typography joins their hyphens; prose shows the characters as typed. Other
// text keeps its contextual alternates, which some scripts need.
#let literal-arrows(body) = {
  show regex("[-–—]+[<>=][-–—<>=]*|[<>=][-–—<>=]+"): it => text(
    features: (calt: 0),
    it.text.replace("—", "---").replace("–", "--"),
  )
  body
}

// A light syntax theme whose tokens all keep 4.5:1 contrast on `code-block`.
#let syntax-theme = {
  let rules = (
    ("comment, punctuation.definition.comment", "#59636e"),
    ("string, punctuation.definition.string", "#0a3069"),
    ("constant, constant.character.escape, support.constant", "#0550ae"),
    ("keyword, storage", "#b31d28"),
    ("entity.name, support.function, variable.function, meta.annotation", "#6639ba"),
    ("entity.name.tag, markup.inserted", "#116329"),
    ("entity.other.attribute-name, support.type", "#0550ae"),
    ("markup.deleted, invalid", "#b31d28"),
    ("markup.heading", "#0550ae"),
  )
  let entry((scope, color)) = (
    "<dict><key>scope</key><string>" + scope + "</string><key>settings</key><dict>"
      + "<key>foreground</key><string>" + color + "</string></dict></dict>"
  )
  bytes(
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict>"
      + "<key>name</key><string>md2pdf</string><key>settings</key><array>"
      + "<dict><key>settings</key><dict><key>foreground</key><string>#1f2328</string></dict></dict>"
      + rules.map(entry).join()
      + "</array></dict></plist>",
  )
}

// How many tables enclose the current content.
#let table-depth = state("md2pdf-table-depth", 0)

// Content up to 80% of the page height moves whole, which leaves room for the
// headings before it; taller content may break. The page gives the size because
// Typst misplaces the footnotes of an unbreakable block inside `layout`.
#let keep-together(body) = context {
  let (width, height) = (page.width, page.height)
  if page.flipped { (width, height) = (height, width) }
  // Typst folds four equal margins into one length.
  let margin(side) = (if type(page.margin) == dictionary { page.margin.at(side) } else { page.margin }).length
  // Lists and quotes indent their content, which makes it narrower and taller.
  width -= calc.max(margin("left"), here().position().x) + margin("right")
  height -= margin("top") + margin("bottom")
  let keep(width) = {
    let needed = measure(block(width: width, body)).height
    block(width: 100%, breakable: needed > 80% * height, body)
  }
  // A table cell can be much narrower than the page, so there only `layout`
  // tells whether the content fits; a wrong guess would cut it off.
  if table-depth.get() == 0 { keep(width) } else { layout(size => keep(size.width)) }
}

#let alert-label(lang, kind) = {
  let normalized = lower(lang)
  let spanish = normalized == "es" or normalized.starts-with("es-")
  let labels = if spanish {
    (
      note: "Nota",
      tip: "Consejo",
      important: "Importante",
      warning: "Advertencia",
      caution: "Precaución",
    )
  } else {
    (
      note: "Note",
      tip: "Tip",
      important: "Important",
      warning: "Warning",
      caution: "Caution",
    )
  }
  labels.at(kind)
}

#let alert-box(kind, body, lang: "en") = {
  let colors = (
    note: rgb("#2563a8"),
    tip: rgb("#2f7d57"),
    important: rgb("#6b4fa1"),
    warning: rgb("#b7791f"),
    caution: rgb("#b53b3b"),
  )
  let accent = colors.at(kind)
  keep-together(block(
    width: 100%,
    breakable: true,
    fill: accent.lighten(91%),
    stroke: (left: 4pt + accent),
    inset: (x: 12pt, y: 9pt),
    radius: (right: 4pt),
    {
      block(
        sticky: true,
        below: 0.65em,
        text(size: 9pt, weight: "bold", tracking: 0.5pt, fill: accent, alert-label(lang, kind)),
      )
      body
    },
  ))
}

// Markers from a fallback font or in another size keep the line height of the text.
#let list-marker(..style, body) = context {
  let height = measure("H").height
  text(top-edge: height, ..style, body)
}

// A list whose task items show a checkbox instead of the marker of their depth.
// `tasks` holds one entry per item: true, false, or none for a regular item.
#let task-list(theme, id, tasks, tight, ..items) = {
  let item = counter("md2pdf-task-list-" + str(id))
  let marker(depth) = {
    item.step()
    context {
      // A repeated table header lays its list out again, so the count can pass the end.
      let done = tasks.at(calc.rem(item.get().first() - 1, tasks.len()))
      let regular = list.marker.at(calc.rem(depth, list.marker.len()))
      if done == none { regular } else {
        list-marker(fill: theme.colors.accent, if done { "☒" } else { "☐" })
      }
    }
  }
  list(tight: tight, marker: marker, ..items)
}

#let heading-content(it) = context {
  if it.numbering != none {
    counter(heading).display(it.numbering)
    h(0.5em)
  }
  it.body
}

#let table-code(theme, body, landscape: false) = {
  set text(
    font: theme.fonts.mono,
    size: theme.code-size,
    fill: theme.colors.accent-light,
    hyphenate: false,
  )
  body
}

#let apply-theme(config, theme, body) = {
  let accent = theme.colors.accent
  let accent-light = theme.colors.accent-light
  let accent-gold = theme.colors.accent-gold
  let gray-mid = theme.colors.gray-mid
  let gray-light = theme.colors.gray-light

  set heading(numbering: if config.section_numbering { "1.1" } else { none })

  let heading-size(level) = theme.heading-sizes.at(calc.min(level, 5) - 1)
  // Space above and below each level, always closer to the text it introduces.
  // Level one keeps part of its space inside, so it also clears the running header.
  let heading-spacing = ((1, 1.1), (2.4, 1.1), (2.1, 1), (1.9, 0.9), (1.9, 0.9), (1.9, 0.9))
  let heading-colors = (accent, accent, accent-light, gray-mid, gray-mid, gray-mid)

  show heading.where(level: 1): it => {
    v(1.4 * theme.text-size)
    if theme.heading-style == "technical" {
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(92%),
        stroke: (left: 4pt + accent-gold),
        inset: (x: 10pt, y: 6pt),
        text(size: heading-size(1), weight: "bold", fill: accent, heading-content(it)),
      )
    } else if theme.heading-style == "report" {
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(97%),
        inset: (x: 8pt, y: 5pt),
        grid(
          columns: (4pt, 1fr),
          gutter: 10pt,
          align: horizon,
          rect(width: 4pt, height: 26pt, fill: accent-gold),
          text(size: heading-size(1), weight: "bold", fill: accent, heading-content(it)),
        ),
      )
    } else if theme.heading-style == "academic" {
      block(
        width: 100%,
        breakable: true,
        stroke: (bottom: 0.6pt + accent-gold),
        inset: (y: 5pt),
        text(size: heading-size(1), weight: "bold", fill: accent, heading-content(it)),
      )
    } else {
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(96%),
        stroke: (left: 3pt + accent-gold),
        inset: (x: 10pt, y: 6pt),
        text(size: heading-size(1), weight: "bold", fill: accent, heading-content(it)),
      )
    }
  }

  show heading: it => {
    if it.level == 1 { return it }
    // The deepest levels share their size, so italics set them apart.
    let deepest = it.level >= 5
    set text(
      size: heading-size(it.level),
      weight: if deepest { "regular" } else { "bold" },
      style: if deepest { "italic" } else { "normal" },
      fill: heading-colors.at(calc.min(it.level, 6) - 1),
    )
    heading-content(it)
  }

  show heading: it => {
    let (above, below) = heading-spacing.at(calc.min(it.level, 6) - 1)
    set block(above: above * theme.text-size, below: below * theme.text-size)
    it
  }

  // Outermost heading rule: no level may be stranded at the bottom of a page.
  show heading: it => block(width: 100%, sticky: true, it)

  show raw.where(block: false): it => {
    text(
      font: theme.fonts.mono,
      size: theme.code-size,
      fill: accent,
      highlight(fill: theme.colors.code-fill, radius: 3pt, it),
    )
  }

  set raw(theme: syntax-theme)
  show raw.where(block: true): it => {
    v(0.4em)
    block(
      width: 100%,
      fill: theme.colors.code-block,
      stroke: 0.5pt + theme.colors.code-border,
      inset: if theme.name == "technical" { 9pt } else { 12pt },
      radius: 4pt,
      {
        set text(font: theme.fonts.mono, size: theme.code-size, fill: theme.colors.code-text)
        set par(leading: if theme.name == "technical" { 0.5em } else { 0.6em }, justify: false)
        if it.lang != none {
          block(
            sticky: true,
            below: 0.8em,
            text(size: 0.85em, fill: theme.colors.code-label, it.lang),
          )
        }
        it
      },
    )
    v(0.4em)
  }

  // Academic tables have three rules: the outer two belong to the block around
  // the table, and the inner one is the line that Pandoc puts after the header.
  let ruled = theme.name == "academic"
  set table(
    stroke: (_, _) => if not ruled { (bottom: 0.5pt + rgb("#dde2e8")) },
    fill: (_, y) => if y == 0 and not ruled { rgb("#f0f4f8") },
    inset: theme.table-inset,
  )
  set table.hline(stroke: if ruled { 0.5pt + black } else { 1pt + accent })
  show table: set text(size: theme.table-size, hyphenate: true)
  show table: it => {
    // Pandoc omits the header element for tables without header text.
    let header-cells = it.children.filter(child => child.func() == table.header).map(child => child.children).flatten()
    let area = header-cells.map(cell => cell.at("colspan", default: 1) * cell.at("rowspan", default: 1)).sum(default: 0)
    let header-rows = area / it.columns.len()
    show table.cell: cell => {
      set text(weight: "bold") if cell.y < header-rows
      cell
    }
    table-depth.update(depth => depth + 1)
    if ruled { block(stroke: (y: 0.8pt + black), it) } else { it }
    table-depth.update(depth => depth - 1)
  }
  show table: set par(justify: false, leading: 0.45em, linebreaks: "optimized")
  show figure.where(kind: table): set block(breakable: true)
  show figure.where(kind: table): keep-together
  show figure.where(kind: table): set figure.caption(position: top)
  show figure.where(kind: image): set figure.caption(position: bottom)
  show figure.caption: it => {
    set text(size: 9pt, fill: gray-mid)
    if it.supplement != none and it.numbering != none {
      text(weight: "bold", fill: accent, {
        it.supplement
        sym.space.nobreak
        it.counter.display(it.numbering)
        it.separator
      })
      // The separator ends with a space, and the caption can start with another.
      h(0pt, weak: true)
    }
    text(style: if theme.name == "academic" { "italic" } else { "normal" }, it.body)
  }

  show divider: horizontalrule

  show link: it => {
    // The number of a footnote links to its reference without an underline.
    if type(it.dest) == location and it.body.func() == super { return it }
    set text(fill: accent-light)
    underline(it)
  }

  set list(
    indent: 8pt,
    marker: (
      text(fill: accent, sym.bullet),
      text(fill: accent-light, sym.dash.en),
      list-marker(fill: accent, size: 1.5em, baseline: 0.08em, sym.dot.c),
    ),
  )
  set enum(indent: 8pt, numbering: "1.a.i.")

  show terms: it => {
    for child in it.children {
      block(sticky: true, below: 0.65em, text(weight: "bold", fill: accent, child.term))
      block(width: 100%, below: 1.3em, inset: (left: 1.5em), child.description)
    }
  }

  set quote(block: true)
  // Typst gives block quotes 2.4em; use the ordinary paragraph spacing instead.
  show quote.where(block: true): set block(above: auto, below: auto)
  show quote.where(block: true): it => {
    if theme.name == "academic" {
      block(width: 100%, inset: (x: 1.5em), text(size: 10pt, it.body))
    } else {
      block(
        width: 100%,
        inset: (left: 12pt, right: 8pt, y: 8pt),
        stroke: (left: 3pt + accent-gold),
        fill: rgb("#f8f6f0"),
        text(fill: rgb("#3f4650"), it.body),
      )
    }
  }

  set footnote.entry(
    separator: line(length: 30%, stroke: 0.5pt + gray-light),
    gap: 0.5em,
  )
  show footnote.entry: it => {
    set text(size: theme.footnote-size, fill: if theme.name == "academic" { accent } else { gray-mid })
    let reference = it.note.location()
    let number = numbering(it.note.numbering, ..counter(footnote).at(reference))
    grid(
      columns: (auto, 1fr),
      column-gutter: 0.5em,
      link(reference, super(number)), it.note.body,
    )
  }

  show strike: it => {
    set text(fill: gray-mid)
    it
  }

  set math.equation(numbering: theme.equation-numbering)
  show math.equation.where(block: true): it => {
    v(0.3em)
    align(center, it)
    v(0.3em)
  }

  body
}
