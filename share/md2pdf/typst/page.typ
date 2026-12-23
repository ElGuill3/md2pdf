#import "theme.typ": literal-arrows

#let is-spanish(lang) = {
  let normalized = lower(lang)
  normalized == "es" or normalized.starts-with("es-")
}

#let cover-options(theme) = {
  let style = theme.cover-style
  let technical = style == "technical"
  let report = style == "report"
  let academic = style == "academic"
  let title-size = if technical { 25pt } else if report { 30pt } else if academic { 21pt } else { 29pt }
  (
    position: if technical { "left" } else if report { "right" } else { "center" },
    signature-cap: if technical { 21pt } else if report { 31pt } else if academic { 20pt } else { 26pt },
    normal-width: if technical { 0.72 } else if academic { 0.68 } else { 0.7 },
    wide-width: if technical { 0.84 } else { 0.82 },
    compact-width: if report { 0.94 } else if academic { 0.95 } else { 0.94 },
    normal-limit: 2.6 * title-size,
    wide-limit: 3.7 * title-size,
    top-spacing: if technical { 0.35cm } else if report { 0.5cm } else if academic { 0.25cm } else { 0.45cm },
    metadata-spacing: if technical { 0.65cm } else if report { 0.8cm } else if academic { 0.55cm } else { 0.8cm },
    title-size: title-size,
    subtitle-size: if technical { 12pt } else if report { 14pt } else if academic { 11pt } else { 13pt },
  )
}

#let cover-background(config, theme) = layout(size => {
  let top = config.page.margins.top * 1pt
  let bottom = config.page.margins.bottom * 1pt
  let left = config.page.margins.left * 1pt
  let right = config.page.margins.right * 1pt
  let page-width = size.width + left + right
  let page-height = size.height + top + bottom
  let unit = calc.max(page-width / 8, page-height / 13) * 1.0005
  let width = 8 * unit
  let height = 13 * unit
  let tint = theme.colors.gray-light.lighten(55%)
  let grid-stroke = 0.45pt + tint
  let curve-stroke = 0.7pt + tint
  let geometry = box(width: width, height: height, {
    place(dx: 0pt, dy: 5 * unit, rect(width: 8 * unit, height: 8 * unit, fill: none, stroke: grid-stroke))
    place(dx: 0pt, dy: 0pt, rect(width: 5 * unit, height: 5 * unit, fill: none, stroke: grid-stroke))
    place(dx: 5 * unit, dy: 0pt, rect(width: 3 * unit, height: 3 * unit, fill: none, stroke: grid-stroke))
    place(dx: 6 * unit, dy: 3 * unit, rect(width: 2 * unit, height: 2 * unit, fill: none, stroke: grid-stroke))
    place(dx: 5 * unit, dy: 3 * unit, rect(width: unit, height: unit, fill: none, stroke: grid-stroke))
    place(dx: 5 * unit, dy: 4 * unit, rect(width: unit, height: unit, fill: none, stroke: grid-stroke))
    place(dx: 0pt, dy: 0pt, curve(
      fill: none,
      stroke: curve-stroke,
      curve.move((8 * unit, 13 * unit)),
      curve.cubic((3.5817 * unit, 13 * unit), (0pt, 9.4183 * unit), (0pt, 5 * unit)),
      curve.cubic((0pt, 2.2386 * unit), (2.2386 * unit, 0pt), (5 * unit, 0pt)),
      curve.cubic((6.6569 * unit, 0pt), (8 * unit, 1.3431 * unit), (8 * unit, 3 * unit)),
      curve.cubic((8 * unit, 4.1046 * unit), (7.1046 * unit, 5 * unit), (6 * unit, 5 * unit)),
      curve.cubic((5.4477 * unit, 5 * unit), (5 * unit, 4.5523 * unit), (5 * unit, 4 * unit)),
      curve.cubic((5 * unit, 3.4477 * unit), (5.4477 * unit, 3 * unit), (6 * unit, 3 * unit)),
    ))
  })
  place(
    dx: (page-width - width) / 2 - left,
    dy: (page-height - height) / 2 - top,
    geometry,
  )
})

#let cover-metadata(config, theme, title-supplied, options) = layout(size => {
  let present = title-supplied and config.title != ""
  let title = text(size: options.title-size, weight: "bold", fill: theme.colors.accent, config.title)
  // Titles wrap between words; only a word wider than the page may hyphenate.
  let longest-word = calc.max(0pt, ..config.title.split().map(word => {
    measure(text(size: options.title-size, weight: "bold", word)).width
  }))
  let normal = size.width * options.normal-width
  let wide = size.width * options.wide-width
  let compact = size.width * options.compact-width
  let normal-height = if present { measure(title, width: normal).height } else { 0pt }
  let wide-height = if present { measure(title, width: wide).height } else { 0pt }
  let width = if not present or (normal-height <= options.normal-limit and longest-word <= normal) {
    normal
  } else if wide-height <= options.wide-limit and longest-word <= wide {
    wide
  } else {
    compact
  }
  if longest-word > width { title = text(hyphenate: true, title) }
  let metadata = block(width: width, breakable: false, {
    if present { title }
    if config.subtitle != "" {
      v(0.4em)
      text(size: options.subtitle-size, fill: theme.colors.gray-mid, style: "italic", config.subtitle)
    }
    if config.authors.len() > 0 {
      v(0.85em)
      for author in config.authors {
        text(size: theme.text-size, author.name)
        if author.affiliation != "" {
          linebreak()
          text(size: theme.text-size - 2pt, fill: theme.colors.gray-mid, author.affiliation)
        }
        linebreak()
      }
    }
    if config.date != "" {
      v(0.55em)
      text(size: theme.text-size - 1pt, fill: theme.colors.gray-mid, config.date)
    }
  })
  if options.position == "left" { align(left, metadata) } else if options.position == "right" { align(right, metadata) } else { align(center, metadata) }
})

