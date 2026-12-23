#!/bin/sh

set -u
LC_ALL=C
export LC_ALL

ROOT=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
CLI=$ROOT/md2pdf
DATA=$ROOT/share/md2pdf
FIXTURES=$ROOT/tests/fixtures
tmp_parent=${TMPDIR:-/tmp}
while [ "$tmp_parent" != / ] && [ "${tmp_parent%/}" != "$tmp_parent" ]; do
  tmp_parent=${tmp_parent%/}
done
TMP_ROOT=$(mktemp -d "$tmp_parent/md2pdf-tests.XXXXXXXX") || exit 1
SOURCE=$TMP_ROOT/source
OUTPUT=$TMP_ROOT/output
mkdir -p "$SOURCE" "$OUTPUT"
cp -R "$FIXTURES/." "$SOURCE/"
unset MD2PDF_DATA_DIR

passed=0
failed=0
last_stdout=
last_stderr=

cleanup() {
  rm -rf "$TMP_ROOT"
}

signal_exit() {
  signal_status=$1
  trap - 0 HUP INT TERM
  cleanup
  exit "$signal_status"
}

trap cleanup 0
trap 'signal_exit 129' HUP
trap 'signal_exit 130' INT
trap 'signal_exit 143' TERM

pass() {
  passed=$((passed + 1))
  printf 'ok - %s\n' "$1"
}

fail() {
  failed=$((failed + 1))
  printf 'not ok - %s\n' "$1" >&2
  if [ -n "$last_stderr" ] && [ -s "$last_stderr" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      printf '  %s\n' "$line" >&2
    done < "$last_stderr"
  fi
}

run_status() {
  test_name=$1
  expected=$2
  shift 2
  command_id=$((passed + failed + 1))
  last_stdout=$TMP_ROOT/command-$command_id.stdout
  last_stderr=$TMP_ROOT/command-$command_id.stderr
  "$@" > "$last_stdout" 2> "$last_stderr"
  actual=$?
  if [ "$actual" -eq "$expected" ]; then
    pass "$test_name"
    return 0
  fi
  printf '  expected exit %s, received %s\n' "$expected" "$actual" >&2
  fail "$test_name"
  return 1
}

assert_contains() {
  test_name=$1
  needle=$2
  file=$3
  last_stderr=
  if grep -F "$needle" "$file" >/dev/null 2>&1; then
    pass "$test_name"
  else
    printf '  missing text: %s\n' "$needle" >&2
    fail "$test_name"
  fi
}

assert_not_contains() {
  test_name=$1
  needle=$2
  file=$3
  last_stderr=
  if grep -F "$needle" "$file" >/dev/null 2>&1; then
    printf '  unexpected text: %s\n' "$needle" >&2
    fail "$test_name"
  else
    pass "$test_name"
  fi
}

assert_absent() {
  test_name=$1
  file=$2
  last_stderr=
  if [ ! -e "$file" ]; then pass "$test_name"; else fail "$test_name"; fi
}

assert_empty() {
  test_name=$1
  file=$2
  last_stderr=
  if [ ! -s "$file" ]; then pass "$test_name"; else fail "$test_name"; fi
}

portable_mode() {
  if mode_result=$(stat -c '%a' "$1" 2>/dev/null); then
    printf '%s\n' "$mode_result"
    return 0
  fi
  stat -f '%Lp' "$1" 2>/dev/null
}

create_legacy_launcher() {
  awk '
    $0 == "VERSION=0.3.0" { print "VERSION=0.1.0"; next }
    /^INSTALL_SIGNATURE=/ {
      quote = sprintf("%c", 39)
      print "INSTALL_SIGNATURE=" quote "md2pdf-public-launcher-0.1.0" quote
      next
    }
    { print }
  ' "$CLI" > "$1" && chmod 755 "$1"
}

create_previous_launcher() {
  awk '
    $0 == "VERSION=0.3.0" { print "VERSION=0.2.0"; next }
    /^INSTALL_SIGNATURE=/ {
      quote = sprintf("%c", 39)
      print "INSTALL_SIGNATURE=" quote "md2pdf-public-launcher-0.2.0" quote
      next
    }
    { print }
  ' "$CLI" > "$1" && chmod 755 "$1"
}

for dependency in pandoc typst pdfinfo pdftotext pdftoppm pdftocairo pdffonts pdftohtml; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    printf 'missing test dependency: %s\n' "$dependency" >&2
    exit 99
  fi
done

if [ "${MD2PDF_TEST_NON_GIT_CHILD:-0}" = 1 ]; then
  run_status "non-Git copy launcher passes POSIX shell syntax" 0 sh -n "$CLI"
  if command -v git >/dev/null 2>&1 && \
     git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    last_stderr=
    fail "non-Git copy does not require a worktree"
  else
    pass "non-Git copy does not require a worktree"
  fi
  run_status "non-Git source copy performs a real asset conversion" 0 \
    "$CLI" "$SOURCE/local-svg.md" "$OUTPUT/non-git-local-svg.pdf"
  if [ -s "$OUTPUT/non-git-local-svg.pdf" ]; then
    pass "non-Git source copy resolves bundled runtime and local assets"
  else
    fail "non-Git source copy resolves bundled runtime and local assets"
  fi
  total=$((passed + failed))
  printf '%s tests passed; %s tests failed; %s total\n' "$passed" "$failed" "$total"
  [ "$failed" -eq 0 ]
  exit
fi

run_status "help exits successfully" 0 "$CLI" --help
assert_contains "help documents exit codes" "Exit codes:" "$last_stdout"
assert_contains "help documents quiet mode" \
  "Suppress progress and the final success message." "$last_stdout"

run_status "normal conversion reports progress" 0 \
  "$CLI" "$SOURCE/simple.md" "$OUTPUT/progress.pdf"
progress_stdout=$last_stdout
progress_stderr=$last_stderr
assert_contains "conversion stage is reported on stderr" \
  "Converting Markdown..." "$progress_stderr"
assert_contains "rendering stage is reported on stderr" \
  "Rendering PDF..." "$progress_stderr"
assert_contains "publication stage is reported on stderr" \
  "Publishing PDF..." "$progress_stderr"
progress_output_path=$(CDPATH= cd -P "$OUTPUT" && pwd -P)/progress.pdf
assert_contains "default success remains on stdout" \
  "PDF written to $progress_output_path" "$progress_stdout"
assert_not_contains "progress does not contaminate stdout" \
  "Converting Markdown..." "$progress_stdout"
assert_not_contains "success does not move to stderr" \
  "PDF written to" "$progress_stderr"

run_status "quiet conversion succeeds" 0 \
  "$CLI" --quiet "$SOURCE/simple.md" "$OUTPUT/quiet.pdf"
quiet_success_stderr=$last_stderr
assert_empty "quiet conversion suppresses the success line" "$last_stdout"
assert_not_contains "quiet conversion suppresses conversion progress" \
  "Converting Markdown..." "$quiet_success_stderr"
assert_not_contains "quiet conversion suppresses rendering progress" \
  "Rendering PDF..." "$quiet_success_stderr"
assert_not_contains "quiet conversion suppresses publication progress" \
  "Publishing PDF..." "$quiet_success_stderr"

run_status "quiet conversion preserves warnings" 0 \
  "$CLI" -q "$SOURCE/remote-http.md" "$OUTPUT/quiet-warning.pdf"
quiet_warning_stderr=$last_stderr
assert_contains "quiet mode leaves warnings visible" \
  "only HTTPS remote images are permitted (received http)" "$quiet_warning_stderr"
assert_not_contains "quiet warning output excludes progress" \
  "Converting Markdown..." "$quiet_warning_stderr"

run_status "quiet conversion preserves errors" 4 \
  "$CLI" -q "$SOURCE/invalid-metadata.md" "$OUTPUT/quiet-error.pdf"
quiet_error_stderr=$last_stderr
assert_contains "quiet mode leaves errors visible" \
  "md2pdf: toc must be a boolean" "$quiet_error_stderr"
assert_not_contains "quiet error output excludes progress" \
  "Converting Markdown..." "$quiet_error_stderr"

if [ "${MD2PDF_TEST_PROGRESS_ONLY:-0}" = 1 ]; then
  total=$((passed + failed))
  printf '%s tests passed; %s tests failed; %s total\n' "$passed" "$failed" "$total"
  [ "$failed" -eq 0 ]
  exit
fi

run_status "version exits successfully" 0 "$CLI" --version
assert_contains "version is stable" "md2pdf 0.3.0" "$last_stdout"
run_status "unknown option is rejected" 2 "$CLI" --unknown
assert_contains "unknown option diagnostic is stable" "md2pdf: unknown option: --unknown" "$last_stderr"
run_status "invalid profile is rejected" 2 "$CLI" --profile invalid "$SOURCE/simple.md"
run_status "unknown YAML profile is rejected" 4 \
  "$CLI" "$SOURCE/invalid-yaml-profile.md" "$OUTPUT/invalid-profile.pdf"
assert_contains "unknown YAML profile diagnostic is stable" \
  "md2pdf: md2pdf.profile has unknown profile 'unknown'" "$last_stderr"
run_status "invalid metadata type is rejected" 4 \
  "$CLI" "$SOURCE/invalid-metadata.md" "$OUTPUT/invalid-metadata.pdf"
assert_contains "invalid metadata type diagnostic is stable" \
  "md2pdf: toc must be a boolean" "$last_stderr"
run_status "unsupported page value is rejected" 4 \
  "$CLI" "$SOURCE/invalid-page-value.md" "$OUTPUT/invalid-page.pdf"
assert_contains "unsupported page value diagnostic is clear" \
  "md2pdf: md2pdf.page.paper has unsupported value 'tabloid'" "$last_stderr"
run_status "unknown structure key is rejected" 4 \
  "$CLI" "$SOURCE/invalid-header-key.md" "$OUTPUT/invalid-header.pdf"
assert_contains "unknown structure key diagnostic is clear" \
  "md2pdf: md2pdf.header contains unknown key 'color'" "$last_stderr"

run_status "default output invocation succeeds" 0 "$CLI" "$SOURCE/simple.md"
if [ -s "$SOURCE/simple.pdf" ]; then pass "default output is beside input"; else fail "default output is beside input"; fi
rm -f "$SOURCE/simple.pdf"

run_status "legacy positional output succeeds" 0 \
  "$CLI" "$SOURCE/simple.md" "$OUTPUT/legacy.pdf"
if [ -s "$OUTPUT/legacy.pdf" ]; then pass "legacy output is published"; else fail "legacy output is published"; fi
run_status "explicit output succeeds" 0 \
  "$CLI" -o "$OUTPUT/explicit.pdf" "$SOURCE/simple.md"
if [ -s "$OUTPUT/explicit.pdf" ]; then pass "explicit output is published"; else fail "explicit output is published"; fi
run_status "mixed output forms are rejected" 2 \
  "$CLI" -o "$OUTPUT/one.pdf" "$SOURCE/simple.md" "$OUTPUT/two.pdf"
run_status "missing output parent is rejected" 3 \
  "$CLI" "$SOURCE/simple.md" "$OUTPUT/missing/result.pdf"
run_status "identical canonical paths are rejected" 3 \
  "$CLI" "$SOURCE/simple.md" "$SOURCE/../source/simple.md"

ln "$SOURCE/simple.md" "$OUTPUT/simple-hardlink.pdf"
run_status "hard-linked output is rejected as the input file" 3 \
  "$CLI" "$SOURCE/simple.md" "$OUTPUT/simple-hardlink.pdf"
assert_contains "hard-link diagnostic is stable" \
  "md2pdf: input and output must be different files" "$last_stderr"
rm -f "$OUTPUT/simple-hardlink.pdf"

ln -s "$SOURCE/simple.md" "$OUTPUT/simple-symlink.pdf"
run_status "symlinked output is rejected as the input file" 3 \
  "$CLI" "$SOURCE/simple.md" "$OUTPUT/simple-symlink.pdf"
rm -f "$OUTPUT/simple-symlink.pdf"

bsd_bin=$TMP_ROOT/bsd-stat-bin
mkdir -p "$bsd_bin"
cp "$SOURCE/bsd-stat" "$bsd_bin/stat"
chmod +x "$bsd_bin/stat"
ln "$SOURCE/simple.md" "$OUTPUT/bsd-hardlink.pdf"
run_status "BSD stat fallback retains hard-link protection" 3 \
  env PATH="$bsd_bin:$PATH" MD2PDF_REAL_STAT="$(command -v stat)" \
    "$CLI" "$SOURCE/simple.md" "$OUTPUT/bsd-hardlink.pdf"
rm -f "$OUTPUT/bsd-hardlink.pdf"

dep_bin=$TMP_ROOT/dependency-bin
mkdir -p "$dep_bin"
for utility in dirname basename realpath; do
  utility_path=$(command -v "$utility")
  ln -s "$utility_path" "$dep_bin/$utility"
done
ln -s "$(command -v pandoc)" "$dep_bin/pandoc"
run_status "missing Typst dependency is rejected" 5 \
  env PATH="$dep_bin" MD2PDF_DATA_DIR="$DATA" "$CLI" \
    "$SOURCE/simple.md" "$OUTPUT/no-typst.pdf"
assert_contains "missing dependency diagnostic is stable" \
  "md2pdf: required dependency not found: typst" "$last_stderr"

xdg_home=$TMP_ROOT/xdg-data
detached_bin=$TMP_ROOT/detached-bin
mkdir -p "$xdg_home" "$detached_bin"
cp -R "$DATA" "$xdg_home/md2pdf"
cp "$CLI" "$detached_bin/md2pdf"
run_status "XDG data lookup supports detached launcher" 0 \
  env XDG_DATA_HOME="$xdg_home" "$detached_bin/md2pdf" \
    "$SOURCE/simple.md" "$OUTPUT/xdg.pdf"
if [ -s "$OUTPUT/xdg.pdf" ]; then pass "XDG lookup publishes PDF"; else fail "XDG lookup publishes PDF"; fi

fallback_root=$TMP_ROOT/data-fallback
mkdir -p "$fallback_root/bin/share/md2pdf/filters" "$fallback_root/share"
cp "$CLI" "$fallback_root/bin/md2pdf"
cp "$DATA/filters/runtime.lua" "$fallback_root/bin/share/md2pdf/filters/runtime.lua"
cp -R "$DATA" "$fallback_root/share/md2pdf"
run_status "data lookup skips an incomplete early candidate" 0 \
  "$fallback_root/bin/md2pdf" "$SOURCE/simple.md" "$OUTPUT/data-fallback.pdf"
if [ -s "$OUTPUT/data-fallback.pdf" ]; then
  pass "later complete data installation publishes PDF"
else
  fail "later complete data installation publishes PDF"
fi

run_status "CLI profile overrides YAML profile" 0 \
  "$CLI" --profile technical "$SOURCE/profile-override.md" "$OUTPUT/profile.pdf"
pdfinfo "$OUTPUT/profile.pdf" > "$TMP_ROOT/profile.info"
assert_contains "normalized CLI profile reaches PDF metadata" \
  "profile-technical" "$TMP_ROOT/profile.info"

for profile in general technical report academic; do
  profile_pdf=$OUTPUT/profile-$profile.pdf
  profile_text=$TMP_ROOT/profile-$profile.txt
  profile_info=$TMP_ROOT/profile-$profile.info
  run_status "$profile profile reference conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$SOURCE/profile-reference.md" "$profile_pdf"
  pdfinfo "$profile_pdf" > "$profile_info"
  pdftotext "$profile_pdf" "$profile_text"
  profile_last_page_text=$TMP_ROOT/profile-$profile-last-page.txt
  assert_contains "$profile identity reaches PDF metadata" \
    "profile-$profile" "$profile_info"
  profile_pages=$(awk '/^Pages:/ { print $2 }' "$profile_info")
  if [ "$profile_pages" -ge 2 ]; then
    pass "$profile profile has representative front and body pages"
  else
    fail "$profile profile has representative front and body pages"
  fi
  pdftotext -f "$profile_pages" -l "$profile_pages" \
    "$profile_pdf" "$profile_last_page_text"
  assert_contains "$profile cover retains its title" \
    "Profile Reference" "$profile_text"
  assert_contains "$profile cover retains multilingual title content" \
    "中文排版测试" "$profile_text"
  assert_contains "$profile cover retains its subtitle" \
    "One source, four document systems" "$profile_text"
  assert_contains "$profile output retains its author" \
    "Ada Example" "$profile_text"
  assert_contains "$profile output retains its date" \
    "2026-07-14" "$profile_text"
  case $profile in
    general|report) last_page_chapter="Normal Flow Marker" ;;
    technical|academic) last_page_chapter="Boundary Flow Marker" ;;
  esac
  assert_contains "$profile last-page header uses chapter context" \
    "$last_page_chapter" "$profile_last_page_text"
  assert_contains "$profile last page retains page numbering" \
    "$profile_pages" "$profile_last_page_text"
  for automatic_profile_label in TECHNICAL REPORT ACADEMIC TÉCNICO INFORME ACADÉMICO; do
    assert_not_contains "$profile omits automatic $automatic_profile_label labels" \
      "$automatic_profile_label" "$profile_text"
  done
  profile_bytes=$(wc -c < "$profile_pdf")
  if [ "$profile_bytes" -gt 30000 ]; then
    pass "$profile profile PDF has substantive rendered size"
  else
    fail "$profile profile PDF has substantive rendered size"
  fi
  run_status "$profile cover page rasterizes" 0 \
    pdftoppm -f 1 -singlefile -png -r 72 "$profile_pdf" "$TMP_ROOT/profile-$profile-cover"
  profile_cover_svg=$TMP_ROOT/profile-$profile-cover.svg
  profile_cover_bbox=$TMP_ROOT/profile-$profile-cover.html
  run_status "$profile cover exports page-scale vector geometry" 0 \
    pdftocairo -svg -f 1 -l 1 "$profile_pdf" "$profile_cover_svg"
  pdftotext -f 1 -l 1 -bbox "$profile_pdf" "$profile_cover_bbox"
  # The last row and column may hold only part of a pixel, so skip them.
  pdftoppm -f 1 -singlefile -r 36 -gray "$profile_pdf" "$TMP_ROOT/profile-$profile-edges"
  if od -An -v -tu1 "$TMP_ROOT/profile-$profile-edges.pgm" | awk '
    { for (field = 1; field <= NF; field++) byte[++count] = $field }
    END {
      for (i = 4; byte[i] != 32; i++) width = width * 10 + byte[i] - 48
      for (i++; byte[i] != 10; i++) height = height * 10 + byte[i] - 48
      start = i + 5
      for (row = 0; row < height - 1; row++)
        for (column = 0; column < width - 1; column++)
          if ((row == 0 || row == height - 2 || column == 0 || column == width - 2) &&
              byte[start + row * width + column] > 250) bad = 1
      exit bad || width < 100
    }
  '; then
    pass "$profile cover color reaches every edge of the sheet"
  else
    fail "$profile cover color reaches every edge of the sheet"
  fi
  if awk -F'"' -v profile="$profile" '
    FNR == NR {
      if (/>Profile<\/word>/) title_top = $4
      if (/>One<\/word>/) subtitle_top = $4
      next
    }
    /<path fill="none"/ {
      curved = / d="[^"]* C /
      if ($4 > 0.89 && $4 < 0.91 && curved) ribbon++
      if ($4 > 0.79 && $4 < 0.81 && /stroke="rgb\(100%, 100%, 100%\)"/) layers++
      if ($4 > 2.19 && $4 < 2.21) {
        series++
        match($0, / d="[^"]*"/)
        points = split(substr($0, RSTART + 4, RLENGTH - 5), point, " ")
        for (i = 1; i <= points; i++) if (point[i] ~ /^[ML]$/) {
          if (first == "") first = point[i + 1]
          last = point[i + 1]
        }
      }
      if ($4 > 0.99 && $4 < 1.01) {
        match($0, /matrix\([^)]*\)/)
        fields = split(substr($0, RSTART + 7, RLENGTH - 8), matrix, /, */)
        rule[++rules] = matrix[fields]
      }
    }
    / C / && !/<path d=/ { curves++ }
    /fill="rgb\(70.19/ { marks++ }
    END {
      if (profile == "general") exit ribbon != 46
      if (profile == "technical") exit marks != 36
      if (profile == "report") exit !(layers == 13 && series == 1 && first < 0.1 && last > 595)
      exit !(rules == 2 && rule[1] < title_top && rule[2] > title_top && rule[2] < subtitle_top && !curves)
    }
  ' "$profile_cover_bbox" "$profile_cover_svg"; then
    pass "$profile cover shows its own artwork"
  else
    fail "$profile cover shows its own artwork"
  fi
  if awk -F'"' '
    /<page / { width=$2; height=$4 }
    /<word / && ($2 < 0 || $4 < 0 || $6 > width || $8 > height) { overflow=1 }
    END { exit overflow }
  ' "$profile_cover_bbox"; then
    pass "$profile cover metadata remains inside the page"
  else
    fail "$profile cover metadata remains inside the page"
  fi
  case $profile in
    academic) profile_body_page=2 ;;
    *) profile_body_page=3 ;;
  esac
  run_status "$profile body page rasterizes" 0 \
    pdftoppm -f "$profile_body_page" -singlefile -png -r 72 \
      "$profile_pdf" "$TMP_ROOT/profile-$profile-body"
  pdftotext -f "$profile_body_page" -l "$profile_body_page" -bbox \
    "$profile_pdf" "$TMP_ROOT/profile-$profile-body.html"
  if awk -F'"' '/<word / && />Architecture<\/word>/ { if ($4 < 70) found=1 } END { exit !found }' \
      "$TMP_ROOT/profile-$profile-body.html"; then
    pass "$profile current-page heading supplies the running header"
  else
    fail "$profile current-page heading supplies the running header"
  fi
  if awk -F'"' -v number="$profile_body_page" '
    /<page / { width=$2; height=$4 }
    $0 ~ ">" number "<\\/word>" && $4 > height - 70 && $2 < width / 2 { found=1 }
    END { exit !found }
  ' "$TMP_ROOT/profile-$profile-body.html"; then
    pass "$profile page number occupies the left footer zone"
  else
    fail "$profile page number occupies the left footer zone"
  fi
  if awk -F'"' '
    /<page / { width=$2; height=$4 }
    /<word / && />Ελληνικά<\/word>/ && $4 > height - 70 && $2 > width / 2 { found=1 }
    END { exit !found }
  ' "$TMP_ROOT/profile-$profile-body.html"; then
    pass "$profile document title occupies the right footer zone"
  else
    fail "$profile document title occupies the right footer zone"
  fi
  case $profile in
    general)
      heading_inset=76
      ;;
    technical)
      heading_inset=56
      ;;
    report)
      heading_inset=85
      ;;
    academic)
      heading_inset=74
      ;;
  esac
  if awk -F'"' -v minimum="$heading_inset" '
      /<word / && />Architecture<\/word>/ && $4 > 70 && $2 > minimum { found=1 }
      END { exit !found }
    ' "$TMP_ROOT/profile-$profile-body.html"; then
    pass "$profile level-one band has its profile-aware inset"
  else
    fail "$profile level-one band has its profile-aware inset"
  fi
  boundary_page=0
  page_probe=$profile_body_page
  while [ "$page_probe" -le "$profile_pages" ]; do
    page_probe_text=$TMP_ROOT/profile-$profile-page-$page_probe.txt
    pdftotext -f "$page_probe" -l "$page_probe" "$profile_pdf" "$page_probe_text"
    if grep -F "Boundary Flow Marker" "$page_probe_text" >/dev/null 2>&1 && \
       grep -F "BOUNDARY_FLOW_MARKER" "$page_probe_text" >/dev/null 2>&1; then
      boundary_page=$page_probe
      break
    fi
    page_probe=$((page_probe + 1))
  done
  if [ "$boundary_page" -gt 0 ]; then
    pass "$profile boundary heading follows ordinary pagination with its content"
  else
    fail "$profile boundary heading follows ordinary pagination with its content"
  fi
  if grep -F "Architecture" "$TMP_ROOT/profile-$profile-page-$profile_body_page.txt" >/dev/null 2>&1 && \
     grep -F "Verification" "$TMP_ROOT/profile-$profile-page-$profile_body_page.txt" >/dev/null 2>&1; then
    pass "$profile level-one headings do not force chapter page breaks"
  else
    fail "$profile level-one headings do not force chapter page breaks"
  fi
  case $profile in
    general)
      assert_contains "General keeps balanced cover identity" "Profile Reference" "$profile_text"
      ;;
    technical)
      assert_contains "Technical footer uses document-title semantics" \
        "Profile Reference" "$profile_last_page_text"
      assert_contains "Technical numbers sections by default" "1 Architecture" "$profile_text"
      ;;
    report)
      assert_contains "Report footer uses document-title semantics" \
        "Profile Reference" "$profile_last_page_text"
      assert_contains "Report numbers sections by default" "1 Architecture" "$profile_text"
      ;;
    academic)
      assert_contains "Academic footer uses document-title semantics" \
        "Profile Reference" "$profile_last_page_text"
      assert_contains "Academic numbers equations by default" "(1)" "$profile_text"
      ;;
  esac
