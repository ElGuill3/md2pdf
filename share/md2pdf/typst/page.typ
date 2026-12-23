#import "cover.typ": cover-page
#import "theme.typ": literal-arrows

#let is-spanish(lang) = {
  let normalized = lower(lang)
  normalized == "es" or normalized.starts-with("es-")
}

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
