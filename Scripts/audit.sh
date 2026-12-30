#!/bin/bash
# Margin milestone audit. Run from anywhere: Scripts/audit.sh (no arguments).
# Prints PASS or FAIL per check and exits non-zero if any check fails.
# AUDIT_ROOT overrides the folder that is audited; it exists for the self-test only.

set -u

ROOT="${AUDIT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$ROOT" || { echo "FAIL  cannot enter $ROOT"; exit 2; }

FAILED=0
WORK="$(mktemp -d "${TMPDIR:-/tmp}/margin-audit.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
note() { echo "      $1"; }
indent() { sed 's/^/        /'; }

echo "Margin audit of $ROOT"
echo

SWIFT_LIST="$WORK/swift-files"
find . \( -name DerivedData -o -name .build -o -name .git -o -name '*.xcodeproj' \) -prune \
  -o -type f -name '*.swift' -print0 > "$SWIFT_LIST"
SWIFT_COUNT=$(tr -cd '\0' < "$SWIFT_LIST" | wc -c | tr -d ' ')

# ---------------------------------------------------------------------------
# 1. Comment rule
# ---------------------------------------------------------------------------
# A small Swift lexer finds real comments. It tracks string literals so that
# "//" or "/*" inside them is never counted: "..." with backslash escapes,
# multi-line """...""", raw #"..."# and #"""..."""# with any number of hashes,
# code inside \( ) interpolation (lexed as code again, nested strings included),
# and extended regex literals #/.../#. Block comments nest as in Swift.
# A bare regex literal /.../ is not recognised; one that contains "//" or "/*"
# is reported as a comment, so write those as #/.../#.

cat > "$WORK/comments.pl" <<'PERL'
use strict;
use warnings;

my $bad = 0;