done

cat > "$SOURCE/contextual-furniture.md" <<'EOF'
---
title: Contextual Furniture
md2pdf:
  cover: false
  toc: false
---

# Context Chapter

EOF
context_line=1
while [ "$context_line" -le 42 ]; do
  printf '%s\n\n' \
    "CONTEXT_FLOW_$context_line keeps chapter context observable across ordinary page flow without a forced chapter break." \
    >> "$SOURCE/contextual-furniture.md"
  context_line=$((context_line + 1))
done
run_status "contextual furniture fixture renders" 0 \
  "$CLI" "$SOURCE/contextual-furniture.md" "$OUTPUT/contextual-furniture.pdf"
pdfinfo "$OUTPUT/contextual-furniture.pdf" > "$TMP_ROOT/contextual-furniture.info"
context_pages=$(awk '/^Pages:/ { print $2 }' "$TMP_ROOT/contextual-furniture.info")
if [ "$context_pages" -ge 2 ]; then
  pass "contextual furniture spans multiple ordinary-flow pages"
else
  fail "contextual furniture spans multiple ordinary-flow pages"
fi
pdftotext -f "$context_pages" -l "$context_pages" -bbox \
  "$OUTPUT/contextual-furniture.pdf" "$TMP_ROOT/contextual-furniture-last.html"
if awk -F'"' '/<word / && />Context<\/word>/ { if ($4 < 70) found=1 } END { exit !found }' \
    "$TMP_ROOT/contextual-furniture-last.html"; then
  pass "latest earlier level-one heading supplies the running header"
else
  fail "latest earlier level-one heading supplies the running header"
fi

cat > "$SOURCE/title-fallback.md" <<'EOF'
---
title: Title Fallback Sentinel
md2pdf:
  cover: false
  toc: false
---

Body content without a level-one heading keeps the document-title fallback.
EOF
run_status "title fallback fixture renders" 0 \
  "$CLI" "$SOURCE/title-fallback.md" "$OUTPUT/title-fallback.pdf"
pdftotext -f 1 -l 1 -bbox "$OUTPUT/title-fallback.pdf" "$TMP_ROOT/title-fallback.html"
if awk -F'"' '/<word / && />Fallback<\/word>/ { if ($4 < 70) found=1 } END { exit !found }' \
    "$TMP_ROOT/title-fallback.html"; then
  pass "document title supplies the header without chapter context"
else
  fail "document title supplies the header without chapter context"
fi

awk '$1 != "title:" { print }' "$SOURCE/profile-reference.md" \
  > "$SOURCE/profile-reference-omitted-title.md"
awk '$1 == "title:" { print "title: Document"; next } { print }' \
  "$SOURCE/profile-reference.md" > "$SOURCE/profile-reference-explicit-document.md"

for title_case in omitted-title explicit-document; do
  title_fixture=$SOURCE/profile-reference-$title_case.md
  for profile in general technical report academic; do
    title_pdf=$OUTPUT/profile-$title_case-$profile.pdf
    title_text=$TMP_ROOT/profile-$title_case-$profile.txt
    title_page=$TMP_ROOT/profile-$title_case-$profile-page-1.txt
    run_status "$profile $title_case provenance conversion succeeds" 0 \
      "$CLI" --profile "$profile" "$title_fixture" "$title_pdf"
    pdfinfo "$title_pdf" > "$TMP_ROOT/profile-$title_case-$profile.info"
    pdftotext "$title_pdf" "$title_text"
    pdftotext -f 1 -l 1 "$title_pdf" "$title_page"
    title_pages=$(awk '/^Pages:/ { print $2 }' \
      "$TMP_ROOT/profile-$title_case-$profile.info")
    if [ "$title_pages" -ge 2 ]; then
      pass "$profile $title_case has a dedicated cover page"
    else
      fail "$profile $title_case has a dedicated cover page"
    fi
  assert_contains "$profile $title_case retains the long subtitle" \
      "One source, four document systems" "$title_page"
    assert_contains "$profile $title_case retains the body marker" \
      "NORMAL_FLOW_MARKER" "$title_text"
    assert_not_contains "$profile $title_case keeps body text off the cover" \
      "NORMAL_FLOW_MARKER" "$title_page"
    if [ "$title_case" = omitted-title ]; then
      assert_not_contains "$profile omits the normalized title from the cover" \
        "Document" "$title_page"
    else
      assert_contains "$profile preserves an explicit Document title" \
        "Document" "$title_page"
    fi
  done
done

for profile in general technical report academic; do
  sparse_pdf=$OUTPUT/cover-sparse-$profile.pdf
  sparse_info=$TMP_ROOT/cover-sparse-$profile.info
  sparse_text=$TMP_ROOT/cover-sparse-$profile.txt
  sparse_page=$TMP_ROOT/cover-sparse-$profile-page-1.txt
  run_status "$profile sparse configured cover conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$SOURCE/cover-sparse.md" "$sparse_pdf"
  pdfinfo "$sparse_pdf" > "$sparse_info"
  pdftotext "$sparse_pdf" "$sparse_text"
  pdftotext -f 1 -l 1 "$sparse_pdf" "$sparse_page"
  sparse_pages=$(awk '/^Pages:/ { print $2 }' "$sparse_info")
  if [ "$sparse_pages" -ge 2 ]; then
    pass "$profile sparse cover is a dedicated page"
  else
    fail "$profile sparse cover is a dedicated page"
  fi
  if awk '/^Page size:/ { exit !($3 > $5) }' "$sparse_info"; then
    pass "$profile sparse cover honors configured landscape orientation"
  else
    fail "$profile sparse cover honors configured landscape orientation"
  fi
  assert_contains "$profile sparse cover retains its title" \
    "Sparse Cover" "$sparse_page"
  assert_not_contains "$profile sparse cover omits body content" \
    "SPARSE_BODY_MARKER" "$sparse_page"
  assert_not_contains "$profile sparse cover omits header furniture" \
    "SPARSE_HEADER_SENTINEL" "$sparse_page"
  assert_not_contains "$profile sparse cover omits footer furniture" \
    "SPARSE_FOOTER_SENTINEL" "$sparse_page"
  assert_contains "$profile sparse body retains its marker" \
    "SPARSE_BODY_MARKER" "$sparse_text"
done

for profile_pair in \
  'general technical' \
  'general report' \
  'general academic' \
  'technical report' \
  'technical academic' \
  'report academic'
do
  # shellcheck disable=SC2086 # Split the pair into two profile names.
  set -- $profile_pair
  left_profile=$1
  right_profile=$2
  for page_kind in cover body; do
    if cmp "$TMP_ROOT/profile-$left_profile-$page_kind.png" \
        "$TMP_ROOT/profile-$right_profile-$page_kind.png" >/dev/null 2>&1; then
      fail "$left_profile and $right_profile $page_kind pages are visually distinct"
    else
      pass "$left_profile and $right_profile $page_kind pages are visually distinct"
    fi
  done
done

for profile in general technical report academic; do
  run_status "$profile honors YAML structure overrides after CLI profile selection" 0 \
    "$CLI" --profile "$profile" "$SOURCE/structure-overrides.md" \
      "$OUTPUT/structure-$profile.pdf"
  pdfinfo "$OUTPUT/structure-$profile.pdf" > "$TMP_ROOT/structure-$profile.info"
  pdftotext "$OUTPUT/structure-$profile.pdf" "$TMP_ROOT/structure-$profile.txt"
  pdftotext -bbox "$OUTPUT/structure-$profile.pdf" "$TMP_ROOT/structure-$profile.html"
  structure_pages=$(awk '/^Pages:/ { print $2 }' "$TMP_ROOT/structure-$profile.info")
  if [ "$structure_pages" -eq 1 ]; then
    pass "$profile honors cover and TOC disable overrides"
  else
    fail "$profile honors cover and TOC disable overrides"
  fi
  if awk '/^Page size:/ { exit !($3 > $5) }' "$TMP_ROOT/structure-$profile.info"; then
    pass "$profile honors landscape paper override"
  else
    fail "$profile honors landscape paper override"
  fi
  assert_not_contains "$profile keeps TOC disabled" "Contents" "$TMP_ROOT/structure-$profile.txt"
  assert_not_contains "$profile keeps section numbering disabled" \
    "1 Override heading" "$TMP_ROOT/structure-$profile.txt"
  assert_not_contains "$profile keeps default profile header disabled" \
    " · Structure Overrides" "$TMP_ROOT/structure-$profile.txt"
  if awk -F'"' '
      /<page / { height=$4 }
      /<word / && />Override<\/word>/ && $4 < 70 { found=1 }
      /<word / && $4 > height - 70 &&
        (/>1<\/word>/ || />Structure<\/word>/ || />Overrides<\/word>/) { found=1 }
      END { exit found }
    ' "$TMP_ROOT/structure-$profile.html"; then
    pass "$profile disabled furniture excludes header and footer output zones"
  else
    fail "$profile disabled furniture excludes header and footer output zones"
  fi
  if awk -F'"' '/>Override</ { found=1; ok=($2 >= 70 && $2 <= 100); exit } END { exit !(found && ok) }' \
      "$TMP_ROOT/structure-$profile.html"; then
    pass "$profile honors one-inch margin override"
  else
    fail "$profile honors one-inch margin override"
  fi

  run_status "$profile honors YAML TOC depth override" 0 \
    "$CLI" --profile "$profile" "$SOURCE/toc-depth-override.md" \
      "$OUTPUT/toc-depth-$profile.pdf"
  pdftotext -f 1 -l 1 "$OUTPUT/toc-depth-$profile.pdf" "$TMP_ROOT/toc-depth-$profile.txt"
  assert_contains "$profile TOC includes level-one heading" \
    "Top-level entry" "$TMP_ROOT/toc-depth-$profile.txt"
  assert_not_contains "$profile TOC excludes level-two heading at depth one" \
    "Nested entry" "$TMP_ROOT/toc-depth-$profile.txt"
done

run_status "complex typed YAML succeeds" 0 \
  "$CLI" "$SOURCE/complex.md" "$OUTPUT/complex.pdf"
pdftotext "$OUTPUT/complex.pdf" "$TMP_ROOT/complex.txt"
tr '\n' ' ' < "$TMP_ROOT/complex.txt" > "$TMP_ROOT/complex.joined.txt"
assert_contains "quoted title word survives" "Quoted" "$TMP_ROOT/complex.txt"
# shellcheck disable=SC1003 # The expected text ends with a literal backslash.
assert_contains "title backslash survives" 'with a \' "$TMP_ROOT/complex.joined.txt"
assert_contains "title backslash word survives" "backslash" "$TMP_ROOT/complex.txt"
assert_contains "structured author name survives" "Ada Lovelace" "$TMP_ROOT/complex.txt"
assert_contains "structured affiliation list survives" \
  "Analytical Society; Computing Group" "$TMP_ROOT/complex.joined.txt"
assert_contains "author list survives" "Grace Hopper" "$TMP_ROOT/complex.txt"
assert_not_contains "top-level false TOC is honored" "Contents" "$TMP_ROOT/complex.txt"
pdfinfo "$OUTPUT/complex.pdf" > "$TMP_ROOT/complex.info"
complex_pages=$(awk '/^Pages:/ { print $2 }' "$TMP_ROOT/complex.info")
pdftotext -f "$complex_pages" -l "$complex_pages" -bbox \
  "$OUTPUT/complex.pdf" "$TMP_ROOT/complex-last.html"
if awk -F'"' '/<word / && />Running<\/word>/ { if ($4 < 70) found=1 } END { exit !found }' \
    "$TMP_ROOT/complex-last.html"; then
  pass "explicit header text remains in the header zone"
else
  fail "explicit header text remains in the header zone"
fi
if awk -F'"' '
    /<page / { width=$2; height=$4 }
    /<word / && />Footer<\/word>/ && $4 > height - 70 && $2 > width / 2 { found=1 }
    END { exit !found }
  ' "$TMP_ROOT/complex-last.html"; then
  pass "explicit footer text remains in the right footer zone"
else
  fail "explicit footer text remains in the right footer zone"
fi
if awk -F'"' -v number="$complex_pages" '
    /<page / { width=$2; height=$4 }
    $0 ~ ">" number "<\\/word>" && $4 > height - 70 && $2 < width / 2 { found=1 }
    END { exit !found }
  ' "$TMP_ROOT/complex-last.html"; then
  pass "explicit numbering remains in the left footer zone"
else
  fail "explicit numbering remains in the left footer zone"
fi
sed 's/numbering: true/numbering: false/' "$SOURCE/complex.md" \
  > "$SOURCE/complex-no-numbering.md"
run_status "footer numbering disable fixture succeeds" 0 \
  "$CLI" "$SOURCE/complex-no-numbering.md" "$OUTPUT/complex-no-numbering.pdf"
