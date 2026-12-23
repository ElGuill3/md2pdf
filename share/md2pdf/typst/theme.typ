// Pandoc emits `#divider()` since 3.10 and `#horizontalrule` before that.
#let horizontalrule = {
  let accent-gold = rgb("#c2a24a")
  let gray-light = rgb("#cccccc")
  v(0.5em)
  grid(
    columns: (1fr, 10pt, 1fr),
    gutter: 0pt,
    align(horizon, line(length: 100%, stroke: gradient.linear(rgb("#ffffff00"), gray-light))),
    align(horizon, circle(radius: 2.5pt, fill: accent-gold)),
    align(horizon, line(length: 100%, stroke: gradient.linear(gray-light, rgb("#ffffff00")))),
  )
  v(0.5em)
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

// Content that fits on one page moves whole; taller content still breaks.
#let keep-together(body) = layout(size => {
  let height = measure(block(width: size.width, body)).height
  block(width: 100%, breakable: height > size.height, body)
})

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
      text(size: 9pt, weight: "bold", tracking: 0.5pt, fill: accent, alert-label(lang, kind))
      v(0.25em)
      body
    },
  ))
}

#let heading-content(it, numbered: false, uppercase: false) = context {
  if numbered {
    counter(heading).display("1.1.1.")
    h(0.5em)
  }
  if uppercase { upper(it.body) } else { it.body }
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

  set heading(numbering: if config.section_numbering { "1.1.1." } else { none })

  show heading.where(level: 1): it => {
    if theme.heading-style == "technical" {
      v(1em)
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(92%),
        stroke: (left: 4pt + accent-gold),
        inset: (x: 10pt, y: 6pt),
        text(size: 15pt, weight: "bold", fill: accent, heading-content(it, numbered: config.section_numbering)),
      )
      v(0.35em)
    } else if theme.heading-style == "report" {
      v(1.7em)
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(97%),
        inset: (x: 8pt, y: 5pt),
        grid(
          columns: (4pt, 1fr),
          gutter: 10pt,
          rect(width: 4pt, height: 26pt, fill: accent-gold),
          text(size: 19pt, weight: "bold", fill: accent, heading-content(it, numbered: config.section_numbering)),
        ),
      )
      v(0.45em)
    } else if theme.heading-style == "academic" {
      v(1.35em)
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(96%),
        stroke: (bottom: 0.6pt + accent-gold),
        inset: (x: 9pt, y: 5pt),
        text(size: 14pt, weight: "bold", fill: accent, heading-content(it, numbered: config.section_numbering)),
      )
      v(0.25em)
    } else {
      v(1.5em)
      block(
        width: 100%,
        breakable: true,
        fill: accent.lighten(96%),
        stroke: (left: 3pt + accent-gold),
        inset: (x: 10pt, y: 6pt),
        text(size: 18pt, weight: "bold", fill: accent, heading-content(it, numbered: config.section_numbering)),
      )
      v(0.5em)
    }
  }

  show heading.where(level: 2): it => {
    v(if theme.heading-style == "technical" { 0.7em } else { 1em })
    if theme.heading-style == "academic" {
      set text(size: 11pt, weight: "bold", fill: accent)
      heading-content(it, numbered: config.section_numbering)
    } else {
      set text(size: 10pt, weight: "bold", fill: accent-light, tracking: 0.8pt)
      heading-content(it, numbered: config.section_numbering, uppercase: true)
    }
    v(0.2em)
  }

  show heading.where(level: 3): it => {
    v(0.8em)
    set text(size: 11pt, weight: "bold", fill: accent-light)
    heading-content(it, numbered: config.section_numbering)
    v(0.1em)
  }

  show heading.where(level: 4): it => {
    v(0.6em)
    set text(size: 10pt, weight: "bold", fill: gray-mid)
    heading-content(it, numbered: config.section_numbering)
    v(0.1em)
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

  set table(
    stroke: (x, y) => if y == 0 {
      (bottom: 2pt + accent)
    } else {
      (bottom: 0.5pt + rgb("#e0e0e0"))
    },
    fill: (_, y) => if y == 0 {
      rgb("#f0f4f8")
    } else if calc.odd(y) {
      white
    } else {
      rgb("#f8fafc")
    },
    inset: theme.table-inset,
  )
  show table: set text(size: theme.table-size, hyphenate: true)
  show table: set par(justify: false, leading: 0.45em, linebreaks: "optimized")
  show figure.where(kind: table): set block(breakable: true)
  show figure.where(kind: table): keep-together
  show figure.where(kind: table): set figure.caption(position: top)
  show figure.where(kind: image): set figure.caption(position: bottom)
  show figure.caption: it => {
    set text(size: 9pt, style: "italic", fill: gray-mid)
    it
  }

  show divider: horizontalrule

  show link: it => {
    set text(fill: accent-light)
    underline(it)
  }

  set list(
    indent: 8pt,
    marker: (
      text(fill: accent, size: 11pt, sym.bullet),
      text(fill: accent-light, size: 9pt, sym.circle.stroked),
      text(fill: gray-mid, size: 9pt, sym.square.stroked),
    ),
  )
  set enum(indent: 8pt, numbering: "1.a.i.")

  show terms: it => {
    for child in it.children {
      grid(
        columns: (auto, 1fr),
        gutter: 8pt,
        text(weight: "bold", fill: accent, child.term),
        block(inset: (left: 0pt), child.description),
      )
      v(0.3em)
    }
  }

  set quote(block: true)
  show quote.where(block: true): it => {
    block(
      width: 100%,
      inset: (left: 20pt, right: 8pt, top: 8pt, bottom: 8pt),
      stroke: (left: 3pt + accent-gold),
      fill: rgb("#f8f6f0"),
      {
        place(
          dx: -16pt,
          dy: -2pt,
          text(size: 28pt, fill: accent-gold, weight: "bold", ["]),
        )
        text(style: "italic", fill: rgb("#444444"), it.body)
      },
    )
  }

  set footnote.entry(
    separator: line(length: 30%, stroke: 0.5pt + gray-light),
    gap: 0.5em,
  )
  show footnote.entry: it => {
    set text(size: theme.footnote-size, fill: if theme.name == "academic" { accent } else { gray-mid })
    it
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
