# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Переписує кирилицю всередині рядкових літералів Pascal у байтові escapes.
# Навіщо: FPC не має кодової таблиці KOI8-U для джерел, тож сирий байт
# >= 128 у літералі валить збірку «Malformed UTF-8 string». Коментарі
# лишаються в KOI8-U — компілятор їх не читає.
BEGIN {
  for (i = 128; i < 256; i++) ORD[sprintf("%c", i)] = i
  in_str = 0; in_brace = 0; in_line = 0; run = ""
}
function flush_run(  r) { if (run != "") { printf "'%s'", run; run = ""; return 1 } return 0 }
{
  line = $0; n = length(line); i = 1
  if (!in_str) out = ""
  else out = ""
  while (i <= n) {
    c = substr(line, i, 1)
    if (in_line) { out = out c; i++; continue }
    if (in_brace) { out = out c; if (c == "}") in_brace = 0; i++; continue }
    if (!in_str) {
      if (c == "{") { in_brace = 1; out = out c; i++; continue }
      if (c == "/" && substr(line, i+1, 1) == "/") { in_line = 1; out = out c; i++; continue }
      if (c == "'") { in_str = 1; run = ""; emitted = 0; i++; continue }
      out = out c; i++; continue
    }
    if (c == "'") {
      if (substr(line, i+1, 1) == "'") { run = run "''"; i += 2; continue }
      in_str = 0
      if (run != "") { out = out "'" run "'"; run = ""; emitted = 1 } else if (!emitted) { out = out "''" }
      i++; continue
    }
    if (c in ORD) { if (run != "") { out = out "'" run "'"; run = "" } out = out "#$" sprintf("%02X", ORD[c]); emitted = 1; i++; continue }
    run = run c; i++
  }
  if (in_str) { out = out "'" run; run = "" }
  print out
  in_line = 0
}