sub lex {
    my ($s) = @_;
    my @comments;
    my @stack = ({ t => 'code', depth => 0, interp => 0 });
    my $n = length $s;
    my $line = 1;
    my $bol = 0;
    pos($s) = 0;
    while (pos($s) < $n) {
        my $f = $stack[-1];
        my $start = pos($s);
        if ($f->{t} eq 'code') {
            if ($s =~ /\G\n/gc) { $line++; $bol = pos($s); }
            elsif ($s =~ /\G(#*)("""|")/gc) {
                push @stack, { t => 'str', h => length($1), m => ($2 eq '"""' ? 1 : 0) };
            }
            elsif ($s =~ /\G\/\/([^\n]*)/gc) {
                push @comments, { line => $line, col => $start - $bol + 1, kind => 'line', text => "//$1" };
            }
            elsif ($s =~ /\G\/\*/gc) {
                push @comments, { line => $line, col => $start - $bol + 1, kind => 'block', text => '/*' };
                my $d = 1;
                while ($d > 0 && pos($s) < $n) {
                    if ($s =~ /\G\/\*/gc) { $d++; }
                    elsif ($s =~ /\G\*\//gc) { $d--; }
                    elsif ($s =~ /\G\n/gc) { $line++; $bol = pos($s); }
                    else { $s =~ /\G./gcs; }
                }
            }
            elsif ($s =~ /\G(#+)\//gc) {
                my $hh = $1;
                while (pos($s) < $n) {
                    if ($s =~ /\G\/\Q$hh\E/gc) { last; }
                    elsif ($s =~ /\G\n/gc) { $line++; $bol = pos($s); }
                    else { $s =~ /\G./gcs; }
                }
            }
            elsif ($s =~ /\G\(/gc) { $f->{depth}++; }
            elsif ($s =~ /\G\)/gc) {
                $f->{depth}--;
                pop @stack if $f->{interp} && $f->{depth} == 0;
            }
            elsif ($s =~ /\G[^\n"#\/()]+/gc) { }
            else { $s =~ /\G./gcs; }
        } else {
            my $hh = '#' x $f->{h};
            my $q = $f->{m} ? '"""' : '"';
            if ($s =~ /\G\\\Q$hh\E/gc) {
                if ($s =~ /\G\(/gc) { push @stack, { t => 'code', depth => 1, interp => 1 }; }
                elsif ($s =~ /\G\n/gc) { $line++; $bol = pos($s); }
                else { $s =~ /\G./gcs; }
            }
            elsif ($s =~ /\G\Q$q$hh\E/gc) { pop @stack; }
            elsif ($s =~ /\G\n/gc) {
                $line++; $bol = pos($s);
                pop @stack unless $f->{m};
            }
            elsif ($s =~ /\G[^\\"\n]+/gc) { }
            else { $s =~ /\G./gcs; }
        }
    }
    return @comments;
}

sub describe {
    my ($c) = @_;
    return 'block comment' if $c->{kind} eq 'block';
    return 'doc comment (///)' if $c->{text} =~ /^\/\/\//;
    return 'MARK comment' if $c->{text} =~ /\bMARK\b/;
    return 'TODO comment' if $c->{text} =~ /\b(TODO|FIXME)\b/;
    return 'extra comment';
}

for my $file (@ARGV) {
    my @v;
    open(my $fh, '<:encoding(UTF-8)', $file) or do { print "$file: cannot read\n"; $bad = 1; next; };
    local $/;
    my $s = <$fh>;
    close $fh;
    $s = '' unless defined $s;
    $s =~ s/^\x{FEFF}//;
    $s =~ s/\r\n?/\n/g;

    my @comments = lex($s);
    my $header;
    if (@comments && $comments[0]{line} == 1 && $comments[0]{col} == 1 && $comments[0]{kind} eq 'line') {
        $header = shift @comments;
    }
    if (!$header) {
        push @v, "$file:1: line 1 is not a header comment starting with \"// \"";
    } else {
        my $t = $header->{text};
        if ($t =~ /^\/\/\//) { push @v, "$file:1: header is a doc comment (///), must be \"// \""; }
        elsif ($t !~ /^\/\/ \S/) { push @v, "$file:1: header must start with \"// \" followed by text"; }
        else {
            my $body = substr($t, 2);
            my @words = split ' ', $body;
            my $count = scalar @words;
            push @v, "$file:1: header has $count words, limit is 18" if $count > 18;
            push @v, "$file:1: header is a MARK or TODO, not a description" if $body =~ /\b(MARK|TODO|FIXME)\b/;
        }
    }
    for my $c (@comments) {
        push @v, "$file:$c->{line}: " . describe($c) . ": " . substr($c->{text}, 0, 60);
    }
    if (@v) { $bad = 1; print "$_\n" for @v; }
}
exit($bad ? 1 : 0);
PERL

echo "1. Comment rule: one \"// \" header on line 1, at most 18 words, no other comment"
note "String handling: a lexer skips string literals (plain, multi-line, raw #\"..\"#),"
note "re-enters code inside \\( ) interpolation, and skips #/../# regex literals, so"
note "\"https://...\" is not a comment. Bare /../ regex literals containing // are flagged."
if [ "$SWIFT_COUNT" -eq 0 ]; then
  pass "comment rule (0 Swift files found)"
else
  if xargs -0 perl "$WORK/comments.pl" < "$SWIFT_LIST" > "$WORK/comments.out" 2>&1; then
    pass "comment rule ($SWIFT_COUNT Swift files)"
  else
    fail "comment rule ($(wc -l < "$WORK/comments.out" | tr -d ' ') violations in $SWIFT_COUNT Swift files)"
    indent < "$WORK/comments.out"
  fi
fi
echo

# ---------------------------------------------------------------------------
# 2. Privacy
# ---------------------------------------------------------------------------
# Network tokens may appear in exactly one app file. Hits in the two test
# targets are listed for manual review and do not fail, because the
# CrossrefClient tests need a URLProtocol stub and assert on httpBody.

ALLOWED_NET_FILE="/Services/Metadata/CrossrefClient.swift"
NET_TOKENS='URLSession|uploadTask|downloadTask|dataTask|httpBody|URLRequest|NWConnection|WKWebView'

echo "2. Privacy: network code only in Services/Metadata/CrossrefClient.swift, Apple imports only"
if [ "$SWIFT_COUNT" -eq 0 ]; then
  pass "network tokens (0 Swift files found)"
  pass "imports (0 Swift files found)"
else
  xargs -0 grep -nHE "$NET_TOKENS" < "$SWIFT_LIST" > "$WORK/net.all" 2>/dev/null
  grep -vE "^[^:]*${ALLOWED_NET_FILE}:" "$WORK/net.all" > "$WORK/net.outside"
  grep -E '^\./(MarginTests|ReaderLabTests)/' "$WORK/net.outside" > "$WORK/net.tests"
  grep -vE '^\./(MarginTests|ReaderLabTests)/' "$WORK/net.outside" > "$WORK/net.app"
  if [ -s "$WORK/net.app" ]; then
    fail "network tokens outside CrossrefClient.swift ($(wc -l < "$WORK/net.app" | tr -d ' ') hits)"
    indent < "$WORK/net.app"
  else
    pass "network tokens ($NET_TOKENS)"
  fi
  if [ -s "$WORK/net.tests" ]; then
    note "INFO test-target hits, review by hand (expected only in CrossrefClient tests and its URLProtocol stub):"
    indent < "$WORK/net.tests"
  fi

  ALLOWED_IMPORTS=" Foundation SwiftUI SwiftData Observation PDFKit Vision VisionKit UIKit CoreGraphics CoreText CoreImage ImageIO QuartzCore UniformTypeIdentifiers OSLog os CryptoKit NaturalLanguage Accessibility QuickLook QuickLookThumbnailing RegexBuilder Synchronization Swift Darwin CoreFoundation Testing XCTest Margin ReaderLab "
  xargs -0 awk '
    /^[ \t]*(@[A-Za-z_]+(\([^)]*\))?[ \t]+)*import[ \t]/ {
      for (i = 1; i <= NF; i++) if ($i == "import") break
      m = $(i + 1)
      if (m ~ /^(struct|class|enum|protocol|typealias|func|let|var|actor)$/) m = $(i + 2)
      sub(/\..*/, "", m)
      print FILENAME ":" FNR ":" m
    }' < "$SWIFT_LIST" > "$WORK/imports.all"
  : > "$WORK/imports.bad"
  while IFS= read -r row; do
    module="${row##*:}"
    case "$ALLOWED_IMPORTS" in
      *" $module "*) ;;
      *) echo "$row" >> "$WORK/imports.bad" ;;
    esac
  done < "$WORK/imports.all"
  if [ -s "$WORK/imports.bad" ]; then
    fail "imports not on the allowlist (third-party, analytics, AI or unreviewed Apple framework)"
    indent < "$WORK/imports.bad"
    note "If a module is an Apple framework the architecture needs, QA adds it to ALLOWED_IMPORTS."
  else
    pass "imports (all on the Apple allowlist)"
  fi
fi
echo

# ---------------------------------------------------------------------------
# 3. Packages
# ---------------------------------------------------------------------------

echo "3. Packages: no packages in project.yml, no Package.resolved or dependency manifests"
if [ ! -f project.yml ]; then
  pass "project.yml packages (project.yml not present yet)"
elif grep -nE '^[[:space:]]*(packages[[:space:]]*:|-[[:space:]]*package[[:space:]]*:)' project.yml > "$WORK/yml.out"; then
  fail "project.yml declares packages"
  indent < "$WORK/yml.out"
else
  pass "project.yml has no packages section"
fi
find . \( -name DerivedData -o -name .build -o -name .git \) -prune \
  -o \( -name Package.resolved -o -name Package.swift -o -name Podfile -o -name Podfile.lock -o -name Cartfile -o -name Cartfile.resolved \) -print > "$WORK/pkg.out"
if [ -s "$WORK/pkg.out" ]; then
  fail "package manager files found"
  indent < "$WORK/pkg.out"
else
  pass "no Package.resolved, Package.swift, Podfile or Cartfile"
fi
echo

# ---------------------------------------------------------------------------
# 4. Git (information only)
# ---------------------------------------------------------------------------

echo "4. Git status (information only, never fails)"
if git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  STATUS="$(git status --short 2>&1)"
  if [ -z "$STATUS" ]; then note "working tree clean"; else echo "$STATUS" | indent; fi
else
  note "not a git repository"
fi
echo

if [ "$FAILED" -eq 0 ]; then
  echo "AUDIT PASS"
  exit 0
else
  echo "AUDIT FAIL"
  exit 1
fi