pdfinfo "$OUTPUT/complex-no-numbering.pdf" > "$TMP_ROOT/complex-no-numbering.info"
complex_no_number_pages=$(awk '/^Pages:/ { print $2 }' "$TMP_ROOT/complex-no-numbering.info")
pdftotext -f "$complex_no_number_pages" -l "$complex_no_number_pages" -bbox \
  "$OUTPUT/complex-no-numbering.pdf" "$TMP_ROOT/complex-no-numbering-last.html"
if awk -F'"' -v number="$complex_no_number_pages" '
    /<page / { height=$4 }
    $0 ~ ">" number "<\\/word>" && $4 > height - 70 { found=1 }
    END { exit found }
  ' "$TMP_ROOT/complex-no-numbering-last.html"; then
  pass "disabled footer numbering stays absent"
else
  fail "disabled footer numbering stays absent"
fi
assert_contains "author email is retained in intentional PDF metadata" \
  "author-email:ada@example.test" "$TMP_ROOT/complex.info"

run_status "quoted and backslashed metadata succeeds" 0 \
  "$CLI" "$SOURCE/metadata-special.md" "$OUTPUT/metadata-special.pdf"
pdftotext "$OUTPUT/metadata-special.pdf" "$TMP_ROOT/metadata-special.txt"
assert_contains "quoted title content is preserved" "Quoted" "$TMP_ROOT/metadata-special.txt"
assert_contains "quoted title backslash is preserved" '\ Path' "$TMP_ROOT/metadata-special.txt"
assert_contains "multiline subtitle first line survives" \
  "First subtitle line" "$TMP_ROOT/metadata-special.txt"
assert_contains "multiline subtitle second line survives" \
  "Second subtitle line" "$TMP_ROOT/metadata-special.txt"

run_status "academic citation and bibliography conversion succeeds" 0 \
  "$CLI" "$SOURCE/academic-citation.md" "$OUTPUT/academic-citation.pdf"
pdftotext "$OUTPUT/academic-citation.pdf" "$TMP_ROOT/academic-citation.txt"
assert_contains "custom CSL formats first citation" "[1]" "$TMP_ROOT/academic-citation.txt"
assert_contains "bibliography receives English localized heading" \
  "References" "$TMP_ROOT/academic-citation.txt"
assert_contains "first bibliography record is rendered" \
  "Lamport, Leslie" "$TMP_ROOT/academic-citation.txt"
assert_contains "second bibliography record is rendered" \
  "Pandoc user’s guide" "$TMP_ROOT/academic-citation.txt"
assert_contains "academic display equation is numbered" "(1)" "$TMP_ROOT/academic-citation.txt"

run_status "missing bibliography fails critically" 4 \
  "$CLI" "$SOURCE/missing-bibliography.md" "$OUTPUT/missing-bibliography.pdf"
assert_contains "missing bibliography diagnostic is clear" \
  "md2pdf: bibliography is missing or unreadable: assets/does-not-exist.bib" "$last_stderr"
assert_absent "missing bibliography publishes no PDF" "$OUTPUT/missing-bibliography.pdf"

run_status "invalid bibliography fails critically" 4 \
  "$CLI" "$SOURCE/invalid-bibliography.md" "$OUTPUT/invalid-bibliography.pdf"
assert_contains "invalid bibliography diagnostic is clear" \
  "md2pdf: bibliography is invalid: assets/invalid.bib" "$last_stderr"
assert_absent "invalid bibliography publishes no PDF" "$OUTPUT/invalid-bibliography.pdf"

run_status "unresolved citation fails critically" 4 \
  "$CLI" "$SOURCE/unresolved-citation.md" "$OUTPUT/unresolved-citation.pdf"
assert_contains "unresolved citation diagnostic names the key" \
  "md2pdf: unresolved citation: @missing-key" "$last_stderr"
assert_absent "unresolved citation publishes no PDF" "$OUTPUT/unresolved-citation.pdf"

cp "$SOURCE/assets/references.bib" "$TMP_ROOT/outside.bib"
printf '%s\n' \
  '---' \
  'title: Escaping Bibliography' \
  'bibliography: ../outside.bib' \
  'md2pdf:' \
  '  cover: false' \
  '  toc: false' \
  '---' \
  'Escaping citation [@lamport1994].' > "$SOURCE/escaping-bibliography.md"
run_status "escaping bibliography path is rejected" 4 \
  "$CLI" "$SOURCE/escaping-bibliography.md" "$OUTPUT/escaping-bibliography.pdf"
assert_contains "escaping bibliography diagnostic is clear" \
  "md2pdf: bibliography path escapes the source directory: ../outside.bib" "$last_stderr"

ln -s "$TMP_ROOT/outside.bib" "$SOURCE/assets/linked.bib"
printf '%s\n' \
  '---' \
  'title: Linked Bibliography' \
  'bibliography: assets/linked.bib' \
  'md2pdf:' \
  '  cover: false' \
  '  toc: false' \
  '---' \
  'Linked citation [@lamport1994].' > "$SOURCE/linked-bibliography.md"
run_status "symlinked bibliography path is rejected" 4 \
  "$CLI" "$SOURCE/linked-bibliography.md" "$OUTPUT/linked-bibliography.pdf"
assert_contains "symlinked bibliography diagnostic is clear" \
  "md2pdf: bibliography path traverses a symbolic link: assets/linked.bib" "$last_stderr"

printf '%s\n' \
  '---' \
  'title: Typed Bibliography' \
  'bibliography:' \
  '  path: assets/references.bib' \
  'md2pdf:' \
  '  cover: false' \
  '  toc: false' \
  '---' \
  'Wrong type.' > "$SOURCE/typed-bibliography.md"
run_status "bibliography mapping type is rejected" 4 \
  "$CLI" "$SOURCE/typed-bibliography.md" "$OUTPUT/typed-bibliography.pdf"
assert_contains "bibliography type diagnostic is clear" \
  "md2pdf: bibliography must be a string or list of strings" "$last_stderr"

run_status "local SVG conversion succeeds" 0 \
  "$CLI" "$SOURCE/local-svg.md" "$OUTPUT/local-svg.pdf"
run_status "local SVG page rasterizes" 0 \
  pdftoppm -f 1 -singlefile -png -r 72 "$OUTPUT/local-svg.pdf" "$TMP_ROOT/local-svg"
if [ -s "$TMP_ROOT/local-svg.png" ]; then pass "local SVG is rendered"; else fail "local SVG is rendered"; fi

image_source=$TMP_ROOT/image-policy
outside_assets=$TMP_ROOT/outside-assets
mkdir -p "$image_source/assets/nested" "$outside_assets"
cp "$SOURCE/assets/mark.svg" "$image_source/assets/nested/mark.svg"
special_image='image space;$&.svg'
cp "$SOURCE/assets/mark.svg" "$image_source/assets/nested/$special_image"
printf '%s\n' '<svg xmlns="http://www.w3.org/2000/svg"><text>OUTSIDE-SENTINEL</text></svg>' \
  > "$outside_assets/sentinel.svg"
ln -s "$outside_assets/sentinel.svg" "$image_source/assets/outside-file.svg"
ln -s "$outside_assets" "$image_source/assets/outside-dir"
printf '# Nested\n\n![nested](assets/nested/mark.svg)\n' > "$image_source/nested.md"
printf '# Special\n\n![special](<assets/nested/%s>)\n' "$special_image" > "$image_source/special.md"
printf '# Absolute\n\n![absolute](<%s>)\n' "$outside_assets/sentinel.svg" > "$image_source/absolute.md"
printf '# Traversal\n\n![traversal](../outside-assets/sentinel.svg)\n' > "$image_source/traversal.md"
printf '# File link\n\n![file](assets/outside-file.svg)\n' > "$image_source/file-link.md"
printf '# Directory link\n\n![directory](assets/outside-dir/sentinel.svg)\n' > "$image_source/directory-link.md"

run_status "nested relative image succeeds" 0 "$CLI" "$image_source/nested.md" "$OUTPUT/nested.pdf"
run_status "image filename with spaces and metacharacters succeeds" 0 \
  "$CLI" "$image_source/special.md" "$OUTPUT/special.pdf"
run_status "absolute image path is rejected" 4 "$CLI" "$image_source/absolute.md" "$OUTPUT/absolute.pdf"
assert_contains "absolute image diagnostic is clear" "md2pdf: absolute local image paths are not permitted:" "$last_stderr"
assert_absent "absolute outside sentinel is not published" "$OUTPUT/absolute.pdf"
run_status "outside image traversal is rejected" 4 "$CLI" "$image_source/traversal.md" "$OUTPUT/traversal.pdf"
assert_contains "outside traversal diagnostic is clear" "md2pdf: local image path escapes the source directory:" "$last_stderr"
assert_absent "traversed outside sentinel is not published" "$OUTPUT/traversal.pdf"
run_status "symlink image file is rejected" 4 "$CLI" "$image_source/file-link.md" "$OUTPUT/file-link.pdf"
assert_contains "symlink file diagnostic is clear" "md2pdf: local image path traverses a symbolic link:" "$last_stderr"
assert_absent "symlinked file sentinel is not published" "$OUTPUT/file-link.pdf"
run_status "symlink image directory is rejected" 4 "$CLI" "$image_source/directory-link.md" "$OUTPUT/directory-link.pdf"
assert_contains "symlink directory diagnostic is clear" "md2pdf: local image path traverses a symbolic link:" "$last_stderr"
assert_absent "symlinked directory sentinel is not published" "$OUTPUT/directory-link.pdf"

printf 'existing target\n' > "$OUTPUT/atomic.pdf"
cp "$OUTPUT/atomic.pdf" "$TMP_ROOT/atomic.expected"
run_status "missing local asset aborts" 4 \
  "$CLI" "$SOURCE/missing-asset.md" "$OUTPUT/atomic.pdf"
assert_contains "missing asset diagnostic is stable" \
  "md2pdf: local image is missing or unreadable: assets/does-not-exist.svg" "$last_stderr"
if cmp "$OUTPUT/atomic.pdf" "$TMP_ROOT/atomic.expected" >/dev/null 2>&1; then
  pass "failed conversion preserves existing target"
else
  fail "failed conversion preserves existing target"
fi

# shellcheck disable=SC2016 # The inner sh expands its own arguments.
run_status "new PDF honors caller umask" 0 \
  sh -c 'umask 027; exec "$1" "$2" "$3"' sh \
    "$CLI" "$SOURCE/simple.md" "$OUTPUT/umask.pdf"
umask_mode=$(portable_mode "$OUTPUT/umask.pdf")
if [ "$umask_mode" = 640 ]; then
  pass "new PDF mode reflects 0666 masked by 027"
else
  printf '  expected mode 640, received %s\n' "$umask_mode" >&2
  fail "new PDF mode reflects 0666 masked by 027"
fi

printf 'existing target\n' > "$OUTPUT/preserved-mode.pdf"
chmod 600 "$OUTPUT/preserved-mode.pdf"
# shellcheck disable=SC2016 # The inner sh expands its own arguments.
run_status "existing PDF mode is preserved across atomic replacement" 0 \
  sh -c 'umask 022; exec "$1" "$2" "$3"' sh \
    "$CLI" "$SOURCE/simple.md" "$OUTPUT/preserved-mode.pdf"
preserved_mode=$(portable_mode "$OUTPUT/preserved-mode.pdf")
if [ "$preserved_mode" = 600 ]; then
  pass "atomic replacement preserves target mode"
else
  printf '  expected mode 600, received %s\n' "$preserved_mode" >&2
  fail "atomic replacement preserves target mode"
fi
remote_bin=$TMP_ROOT/remote-bin
mkdir -p "$remote_bin"
cp "$SOURCE/mock-curl" "$remote_bin/curl"
chmod +x "$remote_bin/curl"

remote_failure_log=$TMP_ROOT/remote-failure.log
run_status "HTTPS fetch failure degrades to a placeholder without live network access" 0 \
  env PATH="$remote_bin:$PATH" MD2PDF_CURL_LOG="$remote_failure_log" \
    "$CLI" "$SOURCE/remote-asset.md" "$OUTPUT/remote.pdf"
assert_contains "HTTPS fetch warning is clear" \
  "remote image unavailable; using linked placeholder" "$last_stderr"
pdftotext "$OUTPUT/remote.pdf" "$TMP_ROOT/remote.txt"
assert_contains "HTTPS failure placeholder is visible" \
  "Remote image unavailable: Remote resource" "$TMP_ROOT/remote.txt"
remote_failure_calls=$(wc -l < "$remote_failure_log")
if [ "$remote_failure_calls" -eq 1 ]; then
  pass "repeated HTTPS failure does not repeat curl"
else
  printf '  expected 1 curl call, received %s\n' "$remote_failure_calls" >&2
  fail "repeated HTTPS failure does not repeat curl"
fi

run_status "HTTP image is blocked without aborting conversion" 0 \
  "$CLI" "$SOURCE/remote-http.md" "$OUTPUT/remote-http.pdf"
assert_contains "HTTP policy warning names HTTPS requirement" \
  "only HTTPS remote images are permitted (received http)" "$last_stderr"
pdftotext "$OUTPUT/remote-http.pdf" "$TMP_ROOT/remote-http.txt"
assert_contains "HTTP placeholder is visible" \
  "Remote image unavailable: HTTP resource" "$TMP_ROOT/remote-http.txt"

run_status "file URI image is blocked without local access" 0 \
  "$CLI" "$SOURCE/remote-file-uri.md" "$OUTPUT/remote-file-uri.pdf"
assert_contains "file URI policy warning is clear" \
  "only HTTPS remote images are permitted (received file)" "$last_stderr"
pdftotext "$OUTPUT/remote-file-uri.pdf" "$TMP_ROOT/remote-file-uri.txt"
assert_contains "file URI placeholder is visible" \
  "Remote image unavailable: Local URI" "$TMP_ROOT/remote-file-uri.txt"

private_log=$TMP_ROOT/remote-private.log
run_status "private and localhost remote literals degrade without a network attempt" 0 \
  env PATH="$remote_bin:$PATH" MD2PDF_CURL_LOG="$private_log" \
    "$CLI" "$SOURCE/remote-private.md" "$OUTPUT/remote-private.pdf"
private_stderr=$last_stderr
assert_contains "localhost hostname warning is clear" \
  "localhost hostnames are not permitted" "$private_stderr"
assert_contains "private IP warning is clear" \
  "loopback, link-local, and private IP literals are not permitted" "$private_stderr"
if [ ! -s "$private_log" ]; then
  pass "blocked remote hosts never invoke curl"
else
  fail "blocked remote hosts never invoke curl"
fi

remote_mock_log=$TMP_ROOT/remote-mock.log
run_status "bounded HTTPS fetch stages valid images and replaces invalid responses" 0 \
  env PATH="$remote_bin:$PATH" MD2PDF_CURL_LOG="$remote_mock_log" \
    "$CLI" "$SOURCE/remote-mock.md" "$OUTPUT/remote-mock.pdf"
remote_mock_stderr=$last_stderr
assert_contains "remote MIME rejection warning is clear" \
  "unsupported response MIME type 'text/html'" "$remote_mock_stderr"
assert_contains "remote size rejection warning is clear" \
  "payload exceeds 5 MiB" "$remote_mock_stderr"
pdftotext "$OUTPUT/remote-mock.pdf" "$TMP_ROOT/remote-mock.txt"
assert_contains "successfully fetched image keeps its caption" \
  "Fetched image" "$TMP_ROOT/remote-mock.txt"
assert_contains "wrong MIME response becomes a visible placeholder" \
  "Remote image unavailable: Wrong MIME" "$TMP_ROOT/remote-mock.txt"
assert_contains "cached wrong MIME response keeps each placeholder visible" \
  "Remote image unavailable: Repeated wrong MIME" "$TMP_ROOT/remote-mock.txt"
assert_contains "oversized response becomes a visible placeholder" \
  "Remote image unavailable: Oversized image" "$TMP_ROOT/remote-mock.txt"
remote_mock_calls=$(wc -l < "$remote_mock_log")
if [ "$remote_mock_calls" -eq 3 ]; then
  pass "repeated failed remote URL is fetched only once"
else
  printf '  expected 3 curl calls, received %s\n' "$remote_mock_calls" >&2
  fail "repeated failed remote URL is fetched only once"
fi

run_status "raw Typst remains inert" 0 \
  "$CLI" "$SOURCE/raw-typst.md" "$OUTPUT/raw-typst.pdf"
pdftotext "$OUTPUT/raw-typst.pdf" "$TMP_ROOT/raw-typst.txt"
assert_contains "raw Typst source remains literal" \
  '#panic("RAW_TYPST_EXECUTED")' "$TMP_ROOT/raw-typst.txt"

run_status "semantic alert conversion succeeds" 0 \
  "$CLI" "$SOURCE/alerts.md" "$OUTPUT/alerts.pdf"
pdftotext "$OUTPUT/alerts.pdf" "$TMP_ROOT/alerts.txt"
for alert_label in Note Tip Important Warning Caution; do
  assert_contains "$alert_label alert label is rendered" "$alert_label" "$TMP_ROOT/alerts.txt"
done
assert_contains "unknown alert marker remains an ordinary quote" \
  "[!UNKNOWN] Unknown markers remain ordinary quotations." "$TMP_ROOT/alerts.txt"
run_status "alert page rasterizes" 0 \
  pdftoppm -f 1 -singlefile -png -r 96 "$OUTPUT/alerts.pdf" "$TMP_ROOT/alerts"

gfm_stage=$TMP_ROOT/gfm-alert-stage
mkdir -p "$gfm_stage/assets" "$gfm_stage/citations"
run_status "native GFM alert AST is transformed by real Pandoc" 0 \
  env MD2PDF_STAGE_DIR="$gfm_stage" \
    MD2PDF_SOURCE_DIR="$SOURCE" \
    MD2PDF_CLI_PROFILE= \
    MD2PDF_FILTER_ERROR="$gfm_stage/filter-error.txt" \
    pandoc "$SOURCE/alerts.md" --from=gfm --to=typst \
      --lua-filter="$DATA/filters/runtime.lua" \
      --citeproc \
      --lua-filter="$DATA/filters/citations.lua"
assert_contains "GFM NOTE becomes the shared semantic component" \
  '#md2pdf-alert("note")' "$last_stdout"

run_status "Spanish report conversion succeeds" 0 \
  "$CLI" "$SOURCE/spanish.md" "$OUTPUT/spanish.pdf"
pdftotext "$OUTPUT/spanish.pdf" "$TMP_ROOT/spanish.txt"
assert_contains "Spanish TOC label is localized" "Índice" "$TMP_ROOT/spanish.txt"
assert_contains "Spanish alert label is localized" "Nota" "$TMP_ROOT/spanish.txt"
assert_contains "Spanish output retains its title" \
  "Informe de Conversión" "$TMP_ROOT/spanish.txt"
