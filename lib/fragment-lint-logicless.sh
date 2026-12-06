#!/usr/bin/env bash

set -euo pipefail

status=0
for path in "$@"; do
  [ -f "$path" ] || continue
  awk -v path="$path" '
    function strip_comment(s,   i, c, q, prev) {
      q = ""
      prev = " "
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (q == "\"" && c == "\\") {
            i++
          } else if (c == q) {
            q = ""
          }
        } else if (c == "\"" || c == "\047") {
          q = c
        } else if (c == "#" && prev ~ /[[:space:];&|()]/) {
          return substr(s, 1, i - 1)
        }
        prev = c
      }
      return s
    }
    function report(kind) {
      if (seen[kind]) return
      seen[kind] = 1
      printf "%s:%d: run value embeds %s (extract the logic to a script and invoke it with a bash prefix)\n", path, run_line, kind
      found = 1
    }
    # Scans the inside of a ${...} parameter expansion for the operators that
    # embed logic: default values, assignments, alternate values, tests, and
    # substrings, plus a nested command substitution. A leading # is the length
    # form, which carries no logic.
    function scan_brace(text, j,   c, cc, pd) {
      if (substr(text, j, 1) == "#") j++
      while (j <= length(text)) {
        c = substr(text, j, 1)
        if (c == "}") return j
        if (c == "$" && substr(text, j + 1, 1) == "(") {
          report("command substitution")
          pd = 1
          j += 2
          while (j <= length(text) && pd > 0) {
            cc = substr(text, j, 1)
            if (cc == "(") pd++
            else if (cc == ")") pd--
            j++
          }
          continue
        }
        if (c == "`") report("command substitution")
        if (c ~ /[:-=+?]/) report("a default-value expression")
        j++
      }
      return j
    }
    function scan(text,   i, c, nxt, word) {
      word = ""
      for (i = 1; i <= length(text); i++) {
        c = substr(text, i, 1)
        if (quote == "\047") {
          if (c == "\047") quote = ""
          continue
        }
        if (quote == "\"") {
          if (c == "\\") {
            i++
          } else if (c == "\"") {
            quote = ""
          } else if (c == "`") {
            report("command substitution")
          } else if (c == "$") {
            nxt = substr(text, i + 1, 1)
            if (nxt == "(") {
              report("command substitution")
              depth++
              i++
            } else if (nxt == "{") {
              i = scan_brace(text, i + 2)
            }
          }
          continue
        }
        if (c == "\"" || c == "\047") {
          quote = c
          word = ""
        } else if (c == "\\") {
          i++
        } else if (c == "$") {
          nxt = substr(text, i + 1, 1)
          if (nxt == "(") {
            report("command substitution")
            depth++
            i++
          } else if (nxt == "{") {
            i = scan_brace(text, i + 2)
          }
          word = ""
        } else if (c == "`") {
          report("command substitution")
          word = ""
        } else if (c == "(") {
          report("a subshell")
          word = ""
        } else if (c == ")") {
          # A ) closes an open command substitution before it can open a
          # subshell, so $(...) is one finding, not two.
          if (depth > 0) depth--
          else report("a subshell")
          word = ""
        } else if ((c == "&" || c == "|") && substr(text, i + 1, 1) == c) {
          report("a logical operator chain")
          i++
          word = ""
        } else if (c ~ /[A-Za-z0-9_-]/) {
          word = word c
        } else {
          if (word ~ /^(if|then|elif|else|fi|case|esac)$/) report("a conditional")
          word = ""
        }
      }
      if (word ~ /^(if|then|elif|else|fi|case|esac)$/) report("a conditional")
    }
    function finish() {
      if (!in_run) return
      scan(run_text)
      split("", seen)
      in_run = 0
      quote = ""
      depth = 0
    }
    {
      match($0, /[^[:space:]]/)
      indent = RSTART - 1
    }
    /^[[:space:]]*run:/ {
      finish()
      run_line = NR
      run_indent = indent
      run_text = $0
      sub(/^[[:space:]]*run:[[:space:]]*/, "", run_text)
      if (run_text ~ /^[|>]/) {
        run_text = ""
        in_run = 1
      } else {
        run_text = strip_comment(run_text)
        in_run = 0
        scan(run_text)
        split("", seen)
        depth = 0
      }
      next
    }
    in_run {
      if ($0 ~ /^[[:space:]]*$/) next
      if (indent > run_indent) {
        run_text = run_text " " strip_comment($0)
        next
      }
      finish()
    }
    END {
      finish()
      exit found ? 1 : 0
    }
  ' "$path" || status=1
done
exit "$status"
