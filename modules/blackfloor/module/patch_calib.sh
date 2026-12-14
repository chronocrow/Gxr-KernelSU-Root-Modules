#!/system/bin/sh
# patch_calib.sh SRC DST: copies a QDCM calibration file with PostBlendIGC
# dithering disabled in every mode (ditherEnable false, ditherStrength 0).
# Each block is a hex string of JSON with its bytes swapped in pairs, counted
# from the end. Exits 1 and removes DST unless only the IGC lines changed.
SRC="$1"
DST="$2"
TMP="$DST.tmp"
[ -s "$SRC" ] || { echo "patch_calib: no $SRC"; exit 1; }

fix_line() {
  awk '
  function swap(n, T, O,    s, i, k) {
    # Swap neighbouring bytes, pairs counted from the end (an odd count keeps
    # the first byte in place). The same call decodes and encodes.
    s = n % 2
    k = 0
    if (s == 1) { k = 1; O[1] = T[1] }
    for (i = s + 1; i <= n; i += 2) { O[i] = T[i + 1]; O[i + 1] = T[i] }
  }
  {
    q = index($0, "\"PostBlendIGC\": \"")
    if (q == 0) { print "NOKEY"; exit 3 }
    head = substr($0, 1, q + 16)
    rest = substr($0, q + 17)
    e = index(rest, "\"")
    hex = substr(rest, 1, e - 1)
    tail = substr(rest, e)
    n = length(hex) / 2
    if (n != int(n)) { print "ODDHEX"; exit 3 }
    for (i = 1; i <= n; i++) T[i] = substr(hex, 2 * i - 1, 2)
    swap(n, T, R)
    txt = ""
    for (i = 1; i <= n; i++) txt = txt " " R[i]
    txt = txt " "
    # "ditherEnable":true -> "ditherEnable":false
    a = " 22 64 69 74 68 65 72 45 6E 61 62 6C 65 22 3A 74 72 75 65 "
    b = " 22 64 69 74 68 65 72 45 6E 61 62 6C 65 22 3A 66 61 6C 73 65 "
    p = index(txt, a)
    if (p == 0) { print "NOENABLE"; exit 3 }
    txt = substr(txt, 1, p - 1) b substr(txt, p + length(a))
    if (index(txt, a) != 0) { print "TWOENABLE"; exit 3 }
    # "ditherStrength":<digits> -> "ditherStrength":0
    a = " 22 64 69 74 68 65 72 53 74 72 65 6E 67 74 68 22 3A "
    p = index(txt, a)
    if (p == 0) { print "NOSTRENGTH"; exit 3 }
    before = substr(txt, 1, p - 1 + length(a))
    after = substr(txt, p + length(a))
    d = 0
    while (substr(after, 1, 1) == "3" && substr(after, 2, 1) ~ /[0-9]/ && substr(after, 3, 1) == " ") { after = substr(after, 4); d++ }
    if (d == 0) { print "NODIGIT"; exit 3 }
    txt = before "30 " after
    m = split(substr(txt, 2, length(txt) - 2), U, " ")
    swap(m, U, V)
    out = ""
    for (i = 1; i <= m; i++) out = out V[i]
    print head out tail
  }'
}

IGC_LINES="$(grep -n '"PostBlendIGC": "' "$SRC" | cut -d: -f1)"
[ -n "$IGC_LINES" ] || { echo "patch_calib: no PostBlendIGC line in $SRC"; exit 1; }
cp "$SRC" "$DST" || exit 1
for L in $IGC_LINES; do
  sed -n "${L}p" "$DST" | fix_line >"$TMP.line"
  if [ $? -ne 0 ] || [ "$(wc -l <"$TMP.line")" != "1" ] || ! grep -q '"PostBlendIGC": "' "$TMP.line"; then
    echo "patch_calib: line $L of $SRC: $(head -c 40 "$TMP.line")"
    rm -f "$DST" "$TMP" "$TMP.line"
    exit 1
  fi
  head -n $((L - 1)) "$DST" >"$TMP"
  cat "$TMP.line" >>"$TMP"
  tail -n +$((L + 1)) "$DST" >>"$TMP"
  mv "$TMP" "$DST"
done
rm -f "$TMP.line"

# Verify: same line count, every non-IGC line identical, expected size change.
ok=1
[ "$(wc -l <"$SRC")" = "$(wc -l <"$DST")" ] || ok=0
grep -v '"PostBlendIGC": "' "$SRC" >"$TMP.a"
grep -v '"PostBlendIGC": "' "$DST" >"$TMP.b"
cmp -s "$TMP.a" "$TMP.b" || ok=0
rm -f "$TMP.a" "$TMP.b"
N="$(echo "$IGC_LINES" | wc -w)"
Z0="$(wc -c <"$SRC")"
Z1="$(wc -c <"$DST")"
# true -> false adds one byte (two hex characters) per IGC line.
[ "$((Z1 - Z0))" -ge "$((2 * N))" ] && [ "$((Z1 - Z0))" -le "$((2 * N))" ] || ok=0
if [ "$ok" != "1" ]; then
  echo "patch_calib: the result of $SRC failed its checks (lines, the other blocks, the size: $Z0 -> $Z1 for $N blocks)"
  rm -f "$DST"
  exit 1
fi
echo "patch_calib: $SRC -> $DST ($N IGC blocks, $Z0 -> $Z1 bytes)"
exit 0