assert_contains "Spanish output retains its author" \
  "Equipo de Documentación" "$TMP_ROOT/spanish.txt"
assert_contains "Spanish output retains its date" \
  "2026-07-14" "$TMP_ROOT/spanish.txt"
for automatic_profile_label in TECHNICAL REPORT ACADEMIC TÉCNICO INFORME ACADÉMICO; do
  assert_not_contains "Spanish output omits automatic $automatic_profile_label labels" \
    "$automatic_profile_label" "$TMP_ROOT/spanish.txt"
done

for language_tag in ES ES-MX; do
  language_fixture=$SOURCE/spanish-$language_tag.md
  awk -v tag="$language_tag" \
    '$1 == "lang:" { print "lang: " tag; next } { print }' \
    "$SOURCE/spanish.md" > "$language_fixture"
  run_status "$language_tag selects Spanish labels case-insensitively" 0 \
    "$CLI" "$language_fixture" "$OUTPUT/spanish-$language_tag.pdf"
  pdftotext "$OUTPUT/spanish-$language_tag.pdf" "$TMP_ROOT/spanish-$language_tag.txt"
  assert_contains "$language_tag localizes the TOC" \
    "Índice" "$TMP_ROOT/spanish-$language_tag.txt"
  for automatic_profile_label in TECHNICAL REPORT ACADEMIC TÉCNICO INFORME ACADÉMICO; do
    assert_not_contains "$language_tag omits automatic $automatic_profile_label labels" \
      "$automatic_profile_label" "$TMP_ROOT/spanish-$language_tag.txt"
  done
  assert_contains "$language_tag localizes alerts" \
    "Nota" "$TMP_ROOT/spanish-$language_tag.txt"
done

run_status "multilingual glyph fallback conversion succeeds" 0 \
  "$CLI" "$SOURCE/multilingual.md" "$OUTPUT/multilingual.pdf"
pdftotext "$OUTPUT/multilingual.pdf" "$TMP_ROOT/multilingual.txt"
pdffonts "$OUTPUT/multilingual.pdf" > "$TMP_ROOT/multilingual.fonts"
assert_contains "Greek glyphs survive extraction" "Ελληνικά" "$TMP_ROOT/multilingual.txt"
assert_contains "CJK glyphs survive extraction" "中文排版测试" "$TMP_ROOT/multilingual.txt"
assert_contains "Arabic fallback font is embedded" "NotoSansArabic" "$TMP_ROOT/multilingual.fonts"
assert_contains "CJK fallback font is embedded" "NotoSansCJK" "$TMP_ROOT/multilingual.fonts"
assert_contains "Hebrew glyphs survive extraction" "עברית" "$TMP_ROOT/multilingual.txt"
run_status "academic multilingual conversion succeeds" 0 \
  "$CLI" --profile academic "$SOURCE/multilingual.md" "$OUTPUT/multilingual-academic.pdf"
pdffonts "$OUTPUT/multilingual-academic.pdf" > "$TMP_ROOT/multilingual-academic.fonts"
for serif_font in LibertinusSerif NotoNaskhArabic NotoSerifCJK; do
  assert_contains "academic embeds its $serif_font serif" \
    "$serif_font" "$TMP_ROOT/multilingual-academic.fonts"
done

no_write_source=$TMP_ROOT/no-source-writes
mkdir -p "$no_write_source/assets"
cp "$SOURCE/representative.md" "$no_write_source/document.md"
cp "$SOURCE/assets/mark.svg" "$no_write_source/assets/mark.svg"
ls -A "$no_write_source" > "$TMP_ROOT/source.before"
ls -A "$no_write_source/assets" > "$TMP_ROOT/assets.before"
run_status "representative General profile succeeds" 0 \
  "$CLI" "$no_write_source/document.md" "$OUTPUT/representative.pdf"
ls -A "$no_write_source" > "$TMP_ROOT/source.after"
ls -A "$no_write_source/assets" > "$TMP_ROOT/assets.after"
if cmp "$TMP_ROOT/source.before" "$TMP_ROOT/source.after" >/dev/null 2>&1 && \
   cmp "$TMP_ROOT/assets.before" "$TMP_ROOT/assets.after" >/dev/null 2>&1; then
  pass "conversion writes nothing into source directory"
else
  fail "conversion writes nothing into source directory"
fi
# Raw mode keeps hyphens at line ends, so joining lines restores the exact text
# wherever the body font wraps it.
pdftotext -raw "$OUTPUT/representative.pdf" - | awk '
  { printf "%s%s", $0, /-$/ ? "" : " " }
' > "$TMP_ROOT/representative.txt"
assert_contains "inline code extraction is unchanged" \
  "path/to_value-name" "$TMP_ROOT/representative.txt"
assert_contains "inline code retains surrounding word spacing" \
  "inline code path/to_value-name" "$TMP_ROOT/representative.txt"
run_status "representative pages rasterize" 0 \
  pdftoppm -f 1 -l 3 -png -r 72 "$OUTPUT/representative.pdf" "$TMP_ROOT/representative"

run_status "dense technical table conversion succeeds" 0 \
  "$CLI" "$SOURCE/dense-table.md" "$OUTPUT/dense-table.pdf"
pdftotext -raw "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-table.raw.txt"
tr -d '\n\f' < "$TMP_ROOT/dense-table.raw.txt" > "$TMP_ROOT/dense-table.joined.txt"
assert_contains "dense table path extraction is exact across wraps" \
  "artifact/src/platform/renderers/dense_table/technical_profile.v2:layout-check" \
  "$TMP_ROOT/dense-table.joined.txt"
assert_contains "dense table wrapped hyphen extraction is exact" \
  "artifact/tests/runtime/test_process_notification_flags_delegation.py" \
  "$TMP_ROOT/dense-table.joined.txt"
zero_width_space=$(printf '\342\200\213')
assert_not_contains "dense table extraction contains no zero-width spaces" \
  "$zero_width_space" "$TMP_ROOT/dense-table.raw.txt"
soft_hyphen=$(printf '\302\255')
assert_not_contains "dense table extraction contains no soft hyphens" \
  "$soft_hyphen" "$TMP_ROOT/dense-table.raw.txt"
assert_contains "outside-table inline code extraction remains exact" \
  "OUTSIDE_CODE_SENTINEL/path_value.ext" "$TMP_ROOT/dense-table.raw.txt"
assert_contains "dense table retains final row" "EV-32 final" "$TMP_ROOT/dense-table.raw.txt"
assert_contains "dense table retains its caption" \
  "DENSE_TABLE_CAPTION" "$TMP_ROOT/dense-table.raw.txt"
assert_contains "dense table retains post-table sentinel" \
  "POST_TABLE_SENTINEL" "$TMP_ROOT/dense-table.raw.txt"
dense_pages=$(pdfinfo "$OUTPUT/dense-table.pdf" | awk '/^Pages:/ { print $2 }')
if [ "$dense_pages" -ge 2 ]; then pass "dense table spans page boundaries"; else fail "dense table spans page boundaries"; fi
pdfinfo -f 1 -l "$dense_pages" "$OUTPUT/dense-table.pdf" > "$TMP_ROOT/dense-table.info"
if awk -v pages="$dense_pages" '
  $1 == "Page" && $3 == "size:" {
    seen[$2] = 1
    portrait[$2] = $4 < $6
  }
  END {
    if (pages < 3 || !portrait[1] || !portrait[pages]) exit 1
    for (page = 2; page < pages; page++) if (!seen[page] || portrait[page]) exit 1
  }
' "$TMP_ROOT/dense-table.info"; then
  pass "dense table uses portrait-landscape-portrait page sizes"
else
  fail "dense table uses portrait-landscape-portrait page sizes"
fi
pdftotext -bbox "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-table.html"
if awk '
  /<page / {
    page++; previous_bottom = 0; in_table = 0
    match($0, /width="[0-9.]+"/); page_width[page] = substr($0, RSTART + 7, RLENGTH - 8) + 0
    match($0, /height="[0-9.]+"/); page_height[page] = substr($0, RSTART + 8, RLENGTH - 9) + 0
  }
  /<word / && />DENSE</ && page_left[page] == 0 {
    match($0, /xMin="[0-9.]+"/); page_left[page] = substr($0, RSTART + 6, RLENGTH - 7) + 0
  }
  /<word / && />Files</ {
    match($0, /xMin="[0-9.]+"/); files_left[page] = substr($0, RSTART + 6, RLENGTH - 7) + 0
    table_page[page] = 1; table_pages++; in_table = 1
  }
  /<word / && />Impact</ {
    match($0, /xMin="[0-9.]+"/); impact_left[page] = substr($0, RSTART + 6, RLENGTH - 7) + 0
  }
  /<word / && />POST_TABLE_SENTINEL</ { in_table = 0 }
  in_table && /<word / {
    match($0, />[^<]+</); word = substr($0, RSTART + 1, RLENGTH - 2)
    if (index(word, "artifact") || index(word, "/") || index(word, "_") || index(word, ":") ||
        index(word, ".typ") || index(word, ".lua") || index(word, ".pdf") || index(word, ".json") ||
        index(word, ".md") || index(word, ".txt") || index(word, ".xml") || index(word, ".png") ||
        index(word, ".toml") || index(word, ".bib") || index(word, ".svg") || index(word, ".log") ||
        index(word, ".ok")) {
      path_count++
      path_page[path_count] = page
      match($0, /xMin="[0-9.]+"/); path_left[path_count] = substr($0, RSTART + 6, RLENGTH - 7) + 0
      match($0, /xMax="[0-9.]+"/); path_right[path_count] = substr($0, RSTART + 6, RLENGTH - 7) + 0
    }
  }
  /<word / && />EV-[0-9][0-9]</ {
    row_count++
    match($0, /xMin="[0-9.]+"/); if (row_left[page] == 0) row_left[page] = substr($0, RSTART + 6, RLENGTH - 7) + 0
    match($0, /yMin="[0-9.]+"/); top = substr($0, RSTART + 6, RLENGTH - 7) + 0
    match($0, /yMax="[0-9.]+"/); bottom = substr($0, RSTART + 6, RLENGTH - 7) + 0
    if (previous_page == page && top < previous_bottom) bad = 1
    previous_page = page; previous_bottom = bottom; row_bottom[page] = bottom
  }
  /<word / && />DENSE</ {
    dense_line = 1
    match($0, /yMin="[0-9.]+"/); dense_top = substr($0, RSTART + 6, RLENGTH - 7) + 0
  }
  dense_line && /<word / && />FOOTER</ { footer_top[page] = dense_top; dense_line = 0 }
  END {
    if (table_pages == 0 || row_count != 32 || path_count < row_count) bad = 1
    for (current_page in table_page) {
      inset = row_left[current_page] - page_left[current_page]
      if (page_width[current_page] <= page_height[current_page] || inset <= 0 ||
          files_left[current_page] == 0 || impact_left[current_page] == 0 ||
          row_bottom[current_page] == 0 || footer_top[current_page] == 0 ||
          row_bottom[current_page] >= footer_top[current_page]) bad = 1
      files_boundary[current_page] = files_left[current_page] - inset
      impact_boundary[current_page] = impact_left[current_page] - inset
    }
    for (i = 1; i <= path_count; i++) {
      current_page = path_page[i]
      if (!table_page[current_page] || path_left[i] < files_boundary[current_page] - 0.1 ||
          path_right[i] > impact_boundary[current_page]) bad = 1
    }
    exit bad
  }
' "$TMP_ROOT/dense-table.html"; then
  pass "dense table bbox stays within columns and clears rows/footer"
else
  fail "dense table bbox stays within columns and clears rows/footer"
fi
pdftohtml -xml -hidden -i "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-table" >/dev/null 2>&1
if awk '
  /<page / { page++ }
  /<fontspec / {
    match($0, /id="[0-9]+"/); id = substr($0, RSTART + 4, RLENGTH - 5)
    key = page SUBSEP id
    match($0, /size="[0-9]+"/); size[key] = substr($0, RSTART + 6, RLENGTH - 7)
    match($0, /family="[^"]+"/); family[key] = substr($0, RSTART + 8, RLENGTH - 9)
    match($0, /color="#[0-9a-fA-F]+"/); color[key] = substr($0, RSTART + 7, RLENGTH - 8)
  }
  /<text / && /TABLE_PROSE_MARKER/ {
    match($0, /font="[0-9]+"/); key = page SUBSEP substr($0, RSTART + 6, RLENGTH - 7)
    prose_family = family[key]; prose_color = color[key]
  }
  /<text / && /artifact\/src\/parsers\/markdown/ {
    match($0, /font="[0-9]+"/); key = page SUBSEP substr($0, RSTART + 6, RLENGTH - 7)
    inside_family = family[key]; inside_size = size[key]; inside_color = color[key]
  }
  /<text / && /OUTSIDE_CODE_SENTINEL/ {
    match($0, /font="[0-9]+"/); key = page SUBSEP substr($0, RSTART + 6, RLENGTH - 7)
    outside_family = family[key]; outside_size = size[key]; outside_color = color[key]
  }
  END {
    exit !(prose_family != "" && inside_family != "" && outside_family != "" &&
      inside_family == outside_family && inside_family != prose_family &&
      inside_size == outside_size && inside_color == "#1672a6" &&
      outside_color == "#123d6a" && prose_color == "#000000")
  }
' "$TMP_ROOT/dense-table.xml"; then
  pass "table code uses profile mono size and accent-light while outside code stays unchanged"
else
  fail "table code uses profile mono size and accent-light while outside code stays unchanged"
fi
pdftocairo -f 1 -l 1 -svg "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-outside.svg"
pdftocairo -f 2 -l 2 -svg "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-inside.svg"
assert_contains "outside-table inline code retains its highlight" \
  "rgb(90.98" "$TMP_ROOT/dense-outside.svg"
assert_not_contains "table code has no inline-code highlight" \
  "rgb(90.98" "$TMP_ROOT/dense-inside.svg"
run_status "dense table full pages rasterize" 0 \
  pdftoppm -png -r 120 "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-table-page"
run_status "dense table close crop rasterizes" 0 \
  pdftoppm -f 1 -singlefile -png -r 240 -x 60 -y 250 -W 1850 -H 1450 \
    "$OUTPUT/dense-table.pdf" "$TMP_ROOT/dense-table-crop"

run_status "selective landscape threshold conversion succeeds" 0 \
  "$CLI" "$SOURCE/landscape-thresholds.md" "$OUTPUT/landscape-thresholds.pdf"
pdfinfo -f 1 -l 5 "$OUTPUT/landscape-thresholds.pdf" > "$TMP_ROOT/landscape-thresholds.info"
if awk '
  $1 == "Pages:" { pages = $2 }
  $1 == "Page" && $3 == "size:" { portrait[$2] = $4 < $6 }
  END { exit !(pages == 5 && portrait[1] && !portrait[2] && portrait[3] && !portrait[4] && portrait[5]) }
' "$TMP_ROOT/landscape-thresholds.info"; then
  pass "threshold fixtures produce portrait-landscape-portrait-landscape-portrait pages"
else
  fail "threshold fixtures produce portrait-landscape-portrait-landscape-portrait pages"
fi
pdftotext -f 1 -l 1 "$OUTPUT/landscape-thresholds.pdf" "$TMP_ROOT/threshold-page-1.txt"
pdftotext -f 2 -l 2 "$OUTPUT/landscape-thresholds.pdf" "$TMP_ROOT/threshold-page-2.txt"
pdftotext -f 4 -l 4 "$OUTPUT/landscape-thresholds.pdf" "$TMP_ROOT/threshold-page-4.txt"
assert_contains "three path spans remain portrait" \
  "THREE_SPANS_MARKER" "$TMP_ROOT/threshold-page-1.txt"
assert_contains "four path spans totaling 159 characters remain portrait" \
  "FOUR_SPANS_159_CHARS_MARKER" "$TMP_ROOT/threshold-page-1.txt"
assert_contains "four path spans totaling 160 characters switch to landscape" \
  "FOUR_SPANS_160_CHARS_MARKER" "$TMP_ROOT/threshold-page-2.txt"
assert_contains "more than five columns still switch to landscape" \
  "A1" "$TMP_ROOT/threshold-page-4.txt"

run_status "explicit landscape threshold conversion succeeds" 0 \
  "$CLI" "$SOURCE/explicit-landscape.md" "$OUTPUT/explicit-landscape.pdf"
pdfinfo -f 1 -l 1 "$OUTPUT/explicit-landscape.pdf" > "$TMP_ROOT/explicit-landscape.info"
if awk '
  $1 == "Pages:" { pages = $2 }
  $1 == "Page" && $2 == 1 && $3 == "size:" { landscape = $4 > $6 }
  END { exit !(pages == 1 && landscape) }
' "$TMP_ROOT/explicit-landscape.info"; then
  pass "explicit landscape documents are not rotated or split again"
else
  fail "explicit landscape documents are not rotated or split again"
fi
pdftotext "$OUTPUT/explicit-landscape.pdf" "$TMP_ROOT/explicit-landscape.txt"
assert_contains "explicit landscape keeps content before the table" \
  "LANDSCAPE_DOCUMENT_BEFORE" "$TMP_ROOT/explicit-landscape.txt"
assert_contains "explicit landscape keeps content after the table" \
  "LANDSCAPE_DOCUMENT_AFTER" "$TMP_ROOT/explicit-landscape.txt"

run_status "long table conversion succeeds" 0 \
  "$CLI" "$SOURCE/long-table.md" "$OUTPUT/long-table.pdf"
pdftotext -layout "$OUTPUT/long-table.pdf" "$TMP_ROOT/long-table.txt"
assert_contains "long table retains first row" "ROW-01" "$TMP_ROOT/long-table.txt"
assert_contains "long table retains final row" "ROW-60" "$TMP_ROOT/long-table.txt"
long_pages=$(pdfinfo "$OUTPUT/long-table.pdf" | awk '/^Pages:/ { print $2 }')
if [ "$long_pages" -ge 3 ]; then pass "long table spans multiple body pages"; else fail "long table spans multiple body pages"; fi
run_status "long table boundary pages rasterize" 0 \
  pdftoppm -f 2 -l 3 -png -r 96 "$OUTPUT/long-table.pdf" "$TMP_ROOT/long-table"
pdftotext -f 1 -l 1 "$OUTPUT/long-table.pdf" "$TMP_ROOT/long-page-1.txt"
pdftotext -f 2 -l 2 "$OUTPUT/long-table.pdf" "$TMP_ROOT/long-page-2.txt"
assert_not_contains "cover omits running header" "RUNNING HEADER" "$TMP_ROOT/long-page-1.txt"
assert_not_contains "cover omits running footer" "RUNNING FOOTER" "$TMP_ROOT/long-page-1.txt"
assert_contains "body includes running header" "RUNNING HEADER" "$TMP_ROOT/long-page-2.txt"
assert_contains "body includes running footer" "RUNNING FOOTER" "$TMP_ROOT/long-page-2.txt"

