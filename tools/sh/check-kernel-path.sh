#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Чи можна зібрати стіл Вішні в ядрі.
#
# Питання не риторичне: коли я спробував підключити місток до KMain,
# збірка образу впала, і я не знав, на чому саме. Ця перевірка
# відповідає числом і переліком, а не здогадом.
#
# Обхід іде від vy_scene — кореня столу — по uses у interface, і
# збирає всі ui-модулі, які до нього доходять. Далі для кожного
# дивиться, чи тягне він юніти, яких у ядрі немає.
#
# Виводить:
#   KERNEL-PATH-OK   — усе, що потрібно столу, збирається без зайвих юнітів
#   KERNEL-PATH-BLOCKERS — перелік модулів і чужого юніта в кожному

set -u

SRC=${1:-ui/src}
ROOT_UNIT=${2:-vy_scene}

# Юніти, яких у ядрі немає. Список свідомо короткий: це саме те, що
# вже спіткало збірку, а не «все підозріле».
# Тверді блокери: цих юнітів у ядрі немає й не буде.
FORBIDDEN='SysUtils|Classes|BaseUnix|Sockets|ctypes|DateUtils|fpjson|jsonparser'

# Під питанням: Math є в базовому RTL, і в урізаному embedded він,
# найпевніше, теж є. Але я цього не перевіряв, тому не називаю його
# ні блокером, ні дозволеним — а показую окремо.
UNVERIFIED='Math'

# Юніти, які в ядрі не потрібні ВЗАГАЛІ — не тому, що їх не можна
# переписати, а тому, що вони про інше: мережу, сокети, служби. Такий
# модуль не «мігрувати на шар», а відчепити від того, хто його тягне.
# Мігрувати vy_net на vy_os означало б затягнути мережу в ядро —
# рівно протилежне меті.
HOST_ONLY_UNITS='vy_net vy_shepherd vy_desk_packages'

# Імена, які справді дає SysUtils. Потрібні, щоб відрізнити справжню
# залежність від залишкового uses: vy_desk_packages оголошував SysUtils,
# не вживаючи з нього ЖОДНОГО імені, і через це виглядав перешкодою.
SYSUTILS_NAMES='IntToStr StrToInt StrToIntDef Trim TrimLeft TrimRight Format FormatFloat FloatToStr LowerCase UpperCase CompareText SameText FileExists DirectoryExists DeleteFile RenameFile ForceDirectories ExtractFileName ExtractFileDir IncludeTrailingPathDelimiter GetEnvironmentVariable FileCreate FileWrite FileClose Now Sleep IntToHex PathDelim Exception TStringList TFileStream TBytes TDateTime'

# Модулі, яких у ядровій збірці немає за визначенням: vy_os під
# -dWSM_KERNEL бере vy_os_kernel, а гілка vy_os_host не компілюється.
# Без цього винятку перевірка рахує SysUtils у файлі, якого ядро не
# бачить, і показує зайвий блокер.
KERNEL_EXCLUDED='vy_os_host'

seen=" "
queue="$ROOT_UNIT"
blockers=""
unverified=""
hostonly=""
vestigial=""
count=0

