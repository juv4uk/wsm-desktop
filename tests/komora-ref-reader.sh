#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Навмисно примітивний ДРУГИЙ читач образу "Комори" (ADR 0044, P1): лише od, tail, head,
# sha256sum і арифметика оболонки. Не залежить від коду Pascal, тому ловить розбіжність
# у РОЗУМІННІ формату (docs/KOMORA-FORMAT.md), а не лише помилку реалізації.
# Читає тільки мітку L0 (слот найбільшого покоління серед чинних у ній).
# Друкує той самий перелік, що `wsm-komora list`. Нічого не пише.
#   komora-ref-reader.sh ОБРАЗ [ЗМІЩЕННЯ_БАЙТІВ [БЛОКІВ]]
# ЗМІЩЕННЯ і БЛОКІВ задають розділ усередині GPT-образу (типово весь файл).
set -eu

img=${1:?використання: komora-ref-reader.sh ОБРАЗ}
base=${2:-0}
[ -f "$img" ] || { echo "нема образу" >&2; exit 2; }

die() { echo "komora-ref: $*" >&2; exit 1; }

# le ЗМІЩЕННЯ ДОВЖИНА : ціле little-endian
le() {
  _o=$1; _n=$2
  set -- $(od -An -v -t u1 -j $((base + _o)) -N "$_n" "$img")
  _v=0; _m=1
  for _b in "$@"; do _v=$((_v + _b * _m)); _m=$((_m * 256)); done
  echo "$_v"
}
# hexat ЗМІЩЕННЯ ДОВЖИНА : байти малими hex
hexat() { od -An -v -t x1 -j $((base + $1)) -N "$2" "$img" | tr -d ' \n'; }
# shaat ЗМІЩЕННЯ ДОВЖИНА : sha256 діапазону
shaat() { tail -c +$((base + $1 + 1)) "$img" | head -c "$2" | sha256sum | cut -d' ' -f1; }

if [ -n "${3:-}" ]; then
  blocks=$3
else
  size=$(wc -c < "$img")
  blocks=$(( (size - base) / 4096 ))
fi

# --- слот: найбільше покоління серед чинних у мітці L0 ---
best=-1; bestoff=0
p=0
while [ $p -lt 128 ]; do
  off=$(( (p / 8) * 4096 + (p % 8) * 512 ))
  if [ "$(hexat "$off" 8)" = "4b4f4d4f52413030" ]; then
    if [ "$(shaat "$off" 480)" = "$(hexat $((off + 480)) 32)" ]; then
      g=$(le $((off + 16)) 8)
      [ "$(le $((off + 24)) 8)" = "$blocks" ] || die "TotalBlocks не збігається з розміром"
      [ $((g % 128)) -eq $p ] || die "слот на чужій позиції"
      if [ "$g" -gt "$best" ]; then best=$g; bestoff=$off; fi
    fi
  fi
  p=$((p + 1))
done
[ "$best" -ge 1 ] || die "нема чинного слота"

# --- вказівник блока: ptr ЗМІЩЕННЯ -> змінні pblk plen pkind pflags phash ---
readptr() {
  pblk=$(le "$1" 8); plen=$(le $(($1 + 8)) 4)
  pkind=$(le $(($1 + 12)) 1); pflags=$(le $(($1 + 13)) 1)
  phash=$(hexat $(($1 + 24)) 32)
}