# --- Element rendering ---
elements=$TMP_ROOT/elements
mkdir -p "$elements"

# Awk helpers for the WCAG contrast of a dark hexadecimal color.
contrast_functions='
  function channel(pair, value) {
    value = (16 * (index("0123456789abcdef", substr(pair, 1, 1)) - 1) + \
      index("0123456789abcdef", substr(pair, 2, 1)) - 1) / 255
    return value <= 0.03928 ? value / 12.92 : exp(2.4 * log((value + 0.055) / 1.055))
  }
  function luminance(hex) {
    return 0.2126 * channel(substr(hex, 1, 2)) + \
      0.7152 * channel(substr(hex, 3, 2)) + 0.0722 * channel(substr(hex, 5, 2))
  }
  function contrast(background, hex,    ink) {
    ink = luminance(hex)
    if (ink > background) return (ink + 0.05) / (background + 0.05)
    return (background + 0.05) / (ink + 0.05)
  }
'

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' 'Before' '' '---' '' 'After'
} > "$elements/rule.md"
run_status "horizontal rule conversion succeeds" 0 \
  "$CLI" "$elements/rule.md" "$OUTPUT/rule.pdf"
pdftocairo -svg "$OUTPUT/rule.pdf" "$elements/rule.svg"
assert_contains "horizontal rule renders the gold ornament" \
  'fill="rgb(76.0' "$elements/rule.svg"

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' '```python' \
    '# comment' 'def compute(amount: float, rate: float = 0.21) -> float:' \
    '    if amount < 0:' '        raise ValueError("invalid")' \
    '    return round(amount * (1 + rate), 2)' '```' '' '```' 'plain block' '```'
} > "$elements/code.md"
run_status "highlighted code conversion succeeds" 0 \
  "$CLI" "$elements/code.md" "$OUTPUT/code.pdf"
pdftocairo -svg "$OUTPUT/code.pdf" "$elements/code.svg"
assert_contains "code blocks use the light background" \
  'fill="rgb(96.47' "$elements/code.svg"
pdftotext "$OUTPUT/code.pdf" "$elements/code.txt"
assert_contains "code block shows its language" "python" "$elements/code.txt"
pdftohtml -xml -hidden -i "$OUTPUT/code.pdf" "$elements/code" >/dev/null 2>&1
if awk "$contrast_functions"'
  BEGIN { background = luminance("f6f8fa") }
  /<fontspec / {
    match($0, /color="#[0-9a-fA-F]+"/)
    color = tolower(substr($0, RSTART + 8, 6))
    if (!(color in seen)) { seen[color] = 1; colors++ }
    if (contrast(background, color) < 4.5) {
      print "low contrast: #" color > "/dev/stderr"; bad = 1
    }
  }
  END { exit bad || colors < 5 }
' "$elements/code.xml"; then
  pass "every code token keeps 4.5:1 contrast on the code background"
else
  fail "every code token keeps 4.5:1 contrast on the code background"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
  alert=10
  while [ "$alert" -lt 70 ]; do
    printf '> [!WARNING]\n> ALERTBODY%s' "$alert"
    alert_words=$((alert % 7 * 9))
    while [ "$alert_words" -gt 0 ]; do
      printf ' filler'
      alert_words=$((alert_words - 1))
    done
    printf '\n\n'
    alert=$((alert + 1))
  done
} > "$elements/alert-flow.md"
for profile in general technical; do
  run_status "$profile alert flow conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/alert-flow.md" "$OUTPUT/alert-$profile.pdf"
  pdftotext "$OUTPUT/alert-$profile.pdf" "$elements/alert-$profile.txt"
  if awk '
    BEGIN { RS = "\f" }
    { labels = gsub(/Warning/, ""); bodies = gsub(/ALERTBODY/, "")
      total += bodies; if (labels != bodies) bad = 1 }
    END { exit bad || total != 60 || NR < 3 }
  ' "$elements/alert-$profile.txt"; then
    pass "$profile alert labels stay on the page of their body"
  else
    fail "$profile alert labels stay on the page of their body"
  fi
done

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
  table=10
  while [ "$table" -lt 40 ]; do
    printf '| Head%s | Value |\n|:--|:--|\n| FIRST%s | a |\n| mid | b |\n| LAST%s | c |\n\n' \
      "$table" "$table" "$table"
    [ $((table % 3)) -ne 0 ] || printf 'Spacer paragraph.\n\n'
    table=$((table + 1))
  done
} > "$elements/table-flow.md"
run_status "short table flow conversion succeeds" 0 \
  "$CLI" "$elements/table-flow.md" "$OUTPUT/table-flow.pdf"
pdftotext "$OUTPUT/table-flow.pdf" "$elements/table-flow.txt"
if awk '
  BEGIN { RS = "\f" }
  { for (id = 10; id < 40; id++) {
      first = index($0, "FIRST" id) > 0; last = index($0, "LAST" id) > 0
      if (first != last) bad = 1
      total += first } }
  END { exit bad || total != 30 || NR < 3 }
' "$elements/table-flow.txt"; then
  pass "tables that fit on a page are not split"
else
  fail "tables that fit on a page are not split"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' ''
  section=10
  while [ "$section" -lt 50 ]; do
    case $((section % 4)) in
      0) marks='#' ;;
      1) marks='##' ;;
      2) marks='###' ;;
      3) marks='####' ;;
    esac
    printf '%s HEAD%s\n\n' "$marks" "$section"
    printf '| FIRST%s | Value |\n|:--|:--|\n| mid | b |\n| end | c |\n\n' "$section"
    section=$((section + 1))
  done
} > "$elements/heading-flow.md"
for profile in general technical report academic; do
  run_status "$profile heading flow conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/heading-flow.md" "$OUTPUT/heading-flow.pdf"
  pdftotext "$OUTPUT/heading-flow.pdf" "$elements/heading-flow.txt"
  if awk '
    BEGIN { RS = "\f" }
    { page = toupper($0)
      for (id = 10; id < 50; id++) {
        heading = index(page, "HEAD" id) > 0; content = index(page, "FIRST" id) > 0
        if (heading != content) bad = 1
        total += heading } }
    END { exit bad || total != 40 || NR < 3 }
  ' "$elements/heading-flow.txt"; then
    pass "$profile headings stay on the page of their content"
  else
    fail "$profile headings stay on the page of their content"
  fi
done

{
  printf '%s\n' '---' 'title: Informe de arquitectura del servicio de pagos' \
    'author:' '  - name: Ada Ejemplo' '    affiliation: Grupo de Sistemas' \
    'lang: es' 'md2pdf:' '  toc: true' '---' '' 'Preámbulo.' '' \
    '## Jerarquía y paginación' '' 'Texto.'
} > "$elements/front.md"
for profile in general technical report academic; do
  front_pdf=$OUTPUT/front-$profile.pdf
  run_status "$profile front matter conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/front.md" "$front_pdf"
  pdftotext -f 1 -l 1 -bbox "$front_pdf" "$elements/front-cover.html"
  if awk -F'"' '
    /<word / { word = $0; gsub(/.*">|<\/word>.*/, "", word)
      if (index("Informe de arquitectura del servicio de pagos", word) && words < 7) {
        words++
        if (previous_top != "" && $4 - previous_top < 1 && previous_top - $4 < 1) {
          gap = $2 - previous_right
          if (low == "" || gap < low) low = gap
          if (gap > high) high = gap
        }
        previous_top = $4; previous_right = $6
      }
    }
    END { exit words != 7 || high > low * 1.5 }
  ' "$elements/front-cover.html"; then
    pass "$profile cover title is neither hyphenated nor justified"
  else
    fail "$profile cover title is neither hyphenated nor justified"
  fi
  pdftotext -f 2 -l 2 "$front_pdf" "$elements/front-contents.txt"
  if [ "$(grep -c 'Índice' "$elements/front-contents.txt")" -eq 1 ]; then
    pass "$profile contents page shows its title once"
  else
    fail "$profile contents page shows its title once"
  fi
  assert_contains "$profile contents page keeps its footer" \
    "Informe de arquitectura" "$elements/front-contents.txt"
  pdftotext -f 3 -l 3 "$front_pdf" "$elements/front-body.txt"
  assert_not_contains "$profile body header never names the contents page" \
    "Índice" "$elements/front-body.txt"
  pdftotext -f 3 -l 3 -bbox "$front_pdf" "$elements/front-body.html"
  pdftocairo -svg -f 3 -l 3 "$front_pdf" "$elements/front-body.svg"
  if awk -F'"' '
    FNR == NR {
      if (/<word / && text_top == "") text_top = $4
      if (/<word / && $4 - text_top < 1 && $8 > text_bottom) text_bottom = $8
      next
    }
    /stroke-width="0.5"/ && !rule {
      match($0, /matrix\([^)]*\)/)
      count = split(substr($0, RSTART + 7, RLENGTH - 8), matrix, /, */)
      rule = matrix[count]
    }
    END { exit !(text_bottom > 0 && rule >= text_bottom) }
  ' "$elements/front-body.html" "$elements/front-body.svg"; then
    pass "$profile header rule clears the header text"
  else
    fail "$profile header rule clears the header text"
  fi
done
{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '  section-numbering: false' '---' ''
  for level in 1 2 3 4 5 6; do
    printf 'Before%s words.\n\n' "$level"
    printf '######' | cut -c "1-$level" | tr -d '\n'
    printf ' Rank\n\nAfter%s words.\n\n' "$level"
  done
} > "$elements/hierarchy.md"
for profile in general technical report academic; do
  run_status "$profile heading hierarchy conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/hierarchy.md" "$OUTPUT/hierarchy.pdf"
  pdftotext -bbox "$OUTPUT/hierarchy.pdf" "$elements/hierarchy.html"
  if awk -F'"' '
    />Rank<\/word>/ { level++; height[level] = $8 - $4; ratio[level] = ($6 - $2) / height[level] }
    END {
      if (level != 6) exit 1
      for (i = 2; i <= 4; i++) if (height[i] >= height[i - 1]) bad = 1
      if (height[5] > height[4] + 0.01 || height[6] > height[5] + 0.01) bad = 1
      # Levels five and six are italic, so they are compared with each other.
      for (i = 2; i <= 6; i++) {
        change = ratio[i] / ratio[i < 5 ? 1 : 5]
        if (change < 0.98 || change > 1.02) bad = 1
      }
      exit bad
    }
  ' "$elements/hierarchy.html"; then
    pass "$profile heading sizes descend without uppercase or tracking"
  else
    fail "$profile heading sizes descend without uppercase or tracking"
  fi
  if awk -F'"' '
    />Before[1-6]<\/word>/ { before = $8 }
    />Rank<\/word>/ { above = $4 - before; bottom = $8; levels++ }
    />After[1-6]<\/word>/ { if (above < 1.4 * ($4 - bottom)) bad = 1 }
    END { exit bad || levels != 6 }
  ' "$elements/hierarchy.html"; then
    pass "$profile headings sit closer to the text they introduce"
  else
    fail "$profile headings sit closer to the text they introduce"
  fi
  pdftohtml -xml -hidden -i "$OUTPUT/hierarchy.pdf" "$elements/hierarchy" >/dev/null 2>&1
  if awk '
    /<fontspec / {
      match($0, /id="[0-9]+"/); id = substr($0, RSTART + 4, RLENGTH - 5)
      match($0, /color="[^"]+"/); color[id] = substr($0, RSTART + 7, RLENGTH - 8)
    }
    /<text .*Rank/ {
      match($0, /font="[0-9]+"/); shown[++level] = color[substr($0, RSTART + 6, RLENGTH - 7)]
    }
    END { exit !(level == 6 && shown[4] != "" && shown[5] == shown[4] && shown[6] == shown[4]) }
  ' "$elements/hierarchy.xml"; then
    pass "$profile deepest headings share the level-four color"
  else
    fail "$profile deepest headings share the level-four color"
  fi
  if awk '
    /<text .*Rank/ { level++; bold = /<b>/; italic = /<i>/
      if (level < 5 ? !bold || italic : bold || !italic) bad = 1 }
    END { exit bad || level != 6 }
  ' "$elements/hierarchy.xml"; then
    pass "$profile levels five and six are italic instead of bold"
  else
    fail "$profile levels five and six are italic instead of bold"
  fi
done
# The loop ends with Academic. Glyphs take their color from a group, so a filled
# path is a box or a rule; the rule under each title is the only one here.
pdftocairo -svg "$OUTPUT/hierarchy.pdf" "$elements/hierarchy.svg"
if awk '
  /^<path fill-rule=/ { fills++; if (!/fill="rgb\(61\.1/) bad = 1 }
  END { exit bad || fills != 1 }
' "$elements/hierarchy.svg"; then
  pass "academic level-one headings keep their rule without a fill"
else
  fail "academic level-one headings keep their rule without a fill"
fi

# Crowded covers: all metadata stays on the first page, apart from each other.
cover_title='Editorial design for multilingual document systems: criteria for layout, legibility, and maintenance over the long term'
cover_handle=$(printf '_national_laboratory%.0s' 1 2 3 4 5)
cover_word=Electroencephalographicallyinterdisciplinaryoverspecialization
for cover_case in long:4 crowd:20 word:1 identifier:1 handle:1 names:2 names:3 names:5 names:6; do
  cover_authors=${cover_case#*:}
  cover_case=${cover_case%:*}
  for cover_page in a4:portrait a5:landscape legal:portrait; do
    {
      printf '%s\n' '---'
      case $cover_case in
        word) printf 'title: %s\n' "$cover_word" ;;
        identifier) printf 'title: payment_service_4_architecture_v2_reference_2026\n' ;;
        *) printf 'title: "%s"\n' "$cover_title" ;;
      esac
      printf '%s\n' 'subtitle: A long guide for teams that publish in several languages, with examples and known limits' 'author:'
      author=1
      while [ "$author" -le "$cover_authors" ]; do
        # Long names must not reach the next author.
        case $cover_case in
          handle) printf '  - name: Person%s%s\n    affiliation: Institute%s\n' "$author" "$cover_handle" "$author" ;;
          names) printf '  - name: Person%sPapadimitrakopoulos\n    affiliation: Institute%sWirtschaftswissenschaften\n' "$author" "$author" ;;
          *) printf '  - name: Person%s\n    affiliation: Institute%s of Applied Studies\n' "$author" "$author" ;;
        esac
        author=$((author + 1))
      done
      printf '%s\n' 'date: 2026-01-01' 'md2pdf:' '  toc: false' \
        "  page: {paper: ${cover_page%:*}, orientation: ${cover_page#*:}}" '---' '' 'BODY'
    } > "$elements/cover.md"
    for profile in general technical report academic; do
      cover_name="$profile $cover_case cover with $cover_authors authors on $cover_page"
      run_status "$cover_name conversion succeeds" 0 \
        "$CLI" --profile "$profile" "$elements/cover.md" "$OUTPUT/cover.pdf"
      pdftotext -f 1 -l 1 -bbox "$OUTPUT/cover.pdf" "$elements/cover.html"
      # Lines are tighter than their boxes, so compare the middle of each word.
      if awk -F'"' -v authors="$cover_authors" -v case_name="$cover_case" '
        /<page / { width = $2; height = $4 }
        /<word / {
          word = $0; gsub(/.*">|<\/word>.*/, "", word)
          words++
          if ($2 < 0 || $4 < 0 || $6 > width || $8 > height) bad = 1
          left[words] = $2; right[words] = $6
          top[words] = $4 + 0.3 * ($8 - $4); bottom[words] = $8 - 0.3 * ($8 - $4)
          for (i = 1; i < words; i++)
            if (left[i] < $6 - 0.5 && right[i] > $2 + 0.5 &&
                top[i] < bottom[words] && bottom[i] > top[words]) bad = 1
          if (word ~ /Person[0-9]/) people++
          if (word ~ /Institute[0-9]/) places++
          if (word == "2026-01-01") date++
          if (word ~ /^(Editorial|term|limits)$/) edges++
          if (word ~ /BODY/) bad = 1
        }
        END {
          exit !(!bad && people == authors && places == authors && date == 1 &&
            edges == (case_name ~ /^(word|identifier)$/ ? 1 : 3))
        }
      ' "$elements/cover.html"; then
        pass "$cover_name keeps every value readable"
      else
        fail "$cover_name keeps every value readable"
      fi
    done
  done
done

# A capital-only title makes the visible ink symmetric around its center.
{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '  section-numbering: false' '---' '' '# HHHH'
} > "$elements/band.md"
run_status "report title band conversion succeeds" 0 \
  "$CLI" --profile report "$elements/band.md" "$OUTPUT/band.pdf"
pdftoppm -r 144 -gray "$OUTPUT/band.pdf" "$elements/band"
if od -An -v -tu1 "$elements"/band-*.pgm | awk '
  { for (field = 1; field <= NF; field++) byte[++count] = $field }
  END {
    # Header: "P5\nWIDTH HEIGHT\n255\n".
    for (i = 4; byte[i] != 32; i++) width = width * 10 + byte[i] - 48
    for (i++; byte[i] != 10; i++) height = height * 10 + byte[i] - 48
    start = i + 5
    # At 144 dpi the 70.87pt page margins take 142 pixels; scanning from 90pt
    # skips the decorative bar at the left of the band.
    margin = 142; text_start = 180
    for (row = 0; row < height; row++) {
      band = ink = 0
      for (column = text_start; column < width - margin; column++) {
        value = byte[start + row * width + column]
        if (value < 255) band = 1
        if (value < 128) ink = 1
      }
      if (band) { if (!band_top) band_top = row; band_bottom = row }
      if (ink) { if (!ink_top) ink_top = row; ink_bottom = row }
    }
    offset = (ink_top - band_top) - (band_bottom - ink_bottom)
    exit !(ink_top > band_top && offset <= 3 && offset >= -3)
  }
'; then
  pass "report title is vertically centered in its band"
else
  fail "report title is vertically centered in its band"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' ''
  rhythm_word=0
  while [ "$rhythm_word" -lt 60 ]; do
    case $((rhythm_word % 7)) in
      0 | 3) printf 'rhythmically ' ;;
      1 | 5) printf 'of ' ;;
      *) printf 'rhythm ' ;;
    esac
    rhythm_word=$((rhythm_word + 1))
  done
  printf '\n\nSecond paragraph.\n'
} > "$elements/rhythm.md"
for profile in general technical report academic; do
  run_status "$profile paragraph rhythm conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/rhythm.md" "$OUTPUT/rhythm.pdf"
  pdftotext -bbox "$OUTPUT/rhythm.pdf" "$elements/rhythm.html"
  if awk -F'"' '
    /<word / && $4 > top + 1 {
      if (top && !line) line = $4 - top
      step = $4 - top; top = $4
    }
    />Second<\/word>/ { paragraph = step }
    END { exit !(line > 0 && paragraph > line + 6) }
  ' "$elements/rhythm.html"; then
    pass "$profile paragraphs are clearly separated"
  else
    fail "$profile paragraphs are clearly separated"
  fi
  case $profile in
    academic) side_margin=90 ;;
    *) side_margin=70.86614173 ;;
  esac
  # A hyphen at the end of a justified line may hang a little into the margin.
  if awk -F'"' -v margin="$side_margin" '
    /<page / { width = $2 }
    /<word / { if (left == "" || $2 < left) left = $2; if ($6 > right) right = $6 }
    END { exit !(left > margin - 1 && left < margin + 1 && right < width - margin + 4) }
  ' "$elements/rhythm.html"; then
    pass "$profile text keeps its side margins"
  else
    fail "$profile text keeps its side margins"
  fi
  # Justified lines stretch their spaces; ragged lines keep the natural one, which
  # the last line of the paragraph shows.
  if awk -F'"' -v ragged="$([ "$profile" = technical ] && echo 1 || echo 0)" '
    />Second<\/word>/ { exit }
    /<word / {
      if ($4 - top < 1 && top - $4 < 1) {
        gap = $2 - right
        if (gap > widest) widest = gap
      }
      top = $4; right = $6
    }
    END { stretched = widest > gap + 0.2; exit !(gap > 0 && stretched != ragged) }
  ' "$elements/rhythm.html"; then
    pass "$profile paragraphs use their alignment"
  else
    fail "$profile paragraphs use their alignment"
  fi