// Fixed gap between running text and its rule, independent of paragraph spacing.
#let furniture-gap = 3pt

#let running-header(config, theme) = context {
  let page-number = counter(page).get().first()
  if config.header.enabled and (not config.cover or page-number > 1) {
    let contents-end = query(<md2pdf-contents-end>).map(it => it.location().page()).at(0, default: 0)
    let headings = query(heading.where(level: 1)).filter(it => it.location().page() > contents-end)
    let current = headings.filter(it => it.location().page() == page-number)
    let earlier = headings.filter(it => it.location().page() < page-number)
    let chapter = if current.len() > 0 {
      current.first().body
    } else if earlier.len() > 0 {
      earlier.last().body
    } else {
      config.title
    }
    let label = if config.header.text != "" { config.header.text } else { chapter }
    // A chapter handled its own arrows and may hold code, which keeps its ligatures.
    if type(label) == str { label = literal-arrows(label) }
    set text(size: 9pt, fill: theme.colors.gray-mid)
    set par(leading: 0.5em, justify: false)
    stack(
      dir: ttb,
      spacing: furniture-gap,
      text(bottom-edge: "descender", label),
      line(length: 100%, stroke: 0.5pt + theme.colors.gray-light),
    )
  }
}

#let running-footer(config, theme) = context {
  let page-number = counter(page).get().first()
  if config.footer.enabled and (not config.cover or page-number > 1) {
    let label = if config.footer.text != "" { config.footer.text } else { config.title }
    set text(size: 9pt, fill: theme.colors.gray-mid)
    set par(leading: 0.5em, justify: false)
    stack(
      dir: ttb,
      spacing: furniture-gap + 1pt,
      line(length: 100%, stroke: 0.5pt + theme.colors.gray-light),
      grid(
        columns: (auto, 1fr),
        align: (left + horizon, right + horizon),
        if config.footer.numbering {
          box(
            fill: theme.colors.accent,
            inset: (x: 6pt, y: 2pt),
            radius: 2pt,
            text(
              fill: white,
              size: 8pt,
              weight: "bold",
              counter(page).display("1"),
            ),
          )
        },
        literal-arrows(label),
      ),
    )
  }
}

#let cover-page(config, theme, title-supplied: false) = {
  let options = cover-options(theme)
  cover-background(config, theme)
  if theme.cover-style == "technical" {
    rect(width: 100%, height: 10pt, fill: theme.colors.accent)
  } else if theme.cover-style == "report" {
    rect(width: 34%, height: 8pt, fill: theme.colors.accent-gold)
  }
  v(options.top-spacing)
  v(5 * options.signature-cap)
  v(options.metadata-spacing)
  {
    // Set outside `layout`, so its measurements use the same rules as the render.
    set par(justify: false)
    set text(hyphenate: false)
    show: literal-arrows
    cover-metadata(config, theme, title-supplied, options)
  }
  v(1fr)
  pagebreak()
}

#let contents-page(config, theme) = {
  let contents-label = if is-spanish(config.lang) { "Índice" } else { "Contents" }
  show outline.entry.where(level: 1): it => {
    v(0.4em)
    strong(it)
  }
  // The outline title already names this page; only explicit header text stays.
  let header = if config.header.text == "" { none } else { running-header(config, theme) }
  page(header: header, {
    outline(
      title: text(size: 16pt, weight: "bold", fill: theme.colors.accent, contents-label),
      indent: auto,
      depth: config.toc.depth,
    )
    [#metadata(none) <md2pdf-contents-end>]
  })
}

#let page-layout(config, theme, body, title-supplied: false) = {
  let typst-lang = config.lang.split("-").first()
  let paper-name = (
    a3: "a3",
    a4: "a4",
    a5: "a5",
    letter: "us-letter",
    legal: "us-legal",
  ).at(config.page.paper)
  set text(font: theme.fonts.body, size: theme.text-size, lang: typst-lang, hyphenate: true)
  set par(justify: theme.justify, leading: theme.paragraph-leading, spacing: theme.paragraph-spacing)
  set smartquote(enabled: true)
  set page(
    paper: paper-name,
    flipped: config.page.orientation == "landscape",
    margin: (
      top: config.page.margins.top * 1pt,
      bottom: config.page.margins.bottom * 1pt,
      left: config.page.margins.left * 1pt,
      right: config.page.margins.right * 1pt,
    ),
    numbering: none,
    header: running-header(config, theme),
    footer: running-footer(config, theme),
  )

  if config.cover {
    cover-page(config, theme, title-supplied: title-supplied)
  }
  if config.toc.enabled {
    contents-page(config, theme)
  }
  body
}
