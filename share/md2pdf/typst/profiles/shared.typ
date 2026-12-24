#let serif-fonts = (
  "Libertinus Serif",
  "Noto Serif",
  "Noto Serif CJK SC",
  "Noto Naskh Arabic",
  "Noto Serif Hebrew",
  "Noto Sans Symbols 2",
)

#let sans-fonts = (
  "Liberation Sans",
  "Noto Sans",
  "Noto Sans CJK SC",
  "Noto Sans Arabic",
  "Noto Sans Hebrew",
  "Noto Sans Symbols 2",
)

#let mono-fonts = (
  "JetBrains Mono",
  "Noto Sans Mono",
  "Noto Sans Mono CJK SC",
  "DejaVu Sans Mono",
)

#let profile(
  name: "general",
  body-fonts: sans-fonts,
  accent: rgb("#1a3c6e"),
  accent-light: rgb("#2563a8"),
  accent-gold: rgb("#c2a24a"),
  text-size: 11pt,
  code-size: 8.5pt,
  table-size: 9pt,
  table-inset: (x: 6pt, y: 5pt),
  paragraph-leading: 0.7em,
  paragraph-spacing: 1.35em,
  justify: true,
  heading-style: "general",
  // Levels one to five; level six repeats the last size.
  heading-sizes: (18pt, 14pt, 12pt, 11pt, 11pt),
  cover-style: "general",
  footnote-size: 9pt,
  equation-numbering: none,
) = (
  name: name,
  colors: (
    accent: accent,
    accent-light: accent-light,
    accent-gold: accent-gold,
    gray-mid: rgb("#636d7a"),
    gray-light: rgb("#c8ced6"),
    code-fill: rgb("#e8f0fb"),
    code-block: rgb("#f6f8fa"),
    code-border: rgb("#d8dee4"),
    code-label: rgb("#59636e"),
    code-text: rgb("#1f2328"),
  ),
  fonts: (
    body: body-fonts,
    mono: mono-fonts,
  ),
  text-size: text-size,
  code-size: code-size,
  table-size: table-size,
  table-inset: table-inset,
  paragraph-leading: paragraph-leading,
  paragraph-spacing: paragraph-spacing,
  justify: justify,
  heading-style: heading-style,
  heading-sizes: heading-sizes,
  cover-style: cover-style,
  footnote-size: footnote-size,
  equation-numbering: equation-numbering,
)