done

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' '## Heading' '' \
    '> Quoted words.' '' '## Heading' '' 'Plain words.'
} > "$elements/quote.md"
run_status "block quote conversion succeeds" 0 \
  "$CLI" "$elements/quote.md" "$OUTPUT/quote.pdf"
pdftotext "$OUTPUT/quote.pdf" - | tr -s '\n\f' '  ' > "$elements/quote.txt"
if [ "$(cat "$elements/quote.txt")" = "Heading Quoted words. Heading Plain words. " ]; then
  pass "block quotes add no decorative mark"
else
  fail "block quotes add no decorative mark"
fi
pdftocairo -svg "$OUTPUT/quote.pdf" "$elements/quote.svg"
assert_contains "block quotes keep the gold bar" 'fill="rgb(76.0' "$elements/quote.svg"
assert_contains "block quotes keep the pale fill" 'fill="rgb(97.2' "$elements/quote.svg"
pdftotext -bbox "$OUTPUT/quote.pdf" "$elements/quote.html"
if awk -F'"' '
  />Heading<\/word>/ { bottom = $8 }
  />Quoted<\/word>/ { quoted = $4 - bottom }
  />Plain<\/word>/ { plain = $4 - bottom }
  END { exit !(quoted > plain && quoted <= plain + 9) }
' "$elements/quote.html"; then
  pass "a quote follows its heading as closely as text plus its inset"
else
  fail "a quote follows its heading as closely as text plus its inset"
fi
run_status "academic block quote conversion succeeds" 0 \
  "$CLI" --profile academic "$elements/quote.md" "$OUTPUT/quote-academic.pdf"
for quote in quote quote-academic; do
  pdffonts "$OUTPUT/$quote.pdf" > "$elements/$quote.fonts"
  if awk 'NR > 2 { fonts++; if (tolower($1) ~ /italic|oblique/) bad = 1 }
      END { exit bad || !fonts }' "$elements/$quote.fonts"; then
    pass "$quote text is upright"
  else
    fail "$quote text is upright"
  fi
done
pdftocairo -svg "$OUTPUT/quote-academic.pdf" "$elements/quote-academic.svg"
assert_not_contains "academic block quotes have neither fill nor bar" \
  '<path fill-rule=' "$elements/quote-academic.svg"
pdftotext -bbox "$OUTPUT/quote-academic.pdf" "$elements/quote-academic.html"
if awk -F'"' '
  />Quoted<\/word>/ { quoted = $2 }
  />Plain<\/word>/ { plain = $2 }
  END { exit !(plain > 0 && quoted > plain + 9) }
' "$elements/quote-academic.html"; then
  pass "academic block quotes are indented"
else
  fail "academic block quotes are indented"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' 'Sample prose.' '' \
    '| Weight | Other |' '|:--|:--|' '| Weight | Sample |' '| third | row |'
} > "$elements/table.md"
for profile in general:11 technical:10.5 report:11 academic:11; do
  text_size=${profile#*:}
  profile=${profile%:*}
  run_status "$profile table typography conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/table.md" "$OUTPUT/table-$profile.pdf"
  pdftotext -bbox "$OUTPUT/table-$profile.pdf" "$elements/table.html"
  if awk -F'"' -v text_size="$text_size" '
    />Sample<\/word>/ { height[++count] = $8 - $4 }
    END {
      if (count != 2) exit 1
      size = text_size * height[2] / height[1]
      exit !(size > 8.9 && size < 9.1)
    }
  ' "$elements/table.html"; then
    pass "$profile table text is 9pt"
  else
    fail "$profile table text is 9pt"
  fi
  # The bold header word is the widest of its column, so it ends at the inset.
  if awk -F'"' '
    />Weight<\/word>/ && !right { right = $6 }
    />Other<\/word>/ { left = $2 }
    END { exit !(right > 0 && left - right > 9.5) }
  ' "$elements/table.html"; then
    pass "$profile table columns are clearly separated"
  else
    fail "$profile table columns are clearly separated"
  fi
  pdftocairo -svg "$OUTPUT/table-$profile.pdf" "$elements/table-$profile.svg"
  # Only the header row may have a fill, and Academic has none: its black paths
  # are the outer rules. No line may be vertical.
  if awk -v profile="$profile" '
    /^<path fill-rule=/ && !/fill="rgb\(0%/ { fills++; if (!/fill="rgb\(94\.1/) bad = 1 }
    /stroke-width=/ { split(substr($0, index($0, " d=\"M ") + 6), point, " ")
      lines++; if (point[4] - point[1] < 5) bad = 1 }
    END { exit bad || !lines || (profile == "academic" ? fills > 0 : !fills) }
  ' "$elements/table-$profile.svg"; then
    pass "$profile table has horizontal lines and no fill in its body rows"
  else
    fail "$profile table has horizontal lines and no fill in its body rows"
  fi
done
# Typst embeds Libertinus Serif, so Academic always has a real bold face.
pdftotext -bbox "$OUTPUT/table-academic.pdf" "$elements/table.html"
if awk -F'"' '
  />Weight<\/word>/ { width[++count] = $6 - $2 }
  END { exit !(count == 2 && width[1] > width[2] * 1.02) }
' "$elements/table.html"; then
  pass "table header row is bold"
else
  fail "table header row is bold"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
  term=10
  while [ "$term" -lt 70 ]; do
    printf 'TERM%s\n: DEFINITION%s' "$term" "$term"
    term_words=$((term % 7 * 9))
    while [ "$term_words" -gt 0 ]; do
      printf ' filler'
      term_words=$((term_words - 1))
    done
    printf '\n\n'
    term=$((term + 1))
  done
} > "$elements/terms.md"
for profile in general technical report academic; do
  run_status "$profile definition flow conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/terms.md" "$OUTPUT/terms.pdf"
  pdftotext -bbox "$OUTPUT/terms.pdf" "$elements/terms.html"
  if awk -F'"' '
    /<page / { page++; bottom = 0 }
    />TERM[0-9]+<\/word>/ {
      if (bottom) entry = $4 - bottom
      terms++; term_page = page; left = $2; top = $4; term_bottom = $8
    }
    />DEFINITION[0-9]+<\/word>/ {
      definitions++
      if (page != term_page || $2 < left + 8 || $4 < term_bottom - 4) bad = 1
      if (bottom && entry < 1.5 * ($4 - term_bottom)) bad = 1
    }
    /<word / { bottom = $8 }
    END { exit bad || terms != 60 || definitions != 60 || page < 3 }
  ' "$elements/terms.html"; then
    pass "$profile terms sit above their indented definitions on one page"
  else
    fail "$profile terms sit above their indented definitions on one page"
  fi
done

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' \
    '- One' '  - Two' '    - Three' '' 'Between.' '' \
    '- [x] Done' '- [ ] Pending' '  - Inner' '  - [x] Subtask' '- Regular' '' \
    'Between.' ''
  printf '%s' '- [ ] Wrapped'
  task_word=0
  while [ "$task_word" -lt 60 ]; do
    printf ' wrap'
    task_word=$((task_word + 1))
  done
  printf '\n\n  Continued\n'
} > "$elements/lists.md"
run_status "list marker conversion succeeds" 0 \
  "$CLI" "$elements/lists.md" "$OUTPUT/lists.pdf"
pdftotext -layout "$OUTPUT/lists.pdf" - | tr -d '\f' |
  sed 's/^ *//; s/  */ /g; /^$/d' > "$elements/lists.txt"
for list_line in '• One' '– Two' '· Three'; do
  if grep -Fx "$list_line" "$elements/lists.txt" >/dev/null; then
    pass "list level uses its marker: $list_line"
  else
    fail "list level uses its marker: $list_line"
  fi
done
for list_line in '☒ Done' '☐ Pending' '– Inner' '☒ Subtask' '• Regular'; do
  if grep -Fx "$list_line" "$elements/lists.txt" >/dev/null; then
    pass "task list shows only the expected marker: $list_line"
  else
    fail "task list shows only the expected marker: $list_line"
  fi
done
pdftotext -bbox "$OUTPUT/lists.pdf" "$elements/lists.html"
if awk -F'"' '
  function near(value) { return value - left < 0.5 && left - value < 0.5 }
  />Wrapped<\/word>/ { left = $2; top = $4 }
  />wrap<\/word>/ && $4 > top + 1 { top = $4; lines++; if (!near($2)) bad = 1 }
  />Continued<\/word>/ { continued = near($2) }
  END { exit bad || !lines || !continued }
' "$elements/lists.html"; then
  pass "wrapped task text keeps its hanging indent"
else
  fail "wrapped task text keeps its hanging indent"
fi

if awk -F'"' '
  />One<\/word>/ { one = $4 }
  />Two<\/word>/ { bullets = $4 - one }
  />Done<\/word>/ { done = $4 }
  />Pending<\/word>/ { tasks = $4 - done }
  END { exit !(bullets > 0 && tasks < bullets + 0.5 && tasks > bullets - 0.5) }
' "$elements/lists.html"; then
  pass "task items keep the line spacing of bullets"
else
  fail "task items keep the line spacing of bullets"
fi

{
  printf '%s\n' '---' 'title: Contrast' 'subtitle: Subtitle' \
    'date: 2026-01-01' '---' '' '#### Fourth level' '' \
    'Body with ~~struck text~~ and a note.[^1]' '' \
    '| A | B |' '|:--|:--|' '| a | ~~b~~ |' '' ': Caption' '' '[^1]: Footnote.'
} > "$elements/contrast.md"
for profile in general technical report academic; do
  run_status "$profile secondary text conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/contrast.md" "$OUTPUT/contrast.pdf"
  pdftohtml -xml -hidden -i "$OUTPUT/contrast.pdf" "$elements/contrast" >/dev/null 2>&1
  # The table header is the darkest fill behind secondary text, except on the
  # dark Academic cover; the page number is white over the accent color.
  if awk -v profile="$profile" "$contrast_functions"'
    /<page / {
      dark = profile == "academic" && /number="1"/
      background = luminance(dark ? "22344b" : "f0f4f8")
    }
    /<fontspec / {
      match($0, /color="#[0-9a-fA-F]+"/)
      color = tolower(substr($0, RSTART + 8, 6))
      if (color == "ffffff") next
      if (!(color in seen)) { seen[color] = 1; colors++ }
      if (contrast(background, color) < 4.5) {
        print "low contrast: #" color > "/dev/stderr"; bad = 1
      }
    }
    END { exit bad || colors < 3 }
  ' "$elements/contrast.xml"; then
    pass "$profile secondary text keeps 4.5:1 contrast"
  else
    fail "$profile secondary text keeps 4.5:1 contrast"
  fi
done
sed '/^  toc: true$/a\
  header:\
    text: EXPLICIT_HEADER
' "$elements/front.md" > "$elements/front-header.md"
run_status "explicit header with contents conversion succeeds" 0 \
  "$CLI" "$elements/front-header.md" "$OUTPUT/front-header.pdf"
pdftotext -f 2 -l 2 "$OUTPUT/front-header.pdf" "$elements/front-header.txt"
assert_contains "contents page keeps an explicit running header" \
  "EXPLICIT_HEADER" "$elements/front-header.txt"

{
  printf '%s\n' '# Long alert' '' '> [!NOTE]' '> ALERT_START'
  alert_line=0
  while [ "$alert_line" -lt 80 ]; do
    printf '>\n> Alert paragraph %s.\n' "$alert_line"
    alert_line=$((alert_line + 1))
  done
  printf '>\n> ALERT_END\n'
} > "$elements/long-alert.md"
run_status "alert taller than a page conversion succeeds" 0 \
  "$CLI" "$elements/long-alert.md" "$OUTPUT/long-alert.pdf"
pdftotext "$OUTPUT/long-alert.pdf" "$elements/long-alert.txt"
if awk '
  BEGIN { RS = "\f" }
  /ALERT_START/ { first = NR }
  /ALERT_END/ { last = NR }
  { paragraphs += gsub(/Alert paragraph/, "") }
  END { exit !(first && last > first && paragraphs == 80) }
' "$elements/long-alert.txt"; then
  pass "alert taller than a page still breaks without losing content"
else
  fail "alert taller than a page still breaks without losing content"
fi

# The heading page must hold the first rows of a table about one page tall.
stranded=
for rows in 32 35 38 41 44; do
  {
    printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
    for spacer in 1 2 3 4 5; do printf 'Spacer %s.\n\n' "$spacer"; done
    printf '# PARENT\n\n## CHILD\n\n| Key | Value |\n|:--|:--|\n'
    row=1
    while [ "$row" -le "$rows" ]; do
      printf '| ROW%s | value |\n' "$row"
      row=$((row + 1))
    done
  } > "$elements/tall-table.md"
  run_status "table of $rows rows conversion succeeds" 0 \
    "$CLI" "$elements/tall-table.md" "$OUTPUT/tall-table.pdf"
  pdftotext "$OUTPUT/tall-table.pdf" "$elements/tall-table.txt"
  # The running header repeats PARENT, so CHILD locates the headings.
  awk '
    BEGIN { RS = "\f" }
    /CHILD/ { found = /ROW1\n/ && /ROW2\n/ }
    END { exit !found }
  ' "$elements/tall-table.txt" || stranded="$stranded $rows"
done
if [ -z "$stranded" ]; then
  pass "headings stay with the first rows of a nearly full-page table"
else
  printf '  stranded at rows:%s\n' "$stranded" >&2
  fail "headings stay with the first rows of a nearly full-page table"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
  table=10
  while [ "$table" -lt 40 ]; do
    [ $((table % 3)) -ne 0 ] || printf 'Spacer paragraph.\n\n'
    printf '| CELL%s[^cell%s] | Value |\n|:--|:--|\n| a | b |\n| c | d |\n| e | f |\n\n' \
      "$table" "$table"
    printf ': CAPTION%s[^caption%s]\n\n' "$table" "$table"
    printf '[^cell%s]: NOTECELL%s.\n\n[^caption%s]: NOTECAPTION%s.\n\n' \
      "$table" "$table" "$table" "$table"
    table=$((table + 1))
  done
} > "$elements/table-notes.md"
for profile in general technical; do
  run_status "$profile table note flow conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/table-notes.md" "$OUTPUT/table-notes.pdf"
  pdftotext "$OUTPUT/table-notes.pdf" "$elements/table-notes.txt"
  # Typst keeps the first note of a block on its page; a later one that does not
  # fit may follow, but no note may come before its reference.
  if awk '
    BEGIN { RS = "\f" }
    { page = $0; gsub(/NOTECELL/, "cellnote", page); gsub(/NOTECAPTION/, "captionnote", page)
      for (id = 10; id < 40; id++) {
        if (index(page, "CAPTION" id)) { reference[id] = NR; total++ }
        if (index(page, "captionnote" id)) first[id] = NR
        if (index(page, "cellnote" id)) second[id] = NR } }
    END {
      for (id = 10; id < 40; id++)
        if (first[id] != reference[id] || second[id] < reference[id]) bad = 1
      exit bad || total != 30 || NR < 3
    }
  ' "$elements/table-notes.txt"; then
    pass "$profile table notes never come before their table"
  else
    fail "$profile table notes never come before their table"
  fi
done

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' '# Counted' ''
  for level in 1 2 3 4 5 6; do
    printf '######' | cut -c "1-$level" | tr -d '\n'
    printf ' Plain%s {.unnumbered}\n\nText.\n\n' "$level"
  done
  printf '## Nested\n'
} > "$elements/unnumbered.md"
for profile in technical report academic; do
  run_status "$profile unnumbered heading conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/unnumbered.md" "$OUTPUT/unnumbered.pdf"
  pdftotext -layout "$OUTPUT/unnumbered.pdf" - | sed 's/^ *//; s/  */ /g' \
    > "$elements/unnumbered.txt"
  if [ "$(grep -Ec '^Plain[1-6]$' "$elements/unnumbered.txt")" -eq 6 ] &&
     grep -Fx '1 Counted' "$elements/unnumbered.txt" >/dev/null &&
     grep -Fx '1.1 Nested' "$elements/unnumbered.txt" >/dev/null; then
    pass "$profile unnumbered headings print no number at any level"
  else
    fail "$profile unnumbered headings print no number at any level"
  fi
done

# Joined characters may use only the glyphs that separate characters use.
{
  printf '%s\n' '---' 'title: "Title a -> b"' 'subtitle: "Sub a => b"' 'md2pdf:' \
    '  toc: false' '  footer: {text: "Foot a <- b"}' '---' '' 'First a -> b page.' '' \
    '## Head a -> b --> c' '' 'Prose a -> b => c <- d --> e <-> f.' '' \
    '| Col a -> b |' '|:--|' '| Cell a => b |'
} > "$elements/arrows.md"
sed '/^---$/!{ /^|:--|$/!{ s/<->/< - >/g; s/-->/- - >/g; s/->/- >/g; s/=>/= >/g; s/<-/< -/g; }; }' \
  "$elements/arrows.md" > "$elements/arrows-apart.md"
for arrows in arrows arrows-apart; do
  run_status "$arrows conversion succeeds" 0 \
    "$CLI" "$elements/$arrows.md" "$OUTPUT/$arrows.pdf"
  for page in 1 2; do
    pdftocairo -svg -f "$page" -l "$page" "$OUTPUT/$arrows.pdf" - |
      grep -c '<g id="glyph-'
  done > "$elements/$arrows.count"
done
if [ "$(awk '$1 > 9' "$elements/arrows.count" | grep -c .)" -eq 2 ] &&
   cmp "$elements/arrows.count" "$elements/arrows-apart.count" >/dev/null; then
  pass "typed arrows are not drawn as ligatures"
else
  fail "typed arrows are not drawn as ligatures"