while [ -n "$queue" ]; do
  unit_name=${queue%% *}
  rest=${queue#* }
  if [ "$rest" = "$queue" ]; then queue=""; else queue="$rest"; fi

  case "$seen" in *" $unit_name "*) continue ;; esac
  case " $KERNEL_EXCLUDED " in *" $unit_name "*) continue ;; esac
  seen="$seen$unit_name "
  file="$SRC/$unit_name.pas"
  [ -f "$file" ] || continue

  count=$((count + 1))

  # Обидва uses — і interface, і implementation. Спокуса взяти лише
  # interface велика (він же «публічний»), але ядро мусить СКОМПІЛЮВАТИ
  # кожен модуль дерева, а implementation-uses теж тягне юніт у збірку.
  # Перша версія цієї перевірки так і помилялась: показала 2 блокери
  # замість справжньої кількості.
  # Обрізаємо все, що стосується лише хоста:
  #   - рядки всередині IFDEF WSM_KERNEL ... ENDIF — ядро їх не бачить;
  #   - шматки IFNDEF WSM_KERNEL ... ENDIF — теж не бачить.
  # Без цього перевірка рахує те, чого в ядрі немає, і показує зайве.
  deps=$(sed -n '/^implementation/q;/^uses/,/;/p' "$file" \
    | awk '{gsub(/\{[$]IFNDEF WSM_KERNEL\}[^{]*\{[$]ENDIF\}/,""); gsub(/\{[$]IFDEF UNIX\}[^{]*\{[$]ENDIF\}/,"")} {print}' \
    | awk '/\{\$IFDEF WSM_KERNEL\}/{d++; next} /\{\$ENDIF\}/{if(d>0){d--; next}} d==0' \
    | tr ',' '\n' | tr -d ' ;' \
    | grep -vE '^$|^uses' || true
    sed -n '/^implementation/,$p' "$file" | sed -n '/^uses/,/;/p' \
    | awk '{gsub(/\{[$]IFNDEF WSM_KERNEL\}[^{]*\{[$]ENDIF\}/,""); gsub(/\{[$]IFDEF UNIX\}[^{]*\{[$]ENDIF\}/,"")} {print}' \
    | awk '/\{\$IFDEF WSM_KERNEL\}/{d++; next} /\{\$ENDIF\}/{if(d>0){d--; next}} d==0' \
    | tr ',' '\n' | tr -d ' ;' | grep -vE '^$|^uses' || true)

  # Чи справді модуль уживає щось із SysUtils? Якщо ні — це залишковий
  # uses, а не залежність, і звати його перешкодою неправда.
  real_sysutils=1
  if echo "$deps" | grep -qx 'SysUtils'; then
    real_sysutils=0
    for n in $SYSUTILS_NAMES; do
      if grep -qE "\b$n\b" "$file"; then real_sysutils=1; break; fi
    done
    if [ "$real_sysutils" -eq 0 ]; then
      vestigial="$vestigial  $unit_name: SysUtils оголошено, але не вжито
"
    fi
  fi

  if [ "$real_sysutils" -eq 0 ]; then
    bad=""
  else
    bad=$(echo "$deps" | grep -oE "^($FORBIDDEN)\$" | tr '\n' ' ')
  fi
  if [ -n "$bad" ]; then
    case " $HOST_ONLY_UNITS " in
      *" $unit_name "*)
        hostonly="$hostonly  $unit_name: $bad
" ;;
      *)
        blockers="$blockers  $unit_name: $bad
" ;;
    esac
  fi

  maybe=$(echo "$deps" | grep -oE "^($UNVERIFIED)\$" | tr '\n' ' ')
  if [ -n "$maybe" ]; then
    unverified="$unverified  $unit_name: $maybe
"
  fi

  for d in $deps; do
    case " $seen " in *" $d "*) continue ;; esac
    case "$queue" in *"$d"*) continue ;; esac
    if [ -n "$queue" ]; then queue="$queue $d"; else queue="$d"; fi
  done
done

if [ -n "$unverified" ]; then
  echo "KERNEL-PATH-UNVERIFIED: юніт є в базовому RTL, у embedded не перевірено"
  printf '%s' "$unverified"
fi

if [ -n "$vestigial" ]; then
  echo "KERNEL-PATH-VESTIGIAL: SysUtils оголошено, але з нього нічого не вжито"
  printf '%s' "$vestigial"
  echo "Це не залежність — досить прибрати ім'я з uses."
  echo
fi

if [ -n "$hostonly" ]; then
  echo "KERNEL-PATH-HOST-ONLY: ці модулі ядру не потрібні взагалі"
  printf '%s' "$hostonly"
  echo "Їх не мігрувати, а відчепити від того, хто їх тягне."
  echo
fi

if [ -n "$blockers" ]; then
  echo "KERNEL-PATH-BLOCKERS ($count модулів у дереві $ROOT_UNIT)"
  printf '%s' "$blockers"
  echo "Ці модулі тягнуть юніти, яких у ядрі немає."
  exit 1
fi

if [ -n "$hostonly" ]; then
  echo "KERNEL-PATH-PENDING: $count модулів у дереві $ROOT_UNIT."
  echo "Мігрувати нічого — лишилось відчепити чуже."
  exit 2
fi

echo "KERNEL-PATH-OK: $count модулів у дереві $ROOT_UNIT, чужого немає"
