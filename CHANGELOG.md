# Changelog

All notable changes to this project are documented here.

## [Unreleased]

## [0.4.0] - 2026-12-23

Existing documents keep working with the same options and front matter, but they
look different and paginate differently when converted again. General and report
documents change from a serif to a sans-serif font. Covers now fill the sheet with
color, which uses more ink; set `md2pdf.cover: false` to omit them.

### Added

- `tests/lint.sh` checks shell syntax, executable modes, ShellCheck findings,
  and whitespace errors; CI runs it in a dedicated static job.
- `tests/docs.sh` checks relative links and anchors, that every `--help`
  option is documented, and that version surfaces agree; CI runs it with the
  static checks.
- Dependabot proposes weekly GitHub Actions updates.

### Changed

- General, technical, and report documents use Liberation Sans, which has the
  metrics of Arial, with Noto Sans as the first fallback; code uses JetBrains
  Mono. Academic keeps Libertinus Serif. Hosts without the new fonts get a
  warning and the fallback.
- Body text is 11pt, and 10.5pt in technical documents, whose lines are now
  ragged right.
- Technical and academic pages have wider side margins, which shorten their
  lines.
- Code blocks use a light background, a thin border, and syntax colors that keep
  at least 4.5:1 contrast.
- Tables and alerts that take up to 80% of a page are no longer split across
  pages.
- Heading sizes descend evenly in every profile, without uppercase or tracking,
  and headings sit closer to the text they introduce. Levels five and six are
  italic, and academic level-one headings keep only their rule.
- Section numbers have no final dot: `1.1` instead of `1.1.`.
- Paragraphs have more space between them in every profile.
- Block quotes are upright and drop the decorative mark. They keep the bar and
  pale fill, except in academic documents, which only indent them.
- Table text is 9pt in every profile, with a bold header row, more space between
  columns, and no alternating row fill. Academic tables have three rules and no
  fill.
- Caption labels are bold, and caption text is upright outside academic documents.
  Alert labels sit closer to their text.
- Footnotes hang from their number.
- Definition terms stand above their indented definitions.
- Task list items show only their checkbox, and nested bullets use `•`, `–`,
  and `·`.
- Secondary gray text is darker and keeps at least 4.5:1 contrast.
- Every profile has its own full-page cover instead of the shared spiral: General
  a ribbon of fine lines, Technical an abstract source listing, Report layered
  data curves, and Academic a dark bound-thesis page with a ruled title.
- Cover type shrinks to keep long titles, subtitles, and author lists on the
  sheet, and the artwork scales with the paper and orientation.
- CI runs once per pull request, on pushes to `main` and release tags, and on
  manual dispatch; a new push cancels the stale pull request run, while every
  `main`, tag, and manual run completes.
- CI jobs have time limits, actions are pinned to full commit SHAs, and
  `tests/lint.sh` rejects unpinned actions.
- Product identity now reports `0.4.0`, and the installer safely upgrades
  matching managed `0.3.0`, `0.2.0`, and `0.1.0` installations.

### Fixed

- Horizontal rules use the designed ornament with Pandoc 3.10, which emits
  `#divider()` instead of `#horizontalrule`.
- Headings stay on the page of the content they introduce, except before a table
  that needs its own landscape page.
- Typed arrows such as `->` keep their characters in prose instead of becoming
  symbols in fonts with contextual alternates.
- Headings marked `{.unnumbered}` no longer print a number.
- The running header rule no longer touches its text. The contents page shows a
  running header only when `header.text` is set, and its title no longer appears in
  the headers of later pages.

## [0.3.0] - 2026-08-10

### Added

- Profile-aware cover compositions that keep sparse, long, and multilingual
  metadata readable while preserving each profile's visual identity.
- Contextual running headers and footers with chapter-aware labels, document
  title fallbacks, page numbering, and explicit override controls.

### Changed

- Every profile cover now uses one faint, page-scale Fibonacci construction
  with tightly clipped outer geometry and no duplicate boxed signature.
- Cover pages honor configured paper and orientation, occupy a dedicated page,
  and suppress running furniture until the body begins.
- Profile-specific level-one heading bands preserve normal document flow near
  page boundaries.
- Product identity now reports `0.3.0`, and the installer safely upgrades
  matching managed `0.1.0` and `0.2.0` installations.

## [0.2.0] - 2026-07-28

### Added

- Reusable `md2pdf` agent skill with guided workflows for creating Markdown from
  scratch or adapting existing documents before rendering.
- Multi-agent skill installer, user documentation, and deterministic contract
  tests for Codex, OpenCode, Claude Code, and Gemini CLI.

### Changed

- Product identity and remote-image user agent now report `0.2.0` consistently.
- The product installer safely upgrades managed `0.1.0` installations while
  continuing to reject malformed or mismatched ownership evidence.

### Retained From 0.1.0

These user-visible improvements were delivered after the initial `0.1.0`
changelog entry but are already included in the published `v0.1.0` tag:

- Conversion stages are reported on stderr; quiet mode suppresses progress and
  the final success message without hiding warnings or errors.
- Temporary and reported output paths are normalized consistently on macOS.
- Generated PDFs omit automatic profile labels.
- Table layout avoids code overlap, moves path-dense tables to landscape, and
  wraps long code correctly when fallback fonts are used.

## [0.1.0] - 2026-07-14

### Added

- POSIX `md2pdf` CLI with atomic PDF publication and stable exit codes.
- General, Technical, Report, and Academic Typst profiles.
- Typed YAML metadata, English/Spanish labels, citations, semantic alerts, and
  confined local resources.
- Bounded HTTPS images with visible failure placeholders and documented network
  trust boundaries.
- User-local and custom-prefix installation with safe known-file uninstall.
- Linux and macOS CI using Pandoc 3.8, Typst 0.15.0, Poppler, and real PDF tests.