fi
pdftotext "$OUTPUT/arrows.pdf" "$elements/arrows.txt"
assert_contains "typed arrows keep their characters" \
  "Prose a -> b => c <- d --> e <-> f." "$elements/arrows.txt"

# shellcheck disable=SC2016 # The backticks are literal Markdown code.
printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
  '  header: false' '  footer: false' '---' '' '- [ ]' '- [x]' '- [ ] Named' '- `[ ]`' \
  > "$elements/empty-task.md"
run_status "empty task conversion succeeds" 0 \
  "$CLI" "$elements/empty-task.md" "$OUTPUT/empty-task.pdf"
if [ "$(pdftotext -layout "$OUTPUT/empty-task.pdf" - | tr -d '\f' |
    tr -s ' \n' '  ' | sed 's/^ *//; s/ *$//')" = '☐ ☒ ☐ Named • [ ]' ]; then
  pass "empty task items show only their checkbox"
else
  fail "empty task items show only their checkbox"
fi

# Rename the rule in the output of Pandoc to emulate the versions around 3.10.
for rule_name in divider horizontalrule; do
  rule_bin=$elements/pandoc-$rule_name
  mkdir -p "$rule_bin"
  case $rule_name in
    divider) rule_edit='s/^#horizontalrule$/#divider()/' ;;
    horizontalrule) rule_edit='s/^#divider()$/#horizontalrule/' ;;
  esac
  # shellcheck disable=SC2016 # The generated script expands its own variables.
  {
    printf '#!/bin/sh\n'
    printf 'case " $* " in *" --to=typst "*) ;; *) exec "$REAL_PANDOC" "$@" ;; esac\n'
    printf '"$REAL_PANDOC" "$@" > "$RULE_OUTPUT" || exit\n'
    printf 'sed "$RULE_EDIT" "$RULE_OUTPUT"\n'
  } > "$rule_bin/pandoc"
  chmod +x "$rule_bin/pandoc"
  run_status "$rule_name conversion succeeds" 0 \
    env PATH="$rule_bin:$PATH" REAL_PANDOC="$(command -v pandoc)" \
      RULE_EDIT="$rule_edit" RULE_OUTPUT="$elements/$rule_name.typ" \
      "$CLI" "$elements/rule.md" "$OUTPUT/$rule_name.pdf"
  pdftotext -bbox "$OUTPUT/$rule_name.pdf" - | grep '<word' \
    > "$elements/$rule_name.words"
done
if grep -F '>After<' "$elements/divider.words" >/dev/null &&
   cmp "$elements/divider.words" "$elements/horizontalrule.words" >/dev/null; then
  pass "horizontal rules take the same space with every Pandoc version"
else
  fail "horizontal rules take the same space with every Pandoc version"
fi

# An alert that fits at the page width can be taller than a page in its cell.
{
  cell_rule='+----------+------------------------------------------------------------+'
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' '' "$cell_rule"
  printf '| %-8s | %-58s |\n' '::: note' 'Side'
  cell_word=100
  while [ "$cell_word" -lt 300 ]; do
    printf '| %-8s | %-58s |\n' "CELL$cell_word" ''
    cell_word=$((cell_word + 1))
  done
  printf '| %-8s | %-58s |\n%s\n' ':::' '' "$cell_rule"
} > "$elements/cell-alert.md"
run_status "alert in a narrow cell conversion succeeds" 0 \
  "$CLI" "$elements/cell-alert.md" "$OUTPUT/cell-alert.pdf"
if [ "$(pdftotext "$OUTPUT/cell-alert.pdf" - | grep -o 'CELL[0-9]*' |
    sort -u | grep -c .)" -eq 200 ]; then
  pass "an alert in a narrow cell loses no content"
else
  fail "an alert in a narrow cell loses no content"
fi

printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' '' \
  '+------------------+------------------+' '| Weight           | Other            |' \
  '+------------------+------------------+' '| Weight           | Other            |' \
  '+==================+==================+' '| Weight           | Other            |' \
  '+------------------+------------------+' > "$elements/header-rows.md"
run_status "multi-row table header conversion succeeds" 0 \
  "$CLI" --profile academic "$elements/header-rows.md" "$OUTPUT/header-rows.pdf"
pdftotext -bbox "$OUTPUT/header-rows.pdf" "$elements/header-rows.html"
if awk -F'"' '
  />Weight<\/word>/ { width[++count] = $6 - $2 }
  END { exit !(count == 3 && width[1] > width[3] * 1.02 && width[2] > width[3] * 1.02) }
' "$elements/header-rows.html"; then
  pass "every row of a multi-row table header is bold"
else
  fail "every row of a multi-row table header is bold"
fi
# A rule is a stroked path, whose transform ends with the vertical position, or a
# thin filled one, whose corners give its height.
for table in table-academic header-rows; do
  pdftocairo -svg "$OUTPUT/$table.pdf" - | awk '
    /stroke-width=/ {
      match($0, /stroke-width="[0-9.]+"/)
      width = substr($0, RSTART + 14, RLENGTH - 15)
      match($0, /matrix\([^)]*\)/)
      count = split(substr($0, RSTART + 7, RLENGTH - 8), matrix, /, */)
      print matrix[count], width
    }
    /^<path fill-rule=/ {
      count = split(substr($0, index($0, " d=\"M ") + 6), point, " ")
      low = high = point[2]
      for (i = 5; i <= count && i <= 11; i += 3) {
        if (point[i] < low) low = point[i]
        if (point[i] > high) high = point[i]
      }
      printf "%s %.1f\n", low, high - low
    }
  ' | sort -n > "$elements/$table.rules"
done
if [ "$(awk '{ printf "%s ", $2 }' "$elements/table-academic.rules")" = "0.8 0.5 0.8 " ]; then
  pass "academic tables have exactly three rules"
else
  fail "academic tables have exactly three rules"
fi
pdftotext -bbox "$OUTPUT/header-rows.pdf" "$elements/header-rows.html"
if awk -F'"' '
  FNR == NR { if (/>Weight<\/word>/) top[++words] = $4; next }
  # The page header and footer have rules of the same width.
  { split($0, field, " ")
    if (field[2] == 0.5 && field[1] > top[1] && field[1] < top[3] + 20) {
      rule = field[1]; rules++ } }
  END { exit !(rules == 1 && rule > top[2] && rule < top[3] + 3) }
' "$elements/header-rows.html" "$elements/header-rows.rules"; then
  pass "the inner academic rule follows the last header row"
else
  fail "the inner academic rule follows the last header row"
fi
# An alert in a deep list is much narrower, and so taller, than on the full page.
{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' '---' ''
  for alert_words in 280 300 320 340 360 380; do
    indent=
    for level in 1 2 3 4 5 6 7 8; do
      printf '%s- level %s\n\n' "$indent" "$level"
      indent="$indent    "
    done
    printf '%s> [!NOTE]\n%s> DEEP' "$indent" "$indent"
    word=1
    while [ "$word" -lt "$alert_words" ]; do
      printf ' DEEP'
      word=$((word + 1))
    done
    printf '\n\nEnd of list.\n\n'
  done
} > "$elements/deep-alert.md"
run_status "deeply nested alert conversion succeeds" 0 \
  "$CLI" "$elements/deep-alert.md" "$OUTPUT/deep-alert.pdf"
pdftotext -bbox "$OUTPUT/deep-alert.pdf" "$elements/deep-alert.html"
if awk -F'"' '
  /<page / { bottom = $4 - 79 }
  />DEEP<\/word>/ && $8 <= bottom { words++ }
  END { exit words != 1980 }
' "$elements/deep-alert.html"; then
  pass "deeply nested alerts keep all their text inside the page body"
else
  fail "deeply nested alerts keep all their text inside the page body"
fi

{
  printf '%s\n' '---' 'md2pdf:' '  cover: false' '  toc: false' \
    '  header: false' '  footer: false' '---' '' 'Reference.[^1]' '' \
    '| Key | Value |' '|:--|:--|' '| a | b |' '' ': Tablecap words' '' \
    '![Imagecap words](mark.svg)' '' \
    '> [!NOTE]' '> Alertbody words.' ''
  printf '[^1]: NOTESTART'
  note_word=0
  # Too short to hyphenate, so every line starts with a whole word.
  while [ "$note_word" -lt 120 ]; do
    printf ' note'
    note_word=$((note_word + 1))
  done
  printf '\n\n    NOTEAGAIN\n'
} > "$elements/labels.md"
cp "$SOURCE/assets/mark.svg" "$elements/"
for profile in general technical report academic; do
  run_status "$profile label conversion succeeds" 0 \
    "$CLI" --profile "$profile" "$elements/labels.md" "$OUTPUT/labels.pdf"
  pdftotext -bbox "$OUTPUT/labels.pdf" "$elements/labels.html"
  pdftohtml -xml -hidden -i "$OUTPUT/labels.pdf" "$elements/labels" >/dev/null 2>&1
  if grep -E '<b>Table[^<]*1: ?</b>' "$elements/labels.xml" >/dev/null &&
     grep -E '<b>Figure[^<]*1: ?</b>' "$elements/labels.xml" >/dev/null &&
     ! grep -E '<b>[^/]*(Table|Image)cap' "$elements/labels.xml" >/dev/null; then
    pass "$profile caption labels are bold"
  else
    fail "$profile caption labels are bold"
  fi
  # The space inside the caption text is the reference for the one before it.
  if awk -F'"' '
    />1:<\/word>/ { label = $6 }
    />(Table|Image)cap<\/word>/ { before = $2 - label; end = $6 }
    />words<\/word>/ && end { space = $2 - end; captions++; end = 0
      if (before < space * 0.7 || before > space * 1.4) bad = 1 }
    END { exit bad || captions != 2 }
  ' "$elements/labels.html"; then
    pass "$profile caption labels are followed by one space"
  else
    fail "$profile caption labels are followed by one space"
  fi
  if awk -F'"' '
    />Note<\/word>/ { label = $8 }
    />Alertbody<\/word>/ { gap = $4 - label; found = 1 }
    END { exit !(found && gap > 0 && gap < 6) }
  ' "$elements/labels.html"; then
    pass "$profile alert labels sit close to their text"
  else
    fail "$profile alert labels sit close to their text"
  fi
  if awk -F'"' '
    function near(value) { return value - left < 0.5 && left - value < 0.5 }
    />1<\/word>/ { number = $6 }
    />NOTESTART<\/word>/ { left = $2; top = $4; gap = left - number }
    />note<\/word>/ && $4 > top + 1 { top = $4; lines++; if (!near($2)) bad = 1 }
    />NOTEAGAIN<\/word>/ { again = near($2) }
    END { exit bad || !(number > 0 && gap > 2 && gap < 9 && lines && again) }
  ' "$elements/labels.html"; then
    pass "$profile footnotes hang from their number"
  else
    fail "$profile footnotes hang from their number"
  fi
  if awk -F'"' '
    /#1">1 ?<\/a>/ { link[++links] = $2 }
    /NOTESTART/ { note = $2 }
    END {
      for (i = 1; i <= links; i++) if (note - link[i] < 12 && link[i] - note < 12) back++
      exit back != 1
    }
  ' "$elements/labels.xml"; then
    pass "$profile footnote numbers link back to their reference"
  else
    fail "$profile footnote numbers link back to their reference"
  fi
done
# --- End element rendering ---

run_status "wide table conversion succeeds" 0 \
  "$CLI" "$SOURCE/wide-table.md" "$OUTPUT/wide-table.pdf"
pdfinfo -f 1 -l 3 "$OUTPUT/wide-table.pdf" > "$TMP_ROOT/wide.info"
if awk '$1 == "Page" && $2 == 1 && $3 == "size:" { if ($4 < $6) found=1 } END { exit !found }' \
  "$TMP_ROOT/wide.info"; then pass "page before wide table is portrait"; else fail "page before wide table is portrait"; fi
if awk '$1 == "Page" && $2 == 2 && $3 == "size:" { if ($4 > $6) found=1 } END { exit !found }' \
  "$TMP_ROOT/wide.info"; then pass "wide table page is landscape"; else fail "wide table page is landscape"; fi
if awk '$1 == "Page" && $2 == 3 && $3 == "size:" { if ($4 < $6) found=1 } END { exit !found }' \
  "$TMP_ROOT/wide.info"; then pass "page after wide table returns to portrait"; else fail "page after wide table returns to portrait"; fi
pdftotext -f 2 -l 2 "$OUTPUT/wide-table.pdf" "$TMP_ROOT/wide-page-2.txt"
pdftotext -f 3 -l 3 "$OUTPUT/wide-table.pdf" "$TMP_ROOT/wide-page-3.txt"
assert_contains "wide table content is on landscape page" "Foxtrot" "$TMP_ROOT/wide-page-2.txt"
assert_contains "post-table content is restored" "PORTRAIT AFTER" "$TMP_ROOT/wide-page-3.txt"
run_status "wide table page rasterizes" 0 \
  pdftoppm -f 2 -singlefile -png -r 96 "$OUTPUT/wide-table.pdf" "$TMP_ROOT/wide-table"

typst_proxy_bin=$TMP_ROOT/typst-proxy-bin
mkdir -p "$typst_proxy_bin"
cp "$SOURCE/typst-proxy" "$typst_proxy_bin/typst"
chmod +x "$typst_proxy_bin/typst"
real_typst=$(command -v typst)

run_status "successful Typst warnings remain visible" 0 \
  env PATH="$typst_proxy_bin:$PATH" MD2PDF_REAL_TYPST="$real_typst" \
    MD2PDF_TYPST_MODE=warning \
    "$CLI" "$SOURCE/simple.md" "$OUTPUT/typst-warning.pdf"
assert_contains "successful Typst diagnostic is preserved" \
  "warning: representative missing-glyph diagnostic" "$last_stderr"

typst fonts > "$TMP_ROOT/typst-fonts.txt"
for profile in general technical report academic; do
  case $profile in
    academic) body_font="Libertinus Serif" ;;
    *) body_font="Liberation Sans" ;;
  esac
  run_status "$profile missing preferred fonts use fallbacks" 0 \
    env PATH="$typst_proxy_bin:$PATH" MD2PDF_REAL_TYPST="$real_typst" \
      MD2PDF_TYPST_MODE=missing-font \
      "$CLI" --profile "$profile" "$SOURCE/simple.md" \
        "$OUTPUT/missing-preferred-font.pdf"
  missing_font_stderr=$last_stderr
  assert_contains "$profile missing body font diagnostic names the family" \
    "preferred body font is unavailable: $body_font;" "$missing_font_stderr"
  assert_contains "$profile missing code font diagnostic names the family" \
    "preferred mono font is unavailable: JetBrains Mono;" "$missing_font_stderr"

  # The preferred families are optional on a host, so check embedding when present.
  pdffonts "$OUTPUT/profile-$profile.pdf" > "$TMP_ROOT/profile-$profile.fonts"
  for preferred_font in "$body_font" "JetBrains Mono"; do
    if grep -Fx "$preferred_font" "$TMP_ROOT/typst-fonts.txt" >/dev/null 2>&1; then
      assert_contains "$profile embeds $preferred_font" \
        "+$(printf '%s' "$preferred_font" | tr -d ' ')" \
        "$TMP_ROOT/profile-$profile.fonts"
    fi
  done
done

printf 'existing target\n' > "$OUTPUT/typst-failure.pdf"
cp "$OUTPUT/typst-failure.pdf" "$TMP_ROOT/typst-failure.expected"
run_status "Typst failure preserves full diagnostics" 6 \
  env PATH="$typst_proxy_bin:$PATH" MD2PDF_REAL_TYPST="$real_typst" \
    MD2PDF_TYPST_MODE=fail \
    "$CLI" "$SOURCE/simple.md" "$OUTPUT/typst-failure.pdf"
typst_failure_stderr=$last_stderr
assert_contains "Typst failure retains primary diagnostic" \
  "representative Typst compilation failure" "$typst_failure_stderr"
assert_contains "Typst failure retains diagnostic detail" \
  "diagnostic detail is preserved" "$typst_failure_stderr"
if cmp "$OUTPUT/typst-failure.pdf" "$TMP_ROOT/typst-failure.expected" >/dev/null 2>&1; then
  pass "Typst failure preserves the existing PDF"
else
  fail "Typst failure preserves the existing PDF"
fi

install_home=$TMP_ROOT/install-home
install_bin=$TMP_ROOT/install-xdg-bin
install_data=$TMP_ROOT/install-xdg-data
mkdir -p "$install_home" "$install_bin" "$install_data"
macos_tmpdir=$TMP_ROOT/macos-tmp/
mkdir -p "$macos_tmpdir"
run_status "installer accepts paths constructed from macOS-style TMPDIR" 0 \
  env HOME="$install_home" XDG_BIN_HOME="${macos_tmpdir}/install-bin" \
    XDG_DATA_HOME="${macos_tmpdir}/install-data" "$ROOT/install.sh" --dry-run
run_status "installer accepts a constructed double separator" 0 \
  "$ROOT/install.sh" --prefix "$TMP_ROOT//double-separator-prefix" --dry-run
run_status "default XDG installation dry-run succeeds" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    "$ROOT/install.sh" --dry-run
assert_contains "installation dry-run reports version" \
  "Would install md2pdf 0.3.0" "$last_stdout"
assert_absent "installation dry-run creates no launcher" "$install_bin/md2pdf"
assert_absent "installation dry-run creates no runtime" "$install_data/md2pdf"

previous_prefix=$TMP_ROOT/previous-prefix
mkdir -p "$previous_prefix/bin" "$previous_prefix/share/md2pdf"
create_previous_launcher "$previous_prefix/bin/md2pdf"
printf '%s\n%s\n%s\n' 'md2pdf-install 0.2.0' \
  "bin=$previous_prefix/bin/md2pdf" "data=$previous_prefix/share/md2pdf" \
  > "$previous_prefix/share/md2pdf/.install-manifest"
run_status "managed 0.2.0 installation upgrades to 0.3.0" 0 \
  "$ROOT/install.sh" --prefix "$previous_prefix"
run_status "upgraded previous launcher reports version 0.3.0" 0 \
  "$previous_prefix/bin/md2pdf" --version
assert_contains "upgraded previous launcher uses the public version" \
  "md2pdf 0.3.0" "$last_stdout"
assert_contains "upgraded previous marker records version 0.3.0" \
  "md2pdf-install 0.3.0" "$previous_prefix/share/md2pdf/.install-manifest"

legacy_prefix=$TMP_ROOT/legacy-prefix
mkdir -p "$legacy_prefix/bin" "$legacy_prefix/share/md2pdf"
create_legacy_launcher "$legacy_prefix/bin/md2pdf"
printf '%s\n%s\n%s\n' 'md2pdf-install 0.1.0' \
  "bin=$legacy_prefix/bin/md2pdf" "data=$legacy_prefix/share/md2pdf" \
  > "$legacy_prefix/share/md2pdf/.install-manifest"