walk_dir() { # blk len hash prefix
  local _blk _len _hash _pre _base _cnt _i _e _cblk _clen _cflags _chash _kind _mode _nl _name _kn _h _sha _db _dbs _tb _lv _hex _j _n _st _k _top _blocks _cnt2
  _blk=$1; _len=$2; _hash=$3; _pre=$4
  _base=$((_blk * 4096))
  [ "$(shaat "$_base" "$_len")" = "$_hash" ] || die "хеш теки не збігається"
  [ "$(hexat "$_base" 8)" = "4b4f4d4449523031" ] || die "магія теки"
  _cnt=$(le $((_base + 8)) 4)
  [ $((256 + _cnt * 256)) -eq "$_len" ] || die "довжина теки"
  _i=0
  while [ $_i -lt "$_cnt" ]; do
    _e=$((_base + 256 + _i * 256))
    readptr "$_e"
    _cblk=$pblk; _clen=$plen; _cflags=$pflags; _chash=$phash
    _kind=$(le $((_e + 64)) 1); _mode=$(le $((_e + 65)) 1); _nl=$(le $((_e + 66)) 1)
    _name=$(tail -c +$((base + _e + 69)) "$img" | head -c "$_nl")
    case $_kind in
      1)
        printf '%s dir 0 0 -\n' "$_pre$_name"
        walk_dir "$_cblk" "$_clen" "$_chash" "$_pre$_name/"
        ;;
      2|3)
        [ "$_kind" = 2 ] && _kn=file || _kn=link
        _h=$((_cblk * 4096))
        [ "$(hexat "$_h" 8)" = "4b4f4d46494c4531" ] || die "магія файла"
        [ "$(le $((_h + 8)) 8)" = "$_clen" ] || die "розмір у заголовку файла"
        if [ "$_cflags" = 2 ]; then
          [ "$(shaat $((_h + 256)) "$_clen")" = "$_chash" ] || die "хеш вбудованого вмісту"
          _sha=$_chash
        else
          _db=$(le $((_h + 24)) 8); _dbs=$(le $((_h + 32)) 8)
          _tb=$(le $((_h + 40)) 8); _lv=$(le $((_h + 48)) 4)
          [ "$_dbs" -eq $(( (_clen + 4095) / 4096 )) ] || die "кількість блоків даних"
          if [ "$_dbs" -eq 1 ]; then
            [ "$(shaat $((_db * 4096)) 4096)" = "$_chash" ] || die "хеш єдиного блока"
          else
            _hex=""; _j=0
            while [ $_j -lt "$_dbs" ]; do
              _hex="$_hex$(shaat $(( (_db + _j) * 4096 )) 4096)"
              _j=$((_j + 1))
            done
            _n=$_dbs; _st=$_tb; _k=0; _top=0
            while [ $_top -eq 0 ]; do
              [ "$(hexat $((_st * 4096)) $((_n * 32)))" = "$_hex" ] || die "рівень $_k дерева хешів"
              _k=$((_k + 1))
              if [ "$_n" -le 128 ]; then
                [ "$(shaat $((_st * 4096)) $((_n * 32)))" = "$_chash" ] || die "корінь Меркла"
                _top=1
              else
                _hex=""; _j=0; _blocks=$(( (_n + 127) / 128 ))
                while [ $_j -lt "$_blocks" ]; do
                  _cnt2=$((_n - _j * 128)); [ "$_cnt2" -gt 128 ] && _cnt2=128
                  _hex="$_hex$(shaat $((_st * 4096 + _j * 4096)) $((_cnt2 * 32)))"
                  _j=$((_j + 1))
                done
                _st=$((_st + _blocks)); _n=$_blocks
              fi
            done
            [ "$_k" -eq "$_lv" ] || die "TreeLevels $_lv, а рівнів $_k"
          fi
          _sha=$(shaat $((_db * 4096)) "$_clen")
        fi
        printf '%s %s %s %s %s\n' "$_pre$_name" "$_kn" "$_mode" "$_clen" "$_sha"
        ;;
      *) die "вид запису $_kind" ;;
    esac
    _i=$((_i + 1))
  done
}

walk_index() { # blk len hash
  local _blk _len _hash _base _lvl _cnt _i _e _key
  _blk=$1; _len=$2; _hash=$3
  _base=$((_blk * 4096))
  [ "$(shaat "$_base" "$_len")" = "$_hash" ] || die "хеш вузла індексу"
  [ "$(hexat "$_base" 8)" = "4b4f4d4944583031" ] || die "магія індексу"
  _lvl=$(le $((_base + 8)) 1); _cnt=$(le $((_base + 10)) 2)
  [ $((64 + _cnt * 96)) -eq "$_len" ] || die "довжина вузла індексу"
  _i=0
  while [ $_i -lt "$_cnt" ]; do
    _e=$((_base + 64 + _i * 96))
    _key=$(hexat "$_e" 32)
    readptr $((_e + 32))
    if [ "$_lvl" -eq 0 ]; then
      printf 'pkg %s\n' "$_key"
      walk_dir "$pblk" "$plen" "$phash" ""
    else
      walk_index "$pblk" "$plen" "$phash"
    fi
    _i=$((_i + 1))
  done
}

readptr $((bestoff + 48))
if [ "$plen" -gt 0 ]; then
  walk_index "$pblk" "$plen" "$phash"
fi
echo "komora.generation=$best"
echo "komora.blocks=$blocks"
