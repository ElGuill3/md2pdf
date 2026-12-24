#import "shared.typ": profile

// Dense technical typography prioritizes code, tables, and quick navigation.
#let technical = profile(
  name: "technical",
  accent: rgb("#123d6a"),
  accent-light: rgb("#1672a6"),
  text-size: 10.5pt,
  code-size: 8pt,
  table-inset: (x: 5pt, y: 4pt),
  paragraph-leading: 0.62em,
  paragraph-spacing: 1.25em,
  // Paths and identifiers would stretch the spaces of justified lines.
  justify: false,
  heading-style: "technical",
  heading-sizes: (15pt, 12.5pt, 11pt, 10.5pt, 10.5pt),
  cover-style: "technical",
  footnote-size: 8pt,
)
