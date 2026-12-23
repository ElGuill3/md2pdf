#import "shared.typ": profile

// Formal reports use a strong cover, chapter-like hierarchy, and sober furniture.
#let report = profile(
  name: "report",
  accent: rgb("#17365d"),
  accent-light: rgb("#315b82"),
  accent-gold: rgb("#b08d35"),
  text-size: 10.5pt,
  paragraph-leading: 0.78em,
  paragraph-spacing: 1.2em,
  heading-style: "report",
  heading-sizes: (19pt, 14pt, 12pt, 11pt, 10.5pt),
  cover-style: "report",
)