run_status "managed 0.1.0 installation upgrades to 0.3.0" 0 \
  "$ROOT/install.sh" --prefix "$legacy_prefix"
run_status "upgraded legacy launcher reports version 0.3.0" 0 \
  "$legacy_prefix/bin/md2pdf" --version
assert_contains "upgraded legacy launcher uses the public version" \
  "md2pdf 0.3.0" "$last_stdout"
assert_contains "upgraded legacy marker records version 0.3.0" \
  "md2pdf-install 0.3.0" "$legacy_prefix/share/md2pdf/.install-manifest"

mismatched_legacy_prefix=$TMP_ROOT/mismatched-legacy-prefix
mkdir -p "$mismatched_legacy_prefix/bin" "$mismatched_legacy_prefix/share/md2pdf"
cp "$CLI" "$mismatched_legacy_prefix/bin/md2pdf"
printf '%s\n%s\n%s\n' 'md2pdf-install 0.1.0' \
  "bin=$mismatched_legacy_prefix/bin/md2pdf" \
  "data=$mismatched_legacy_prefix/share/md2pdf" \
  > "$mismatched_legacy_prefix/share/md2pdf/.install-manifest"
cp "$mismatched_legacy_prefix/bin/md2pdf" "$TMP_ROOT/mismatched-launcher.expected"
cp "$mismatched_legacy_prefix/share/md2pdf/.install-manifest" "$TMP_ROOT/mismatched-marker.expected"
run_status "legacy marker with a 0.3.0 launcher is refused" 1 \
  "$ROOT/install.sh" --prefix "$mismatched_legacy_prefix"
assert_contains "mismatched legacy ownership reports an unmanaged launcher" \
  "refusing to replace an unmanaged launcher" "$last_stderr"
if cmp "$mismatched_legacy_prefix/bin/md2pdf" "$TMP_ROOT/mismatched-launcher.expected" >/dev/null 2>&1 &&
   cmp "$mismatched_legacy_prefix/share/md2pdf/.install-manifest" "$TMP_ROOT/mismatched-marker.expected" >/dev/null 2>&1; then
  pass "mismatched legacy ownership evidence remains unchanged"
else
  fail "mismatched legacy ownership evidence remains unchanged"
fi

malformed_legacy_prefix=$TMP_ROOT/malformed-legacy-prefix
mkdir -p "$malformed_legacy_prefix/bin" "$malformed_legacy_prefix/share/md2pdf"
create_legacy_launcher "$malformed_legacy_prefix/bin/md2pdf"
printf '%s\n%s\n%s\n%s\n' 'md2pdf-install 0.1.0' \
  "bin=$malformed_legacy_prefix/bin/md2pdf" \
  "data=$malformed_legacy_prefix/share/md2pdf" 'unexpected=entry' \
  > "$malformed_legacy_prefix/share/md2pdf/.install-manifest"
cp "$malformed_legacy_prefix/bin/md2pdf" "$TMP_ROOT/malformed-launcher.expected"
cp "$malformed_legacy_prefix/share/md2pdf/.install-manifest" "$TMP_ROOT/malformed-marker.expected"
run_status "malformed legacy marker is refused" 1 \
  "$ROOT/install.sh" --prefix "$malformed_legacy_prefix"
assert_contains "malformed legacy ownership reports an unmanaged runtime" \
  "refusing to replace an unmanaged runtime directory" "$last_stderr"
if cmp "$malformed_legacy_prefix/bin/md2pdf" "$TMP_ROOT/malformed-launcher.expected" >/dev/null 2>&1 &&
   cmp "$malformed_legacy_prefix/share/md2pdf/.install-manifest" "$TMP_ROOT/malformed-marker.expected" >/dev/null 2>&1; then
  pass "malformed legacy ownership evidence remains unchanged"
else
  fail "malformed legacy ownership evidence remains unchanged"
fi

run_status "default XDG installation succeeds" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    "$ROOT/install.sh"
installed_cli=$install_bin/md2pdf
installed_data=$install_data/md2pdf
run_status "installed launcher reports version 0.3.0" 0 "$installed_cli" --version
assert_contains "installed launcher version is stable" "md2pdf 0.3.0" "$last_stdout"
if [ -x "$installed_cli" ] && [ -x "$installed_data/uninstall.sh" ]; then
  pass "installation preserves launcher and uninstaller executable modes"
else
  fail "installation preserves launcher and uninstaller executable modes"
fi

install_work=$TMP_ROOT/installed-conversion
mkdir -p "$install_work/assets"
cp "$SOURCE/local-svg.md" "$install_work/document.md"
cp "$SOURCE/assets/mark.svg" "$install_work/assets/mark.svg"
# shellcheck disable=SC2016 # The inner sh expands its own arguments.
run_status "installed launcher converts from another working directory" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    sh -c 'cd "$1" && "$2" document.md result.pdf' sh \
      "$install_work" "$installed_cli"
run_status "installed conversion with local asset rasterizes" 0 \
  pdftoppm -f 1 -singlefile -png -r 72 \
    "$install_work/result.pdf" "$TMP_ROOT/installed-local-svg"

printf 'bin sentinel\n' > "$install_bin/unrelated-sentinel"
printf 'data sentinel\n' > "$installed_data/unrelated-sentinel"
run_status "reinstallation is idempotent" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    "$ROOT/install.sh"
if [ -f "$install_bin/unrelated-sentinel" ] && \
   [ -f "$installed_data/unrelated-sentinel" ]; then
  pass "reinstallation preserves unrelated sentinel files"
else
  fail "reinstallation preserves unrelated sentinel files"
fi

secure_prefix=$TMP_ROOT/secure-prefix
# shellcheck disable=SC2016 # The inner sh expands its own arguments.
run_status "hostile umask installation succeeds" 0 sh -c \
  'umask 000; exec "$1" --prefix "$2"' sh "$ROOT/install.sh" "$secure_prefix"
bad_mode=
for mode_path in "$secure_prefix/bin/md2pdf" $(find "$secure_prefix/share/md2pdf" \( -type d -o -type f \) -print); do
  expected_mode=644
  if [ -d "$mode_path" ] || [ "$mode_path" = "$secure_prefix/bin/md2pdf" ] || [ "$mode_path" = "$secure_prefix/share/md2pdf/uninstall.sh" ]; then expected_mode=755; fi
  [ "$(portable_mode "$mode_path")" = "$expected_mode" ] || bad_mode=$mode_path
done
if [ -z "$bad_mode" ]; then pass "hostile umask publishes exact safe modes"; else fail "hostile umask publishes exact safe modes"; fi

outside_runtime=$TMP_ROOT/outside-runtime; outside_sentinel=$outside_runtime/sentinel; mkdir "$outside_runtime"; printf 'outside sentinel\n' > "$outside_sentinel"; sentinel_checksum=$(cksum < "$outside_sentinel")
runtime_link_prefix=$TMP_ROOT/runtime-link-prefix; mkdir -p "$runtime_link_prefix/share"; ln -s "$outside_runtime" "$runtime_link_prefix/share/md2pdf"
run_status "installer rejects a symlinked runtime directory" 1 "$ROOT/install.sh" --prefix "$runtime_link_prefix"
symlink_prefix=$TMP_ROOT/symlink-prefix
run_status "symlink test installation succeeds" 0 "$ROOT/install.sh" --prefix "$symlink_prefix"
rm "$symlink_prefix/share/md2pdf/filters/runtime.lua" && ln -s "$outside_sentinel" "$symlink_prefix/share/md2pdf/filters/runtime.lua"
run_status "installer rejects a symlinked runtime destination" 1 "$ROOT/install.sh" --prefix "$symlink_prefix"
rm "$symlink_prefix/share/md2pdf/filters/runtime.lua" && cp "$DATA/filters/runtime.lua" "$symlink_prefix/share/md2pdf/filters/runtime.lua"
rm "$symlink_prefix/bin/md2pdf" && ln -s "$outside_sentinel" "$symlink_prefix/bin/md2pdf"
run_status "installer rejects a symlinked launcher target" 1 "$ROOT/install.sh" --prefix "$symlink_prefix"
rm "$symlink_prefix/bin/md2pdf" && cp "$CLI" "$symlink_prefix/bin/md2pdf"
rm "$symlink_prefix/share/md2pdf/uninstall.sh" && ln -s "$outside_sentinel" "$symlink_prefix/share/md2pdf/uninstall.sh"
run_status "installer rejects a symlinked uninstaller target" 1 "$ROOT/install.sh" --prefix "$symlink_prefix"
if [ "$(cksum < "$outside_sentinel")" = "$sentinel_checksum" ]; then pass "rejected installer symlinks preserve outside sentinel content"; else fail "rejected installer symlinks preserve outside sentinel content"; fi

mv_proxy_bin=$TMP_ROOT/install-mv-proxy
mkdir "$mv_proxy_bin"; real_mv=$(command -v mv)
cat > "$mv_proxy_bin/mv" <<'EOF'
#!/bin/sh
case ${MD2PDF_MV_MODE:-}:$1:$2 in
  appear:*/.md2pdf-install.*:*/share/md2pdf)
    mkdir -p "$2" && printf 'concurrent sentinel\n' > "$2/concurrent-sentinel"; exit 1 ;;
  rollback:*/.md2pdf-install.*:*/share/md2pdf|rollback:*/.md2pdf-backup.*:*/share/md2pdf) exit 1 ;;
esac
exec "$MD2PDF_REAL_MV" "$@"
EOF
chmod 755 "$mv_proxy_bin/mv"
concurrent_prefix=$TMP_ROOT/concurrent-prefix
run_status "concurrent destination appearance fails closed" 1 env PATH="$mv_proxy_bin:$PATH" MD2PDF_REAL_MV="$real_mv" MD2PDF_MV_MODE=appear "$ROOT/install.sh" --prefix "$concurrent_prefix"
if [ -f "$concurrent_prefix/share/md2pdf/concurrent-sentinel" ]; then pass "concurrent destination is not recursively deleted"; else fail "concurrent destination is not recursively deleted"; fi

rollback_prefix=$TMP_ROOT/rollback-prefix
run_status "rollback test installation succeeds" 0 "$ROOT/install.sh" --prefix "$rollback_prefix"
run_status "publication and restoration failure is reported" 1 env PATH="$mv_proxy_bin:$PATH" MD2PDF_REAL_MV="$real_mv" MD2PDF_MV_MODE=rollback "$ROOT/install.sh" --prefix "$rollback_prefix"
assert_contains "restoration failure identifies the preserved backup" "cannot restore the previous runtime; backup remains at" "$last_stderr"
set -- "$rollback_prefix/share"/.md2pdf-backup.*/.install-manifest
if [ ! -e "$rollback_prefix/share/md2pdf" ] && [ -f "$1" ]; then pass "failed rollback leaves the prior installation in a known backup"; else fail "failed rollback leaves the prior installation in a known backup"; fi

run_status "installed uninstaller dry-run succeeds" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    "$installed_data/uninstall.sh" --dry-run
if [ -x "$installed_cli" ]; then
  pass "uninstall dry-run leaves launcher installed"
else
  fail "uninstall dry-run leaves launcher installed"
fi
run_status "default XDG uninstallation succeeds" 0 \
  env HOME="$install_home" XDG_BIN_HOME="$install_bin" XDG_DATA_HOME="$install_data" \
    "$installed_data/uninstall.sh"
assert_absent "uninstall removes only the installed launcher" "$installed_cli"
assert_absent "uninstall removes a known runtime file" "$installed_data/filters/runtime.lua"
if [ -f "$install_bin/unrelated-sentinel" ] && \
   [ -f "$installed_data/unrelated-sentinel" ]; then
  pass "uninstall preserves unrelated sentinel files"
else
  fail "uninstall preserves unrelated sentinel files"
fi

install_prefix=$TMP_ROOT/custom-prefix
install_prefix_input=$TMP_ROOT//custom-prefix
printf 'prefix sentinel\n' > "$TMP_ROOT/prefix-sentinel"
run_status "custom prefix with repeated separator installs" 0 \
  env HOME="$install_home" "$ROOT/install.sh" --prefix "$install_prefix_input"
run_status "custom prefix launcher reports version" 0 \
  "$install_prefix/bin/md2pdf" --version
assert_contains "custom prefix uses the public version" "md2pdf 0.3.0" "$last_stdout"
run_status "custom prefix uninstallation succeeds" 0 \
  env HOME="$install_home" "$install_prefix/share/md2pdf/uninstall.sh" \
    --prefix "$install_prefix"
assert_absent "custom prefix launcher is removed" "$install_prefix/bin/md2pdf"
if [ -f "$TMP_ROOT/prefix-sentinel" ]; then
  pass "custom prefix uninstall preserves outside sentinel"
else
  fail "custom prefix uninstall preserves outside sentinel"
fi

run_status "installer rejects the filesystem root as a prefix" 1 \
  "$ROOT/install.sh" --prefix / --dry-run
run_status "installer rejects an empty prefix" 2 \
  "$ROOT/install.sh" --prefix=
run_status "installer rejects a relative prefix" 1 \
  "$ROOT/install.sh" --prefix relative --dry-run
run_status "installer rejects a dot path component" 1 \
  "$ROOT/install.sh" --prefix "$TMP_ROOT/./dot" --dry-run
run_status "installer rejects a dot-dot path component" 1 \
  "$ROOT/install.sh" --prefix "$TMP_ROOT/../dot-dot" --dry-run
run_status "uninstaller rejects an empty prefix" 2 \
  "$ROOT/uninstall.sh" --prefix=

run_status "launcher passes POSIX shell syntax" 0 sh -n "$CLI"
run_status "test runner passes POSIX shell syntax" 0 sh -n "$ROOT/tests/run.sh"
run_status "installer passes POSIX shell syntax" 0 sh -n "$ROOT/install.sh"
run_status "uninstaller passes POSIX shell syntax" 0 sh -n "$ROOT/uninstall.sh"
run_status "curl fixture passes POSIX shell syntax" 0 sh -n "$SOURCE/mock-curl"
run_status "Typst proxy fixture passes POSIX shell syntax" 0 sh -n "$SOURCE/typst-proxy"

DOCS_CHECK=$ROOT/tests/docs.sh
docs_root=$TMP_ROOT/docs-root

docs_fixture() {
  rm -rf "$docs_root"
  mkdir -p "$docs_root/share/md2pdf/filters"
  for docs_file in md2pdf install.sh uninstall.sh README.md CONTRIBUTING.md \
    CHANGELOG.md LICENSE; do
    cp "$ROOT/$docs_file" "$docs_root/$docs_file"
  done
  cp -R "$ROOT/docs" "$ROOT/skills" "$docs_root/"
  cp "$DATA/filters/runtime.lua" "$docs_root/share/md2pdf/filters/runtime.lua"
}

docs_fixture
cat >> "$docs_root/README.md" <<'EOF'

See [the site](https://example.invalid/missing) and `[code](nowhere.md)`.

```text
[fenced](nowhere.md)
```

## Tool `Boundary` & Rules (v2)

Jump to [the rules](#tool-boundary--rules-v2).
EOF
run_status "documentation checks pass on current docs" 0 \
  "$DOCS_CHECK" "$docs_root"
docs_stdout=$last_stdout
docs_stderr=$last_stderr
assert_contains "documentation checks report every check" \
  "3 checks passed; 0 checks failed; 3 total" "$docs_stdout"
assert_empty "documentation checks pass without diagnostics" "$docs_stderr"

docs_fixture
printf 'See [gone](docs/missing.md).\n' >> "$docs_root/README.md"
docs_line=$(wc -l < "$docs_root/README.md" | tr -d ' ')
run_status "documentation checks reject a missing link target" 1 \
  "$DOCS_CHECK" "$docs_root"
docs_stdout=$last_stdout
docs_stderr=$last_stderr
assert_contains "missing link target is located" \
  "  README.md:$docs_line: missing link target docs/missing.md" "$docs_stderr"
assert_contains "missing link target fails the link check" \
  "not ok - relative links and anchors resolve" "$docs_stderr"
assert_contains "missing link target leaves other checks passing" \
  "2 checks passed; 1 checks failed; 3 total" "$docs_stdout"

docs_fixture
printf 'See [limits](compatibility.md#no-such-heading).\n' \
  >> "$docs_root/docs/configuration.md"
docs_line=$(wc -l < "$docs_root/docs/configuration.md" | tr -d ' ')
run_status "documentation checks reject a missing anchor" 1 \
  "$DOCS_CHECK" "$docs_root"
assert_contains "missing anchor is located relative to its document" \
  "  docs/configuration.md:$docs_line: missing anchor compatibility.md#no-such-heading" \
  "$last_stderr"

docs_fixture
# shellcheck disable=SC2016 # The backticks are literal Markdown.
grep -v -F '`--profile NAME`' "$ROOT/README.md" > "$docs_root/README.md"
run_status "documentation checks reject an undocumented help option" 1 \
  "$DOCS_CHECK" "$docs_root"
docs_stdout=$last_stdout
docs_stderr=$last_stderr
assert_contains "undocumented help option is named" \
  "  README.md does not document: --profile" "$docs_stderr"
assert_contains "undocumented help option fails the help check" \
  "not ok - help options are documented in README.md" "$docs_stderr"

docs_fixture
sed 's/^VERSION=0\.3\.0$/VERSION=9.9.9/' "$ROOT/install.sh" > "$docs_root/install.sh"
printf 'Upgrade from md2pdf 0.2.0.\n' >> "$docs_root/docs/compatibility.md"
docs_line=$(wc -l < "$docs_root/docs/compatibility.md" | tr -d ' ')
run_status "documentation checks reject disagreeing versions" 1 \
  "$DOCS_CHECK" "$docs_root"
docs_stdout=$last_stdout
docs_stderr=$last_stderr
assert_contains "version mismatch names the surface" \
  "  install.sh does not contain VERSION=0.3.0" "$docs_stderr"
assert_contains "stale version mention is located" \
  "  stale version: docs/compatibility.md:$docs_line:Upgrade from md2pdf 0.2.0." \
  "$docs_stderr"
assert_contains "version mismatch fails the version check" \
  "not ok - version surfaces agree with md2pdf 0.3.0" "$docs_stderr"

non_git_root=$TMP_ROOT/non-git-copy
mkdir -p "$non_git_root"
cp "$CLI" "$non_git_root/md2pdf"
cp -R "$ROOT/share" "$non_git_root/share"
cp -R "$ROOT/tests" "$non_git_root/tests"
run_status "test harness runs from a non-Git source copy" 0 \
  env MD2PDF_TEST_NON_GIT_CHILD=1 "$non_git_root/tests/run.sh"

if command -v git >/dev/null 2>&1 && \
   git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  run_status "worktree has no whitespace errors" 0 git -C "$ROOT" diff --check
else
  pass "whitespace check is skipped outside a Git worktree"
fi

total=$((passed + failed))
printf '%s tests passed; %s tests failed; %s total\n' "$passed" "$failed" "$total"
[ "$failed" -eq 0 ]
