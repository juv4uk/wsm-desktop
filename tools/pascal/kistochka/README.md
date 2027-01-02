# Кісточка

> Кодування: з 25.12.2026 система лише на Unicode. Згадки KOI8-U нижче в журналі робіт — історія; Кісточка приймає тільки `{$codepage UTF8}`, імена — ASCII.

Кісточка - **строга, явно обмежена підмножина Free Pascal**. Увесь компілятор і цільові модулі системи пишуться в чистому `{$mode fpc}` без `{$modeswitch ...}`. Передачу параметрів за посиланням задає `var`; результат функції присвоюється через її власне ім'я. Неявний `Result`, модифікатор параметра `out` і розширені записи не вмикаються перемикачами. Це не нова Pascal-подібна мова й не заміна Free Pascal. FPC є еталоном сумісності для кожної підтриманої конструкції; підтримка не виводиться з того, що синтаксис "схожий на Pascal".


**Формальна граматика:** [синтаксичні діаграми Вірта](../../../docs/PASCAL-SUBSET-DIAGRAMS.md) - те, що Кісточка справді приймає, виведене з парсера.
**Складність у часі:** [історичний графік](../../../docs/complexity/README.md) показує зміну кількості граматичних продукцій у реалізації парсера.

Розширений графічний варіант діаграм: [GRAMMAR-DIAGRAMS.md](GRAMMAR-DIAGRAMS.md).

## Поточний етап

Поточний шлях такий:

`байти джерела -> лексер -> рекурсивний спуск -> AST -> кодогенератор -> ELF64`

Парсер будує AST усієї програми або модуля. Арена AST фіксована, вузли зберігають діапазони байтів вихідного файла, а не копії рядків. Кодогенератор веде власні таблиці оголошень і пошуку імен під час побудови ELF. Окремої таблиці прив'язок AST та другого семантичного проходу немає.

**Кісточка вже створює виконувані файли лише для обмеженої підмножини** (див. "Генератор коду"). Проміжного коду й оптимізацій ще немає. Водночас 20.12.2026 уперше доведено відтворювану самозбірку основного компілятора: Stage 1 і Stage 2, згенеровані Кісточкою, збігаються побайтно. Це ще не повна рівність із FPC-built Stage 0 і не самозбірка всього дерева інструментів.

**Саморозбір: власний драйвер розбирається повністю.** `kistochka.lpr`
проходить лексер і парсер без відмов (`syntax accepted`). Доти стіною
були два місця, і обидва прибрано:

- `New(Module.Arena)` - купи в підмножині немає. Драйвер тепер бере
  арену зі статичного пулу (`AllocArena`, bump-розподіл над
  `ArenaPool`). `AstInit` ініціалізує арену сам, тож `New` нічого не
  додавав, крім занулення.
- `&755` - вісімковий літерал. Лексер його не знав; тепер `&` дає
  базу 8, а цифри 8 і 9 у ній не приймаються.

Тепер драйвер не лише розбирає власний код: він створює виконуваний ELF. Опис і точні межі доказу наведені в розділі нижче.

## Що кодогенератор уже вміє

Список ведеться за фактами злиттів, а не за планами: кожен рядок має коміт.
Якщо рядок тут є, а фікстура в `compat/codegen/` червона - правильним вважається
CI, а рядок треба прибрати.

| Що | PR |
|---|---|
| `High(T)` і `Low(T)` для типу | #2311 |
| `Low(X)` і `High(X)` для масивів | #2281 |
| множина як значення - маска `LongWord` | #2306, #2292 |
| `X in S` для множини-змінної й діапазону | #2313 |
| множини-переліки до 32 елементів: `+` об'єднання, `-` різниця, `*` перетин | #3005 |
| `SizeOf(P^)` - розмір цілі вказівника | #2432 |
| `FillChar(P^, N, V)` пише в ціль, а не у змінну-вказівник | #2467 |
| `FillChar(P^, ...)` на голому `Pointer` теж пише в ціль | #2476 |
| запис як результат функції | #2291 |
| `const`-параметр можна передавати | #2278 |
| процедурні типи й непрямий виклик | #2273 |
| вказівник на тип, названий тип | #2245, #2245 |
| переліки як типи | #2244 |
| змішана знаково-беззнакова арифметика | #2298 |
| константа як операнд `asm` | #2246 |
| межа агрегату 4 МБ | #2295 |
| глобальні змінні - у `.bss` образу (Linux), статичний масив до 256 МБ (пул арен звіту) | #2704 |
| `try ... finally` у підмножині | #2372 |
| `Break` і `Continue` у `while`, `for`, `repeat` | #2390 |
| вкладені підпрограми | #2392 |
| `cdecl` на скалярному підписі (System V) | #2454 |
| вбудована `Move(Src, Dest, Count)` | #2470 |
| конкатенація рядків: `+` над `ShortString`-значеннями, обрізання до 255 і до місткості призначення | #2401 |
| односимвольний літерал як аргумент `const ShortString` (`Length` = 1) | #2204 |
| типізована константа | #2402 |
| `High(T)` і `Low(T)` для переліку | #2405 |
| `IMUL32` | #2388 |
| складені імена модулів | #2400 |
| читання слота одразу після запису в нього не емітиться | #2389 |
| ціль присвоєння зі приведенням: `PByte(PtrUInt(P) + I)^ := v` | #2433 |
| ціль присвоєння з приведенням: `PByte(X + I)^ := v` | #2433 |
| директива включення - текст розгортається в драйвері до розбору; у рядковому літералі й коментарях це звичайний текст, як у FPC | #2445 |
| `Inc`/`Dec` із беззнаковим кроком | #2431 |
| директиви `{$Q-}` і `{$R-}`; перемикачі мовних розширень не входять до цільового профілю | #2466 |
| результат-запис із виклику: `Exit(G(..))`, `R := G`, аргумент `const TRecord` | #2483 |
| `Exit(T)` для змінної-запису - ціле копіювання | #2493 |
| `for` над глобальним лічильником усередині підпрограми | #2204 |
| `ParamCount` для Linux x86-64 (`argc - 1`); UEFI відмовляє явно | #2821 |
| нетипізований `file`: `Assign`/`AssignFile`, `Reset`, `BlockRead`, `Close`/`CloseFile`, `IOResult` | #3201 |
| `ParamStr(Index)` для Linux x86-64: аргумент командного рядка як AnsiString (H+), поза `argc` — порожній рядок; у H- і на UEFI відмовляє | #2204 |
| індекс від приведення-вказівника: `PChar(S)[I]`, `PByte(P)[I]`, `PByte(@B[0])[I]` — читання, запис і приймач `Move` | #2204 |
| `{$PACKRECORDS 8}` і `DEFAULT`; `out` як звичайне ім'я; присвоєння через `(вираз)^` | #3205 |
| `{$PACKRECORDS 1}`/`2`/`4` і `packed record`: розкладка запису зі стелею вирівнювання поля; розмір і вирівнювання запису — до тієї ж стелі; `packed record` = стеля 1. Дзеркало `wsm_komora_types.pas`, фікстура `kernel_packrecords1` | #2204 |
| `SizeOf` поля запису й елемента масиву: `SizeOf(S.Reserved)`, `SizeOf(A[i])` — стала, як у FPC; тип дає `DesignatorDesc` без емісії коду. Дзеркало `wsm_komora_read.pas:269`, фікстура `kernel_sizeof_field` | #2204 |
| `CompareByte(Buf1, Buf2, Len)` — вбудована FPC: байти за посиланням, довжина значенням; повертає `Byte(a[i]) - Byte(b[i])` на першому розбіжному байті, 0 — коли всі рівні. Дзеркало `wsm_komora_read.pas:731`, фікстура `kernel_comparebyte` | #2204 |
| асемблер AT&T з ядра (`{$asmmode att}`): регістри, числа, `зсув(%reg)`, мітки `.L`, `lock xchg`, порти, `cr3`; `var` у `cdecl`-асемблері | #3207 |
| приведення масиву до вказівника: `PByte(Buf)[I]`, `PChar(Arr)[I]` — адреса змінної, як від `@Buf[0]`; запис у FPC перечитує байти, тому лишається відмовою | #2204 |
| динамічні масиви `array of T`: `SetLength`, `Length`, `High`, індексація, `Copy`, присвоєння масиву цілком, `var`/`const`-параметри; заголовок довжини `[ptr-8]`, блок з арени | #2204 |
| `Length`/`High`/`Low` над полем запису-динамічним масивом (`Length(S.Items)`) і над елементом масиву; `Low` динамічного масиву й відкритого масиву-параметра — 0, не довжина. Дзеркало `ui/src/vy_os.pas:289`, фікстура `kernel_dynarray_field_bounds` | #2204 |
| `Length` поля запису-рядка: `Length(R.Name)` для `ShortString`, `Length(R.Tag)` для AnsiString, `Length(P^.Name)` через розіменований вказівник. Дзеркало `kernel/wsm_ahci.pas:679` `Length(D.Model)`, фікстура `kernel_length_string_field` | #2204 |
| `ShortString`-поле запису, елемент масиву й `P^.S` як рядковий операнд: порівняння з літералом та іншим рядком, конкатенація (`Rec.S <> 'текст'`, `Rec.S + '!'`); опис дає `AnsiOperandDesc` без емісії коду. Фікстура `kernel_shortstring_field_compare` | #2204 |
| відкритий масив, що сам прийшов параметром (`ImplFormat(Fmt, Args)`), передається далі відкритим масивом: вказівник із рамки й та сама прихована довжина з її слота. Дзеркало `ui/src/vy_os.pas:407`, фікстура `kernel_open_array_param_pass` | #2204 |
| `Length` над відкритим масивом-параметром (`Sum(const A: array of LongInt)`): прихована довжина з того самого слота рамки, що й у `High(A)`; фікстура `kernel_open_array_length` | #2204 |
| Чистий `{$mode fpc}`: результат функції задається її власним ім'ям; неявний `Result` і параметр `out` без перемикачів відхиляються. Фікстури `kernel_function_name_result`, `refuse_fpc_result_without_switch`, `reject_fpc_out_without_switch`  #2204 |
| ініціалізатор глобальної змінної обмеженого рядка: `S: string[N] = '...'` заповнюється стартовим thunk тим самим присвоєнням ShortString (обрізання до місткості типу). Дзеркало `ui/src/vy_disk_view.pas:75`, фікстура `kernel_shortstring_global_init` | #2204 |
| `Exit` із результатом-ShortString: `Exit('літерал')` і `Exit(змінна)` копіюють блок у буфер викликача з обрізанням до місткості результату. Дзеркало `ui/src/vy_disk_view.pas:89` `Exit('0')`, фікстура `kernel_exit_shortstring` | #2204 |
| динамічний масив як аргумент відкритого параметра (`SeenCode(..., AFrom, ...)` для `AFrom: array of LongInt`): вказівник на дані зі слота, довжина — з заголовка `[ptr-8]` (nil — 0); дзеркало `ui/src/vy_fontparse.pas:145`, фікстура `kernel_open_array_dynarg` | #2204 |
| конкатенація двох рядкових літералів у режимі довгих рядків (H+) — AnsiString, як у FPC (`S := 'ab' + 'cd'` для `string` і `ShortString`, `('a' + 'b') <> 'ab'`, `Length('a' + 'b')`); у H- лишається PChar-літерал з пулу. Фікстура `kernel_ansi_literal_concat` | #2204 |
| системна змінна `ExitCode` (LongInt) на Linux: читання, запис і код виходу процесу при нормальному завершенні та `Exit` у головній програмі; у UEFI-цілі ім'я відмовляє | #2204 |
| системна змінна `ErrorAddr` (Pointer) на Linux: читання, запис, на старті `nil`; у UEFI-цілі ім'я відмовляє | #2204 |
| `external name 'FPC_INITIALIZEUNITS'` без тіла: порожня процедура (ret), як хук ініціалізації без секцій initialization; інші `external name` відмовляють | #2204 |
| секції модуля `initialization`/`finalization`: init виконуються на старті в порядку залежностей, final — у зворотному порядку на нормальному виході, `Exit` і `Halt` (як у FPC); у UEFI-цілі finalization відмовляє | #2197 |
| `@` елемента AnsiString: `@Name[1]` для `const`-параметра й `@S[I]` для змінної — адреса байта за вказівником рядка; запис у байт (`S[1] := 'x'`) і `Move(..., S[i], n)` роблять copy-on-write (див. нижче) | #2204 |
| `Chr` над знаковим і беззнаковим цілим, як FPC: результат — молодший байт (`Chr(300)` = `,`, `Chr(-1)` = 255); `Boolean`, `Char` і покажчик — відмова, як у FPC 3.2.2. Дзеркало `wsm_hwinfo.pas:74`, фікстура `kernel_chr_ordinal` | #2204 |
| `Odd(X)` над знаковим і беззнаковим цілим (Byte..QWord, ShortInt..Int64): молодший біт, `Boolean`; `Char`, `Boolean` і покажчик — відмова, як у FPC 3.2.2. Дзеркало `ui/src/vy_fat.pas:310` `if Odd(C) then`, фікстура `kernel_odd` | #2204 |
| `TMemoryManager` із System FPC 3.3.1 (запис 104 байти, 13 полів, з `TryGetMem`) і `GetMemoryManager`/`SetMemoryManager`: слот на 104 байти в `.bss`, запис переноситься 96-байтовою копією; покажчики функцій у слоті спершу нульові (власної купи-менеджера в образі немає), `GetMemoryManager` після `SetMemoryManager` повертає той самий запис. Дзеркало `kernel/src/wsm.kheap.pas:330`, фікстура `kernel_memorymanager` | #2204 |
| `SetLength(A, 0)` над динамічним масивом лишає в слоті `nil`, як FPC (`A = nil` істинне, `High = -1`); зростання після нуля дає свіжий занулений елемент; фікстура `kernel_dynarray_setlength_zero` | #3318 |
| `SetLength(A, -1)` над динамічним масивом — код виходу 201, як у FPC (ERangeError); рядки з від'ємною довжиною лишаються порожніми (`Length = 0`), як у FPC; фікстура `kernel_dynarray_setlength_negative` | #3318 |
| символ-значення в конкатенації `ShortString` (`H-`): `C + 'b'`, `S + C`, `C + C`, `S := C`; у `H+` це вже був `AnsiString`-шлях; фікстура `kernel_shortstring_char_concat` | #2204 |
| `RawByteString` — та сама розкладка, що в `AnsiString` (вказівник на дані й заголовок довжини): змінні, `const`-параметри, тип результату, `Length`, індексація, порівняння, конкатенація; дзеркало `ui/src/vy_utf8.pas:10`, фікстура `kernel_rawbytestring` | #2204 |
| `UTF8String` — стандартний `AnsiString(65001)` з тією самою розкладкою; джерельні байти UTF-8 зберігаються без runtime-перекодування. Змінні, `const`-параметри, тип результату, `Length`, індексація, конкатенація й побайтове порівняння; фікстура `kernel_utf8string` | #2204 |
| нетипізований `var`-параметр в асемблерній підпрограмі (`procedure InvEptSingle(var Descriptor); assembler; nostackframe;`): викликач кладе адресу в регістр System V (rdi, rsi, ...), як FPC 3.2.2; у звичайній підпрограмі нетипізований параметр — і далі відмова. Дзеркало `kernel/src/wsm.vmx.pas:224`, фікстура `kernel_asm_untyped_var_param` | #2204 |
| запис у керуючий регістр: `mov cr0, rdi`, `mov cr4, rdi` (0F 22 /r) поряд із читанням `mov rax, cr0` (0F 20 /r). Дзеркало `kernel/src/wsm.vmx.pas:138` `mov cr0, rdi` і `:143` `mov cr4, rdi`, фікстура `kernel_asm_control_write` | #2204 |
| `shl`/`shr` у вбудованому асемблері: регістр або пам'ять (`qword ptr`) із числом 0..255 чи `cl` (C0/C1 і D2/D3, /4 і /5). Дзеркало `kernel/src/wsm.vmx.pas:105` `shl rdx, 32`, фікстура `kernel_asm_shift` | #2204 |
| `push`/`pop r15` у вбудованому асемблері: зберегти й відновити глобальну базу навколо свого коду можна (запис у r15 у звичайній підпрограмі й далі відмовлено; у суцільному asm-тілі - наступний рядок). Дзеркало `kernel/src/wsm.vmx.pas:242` `push r15` / `:294` `pop r15` у `RunGuest`, фікстура `kernel_asm_push_r15` | #2204 |
| запис у r15 (`mov r15, qword ptr [reg + зсув]`, `mov r15, imm`) у суцільному asm-тілі (`assembler; nostackframe`), де генератор довкола тіла нічого не пише, крім `ret`; `[rip + Змінна]` на Linux - справжня rip-відносна адреса .bss, а не `[r15 + зсув]`, тож r15 можна віддати під регістр гостя. Дзеркало `kernel/src/wsm.vmx.pas` `RunGuest` (`mov r15, qword ptr [rax + 120]` :262) і `GuestCode` (`mov r15, $5A00000F` :332); у звичайній підпрограмі запис у r15 і rbp і далі відмовлено (`refuse_asm_r15_frame`, `refuse_asm_frame_register`); фікстура `kernel_asm_r15_write` | #2204 |
| `Char(Ch)` (приведення до `Char`) як операнд конкатенації рядків: парсер дає його як виклик із `akNamedType` у першому вузлі. Дзеркало `kernel/wsm_nvme.pas:565` `D.Model + Char(Ch)`, фікстура `kernel_char_cast_concat` | #2204 |
| обмежений `ShortString` (`string[40]`, `string[12]`) як аргумент `const`-параметра `ShortString` будь-якої межі, і навпаки: блок той самий, різниця лише в оголошеній межі. Дзеркало `kernel/src/wsm.kernel_nvme.pas:297` `SayModel(Disk.Model)`, фікстура `kernel_bounded_shortstring_const_arg` | #2204 |
| конкатенація `ShortString` (і `AnsiString`-значення, обрізане до межі) як аргумент `const`-параметра `ShortString`: блок-результат іде адресою, як у FPC; у H- межа формального типу такий тимчасовий `ShortString` не ріже, а `AnsiString`-значення ріже. Дзеркало `kernel/src/wsm.kernel_ahci.pas:264` `WsmDiskAdd(NamePrefix + ' порт ' + WsmHwDecName(Port), ...)`, фікстура `kernel_shortstring_concat_const_arg` | #2204 |
| ім'я власного результату-`ShortString` (`F` у тілі `function F: ShortString`) як операнд конкатенації: `F := Chr(...) + F`, `F + C`, `F + 'літерал'`, а також читання `S := F` і `Length(F)`; `EmitStringOperandAddress` бере його через `FindSymbol` (місце за прихованим вказівником), а не гілкою «виклик без дужок». Дзеркало `kernel/src/wsm.kernel_hw.pas:250` `WsmHwDecName`, фікстура `kernel_shortstring_result_name_concat` | #2204 |
| `PQWord = ^QWord`, оголошений ПІСЛЯ рутини з відкритим масивом `array of QWord`: `PointerTo` більше не бере опис відкритого масиву (`IsOpenArrayDesc`) як звичайний вказівник, тож `Put(@Q)` і `Put(PQWord(PtrUInt(@Q)))` передають вказівник, а не приховану довжину. Дзеркало `kernel/src/wsm.kernel_virtio.pas` → `wsm.kernel_hw.pas:165` `WsmMmioWindowInit(..., PQWord(...), ...)`, фікстура `kernel_pointer_after_open_array` | #2204 |
| нетипізована стала-`ShortString` (`const Tag = '...'`) як аргумент `PAnsiChar`: FPC перетворює неявно — вказівник на перший знак блока (адреса + 1); змінну `ShortString` у такий параметр FPC не приймає (`refuse_shortstring_var_pchar_arg`). Дзеркало `kernel/src/wsm.kernel_virtio.pas:173` `StartsWith(Payload, Len, ScratchTag)`, фікстура `kernel_shortstring_const_pchar_arg` | #2204 |
| приведення `AnsiChar(X)` як символ-значення в конкатенації рядків (`S := S + AnsiChar(Code)`, ланцюг `AnsiChar(...) + AnsiChar(...)`, `Ord(AnsiChar($E9))`): парсер дає його викликом зі звичайним ідентифікатором, і `IsCharOperandNode` тепер бачить ім'я-тип `ttChar`. Дзеркало `ui/src/vy_fat.pas:333` `AppendUtf8`, фікстура `kernel_ansichar_cast_concat` | #2204 |
| `SetCodePage(S, CP, False)` для `RawByteString` і сталі кодової сторінки FPC `CP_UTF8` (65001), `CP_NONE` (65535), `CP_ACP` (0), `CP_ASCII` (20127): у Кісточки заголовка кодової сторінки немає, тож `Convert = False` нічого не робить, а `Convert = True` відмовляє (`refuse_setcodepage_convert`). Дзеркало `ui/src/vy_fat.pas:350`, фікстура `kernel_setcodepage` | #2204 |
| вкладена рутина затіняє однойменну глобальну з іншого модуля: `CalledRoutine` спершу бере власну рутину модуля (`FindOwnRoutine`), а вже потім дивиться на глобальні. Дзеркало `ui/src/vy_fat.pas:532` (вкладена `Sector` у `FatList` проти `Sector: TOsSector` із `vy_disk_view.pas`), фікстура `kernel_nested_shadows_unit_global` з модулем `kmod_sector_global` | #2204 |
| конвенція `ms_abi_default` / `ms_abi_cdecl` (Microsoft x64): перші чотири аргументи в rcx, rdx, r8, r9, п'ятий на стеку за тіньовим блоком 32 байти; результат у rax. Працює і в процедурному типі, і в оголошенні підпрограми, і при виклику через змінну чи поле запису (`IsMsAbi`). Дзеркало `kernel/src/wsm.efivars.pas:29` `TGetVariable`, фікстура `kernel_ms_abi_call` | #2204 |
| запис в елемент `AnsiString` (`S[i] := x`) і `Move(src, S[i], n)` — copy-on-write: якщо лічильник посилань блока не 1 (стала пулу чи спільний блок), рядок копіюється в купу `SetLength`, новий вказівник кладеться в слот; свіжі блоки `SetLength` мають лічильник 1. Дзеркало `ui/src/vy_fat.pas:614` `Move(B[0], Data[Got + 1], Part)`, фікстура `kernel_ansistring_index_write` | #2204 |
| запис-параметр за значенням (`procedure P(E: TRec)`): викликач копіює запис у тимчасовий блок рамки й передає адресу (`ValueRecordArgument`), тіло читає запис через вказівник (`plReference`), тож зміни в підпрограмі викликач не бачить. Дзеркало `ui/src/vy_faily_view.pas:260` `OpenFolder(E: TFatEntry)`, фікстура `kernel_record_by_value_param` | #2204 |
| `Str(V, S)` для цілих у `AnsiString`: десятковий запис числа в рядок (цифри в буфері на стеку, далі новий блок купи `SetLength` з лічильником 1; мінус для знакових типів). Ширини й `ShortString`-цілі немає — відмова. Дзеркало `ui/src/vy_faily_view.pas:91` `Str(V, Num)`, фікстура `kernel_str_integer` | #2204 |
| `Delete(S, Index, Count)` над `AnsiString`: прибирає `Count` знаків від 1-базового `Index`; `Index < 1` чи `Index > Length(S)` і `Count <= 0` — нічого, `Count` понад хвіст обрізається. Перед записом copy-on-write (`EmitUniqueAnsiSlot`), далі зсув байтів `rep movsb` і нова довжина в заголовку. Дзеркало `ui/src/vy_faily_view.pas:354` `Delete(Rest, 1, Length(Head))`, фікстура `kernel_delete_string` | #2204 |
| цілі сталі System у режимі fpc: `MaxInt` 32767, `MaxSmallInt` 32767, `MaxLongInt` 2147483647 (`IntConstIdent` у `TryConst`). Дзеркало `ui/src/vy_faily_view.pas:220` `FailyMove(-MaxInt div 2)`, фікстура `kernel_maxint_constants` | #2204 |
| `Pos(Sub, S)` для `AnsiString`: номер першого входження (з 1), 0 — не знайдено; порожній `Sub` дає 0 (як у FPC 3.2.2), `Sub` довший за `S` — 0. Дзеркало `ui/src/vy_faily_view.pas:370` `Pos(#0, Data)`, фікстура `kernel_pos_string` | #2204 |
| `StringOfChar(C, N)` для `AnsiString`: рядок із N однакових символів (блок купи `SetLength`, дані `rep stosb`, від'ємне N — порожній рядок). Дзеркало `ui/src/vy_faily_view.pas:492` `StringOfChar(' ', Gap)`, фікстура `kernel_stringofchar` | #2204 |
| `Val(S, V, Code)` для цілих: пропускає провідні пробіли, знак +/-, префікс `$` чи `0x`; вихід за межі цілі — `Code` дорівнює позиції цифри, що переповнила (з 1), і `V := 0`, як у FPC 3.3.1; шістнадцяткове значення загортається в розрядність цілі (`$FFFFFFFF` у LongInt дає -1), а за розрядність — така сама відмова з позицією; беззнаковій цілі `-` не можна (`Code` — позиція знака); на нецифровому символі `Code` — його позиція (з 1) і `V := 0`, інакше `Code := 0`. 64-бітні цілі — відмова backend-у. Дзеркало `ui/src/vy_events.pas:277` `Val(Copy(N, 2, Length(N)), F, Code)`, фікстура `kernel_val_integer` | #2204 |
| `Abs(X)` для цілих: знакові - дзеркало двійкового доповнення зі звуженням до типу (`Abs(Low(LongInt))` лишається `Low(LongInt)`, як у FPC), беззнакові - самі біти; `Char`/`Boolean`/покажчик - відмова, і `QWord` теж (у FPC 3.3.1 неоднозначний вибір перевантаження). Дзеркало `ui/src/vy_events.pas:357` `(Abs(X - T.X) <= DblSlop)`, фікстури `kernel_abs`, `refuse_abs_char`, `refuse_abs_qword` | #2204 |
| Односимвольний літерал як елемент сталої `array[..] of ShortString` чи `array[..] of string` (режим H+): лексер дає `akCharacterLiteral`, а не `akStringLiteral`, і елемент став рядком довжини 1. Дзеркало `ui/src/vy_layout.pas:47` `const UkPunctPlain: array[0..10] of string = ('-', '=', ...)`, фікстура `kernel_const_string_char_elem` | #2204 |
| `Copy(S, Index, Count)` над `ShortString` як значення (не присвоєння): блок `ShortString[255]` із тимчасової арени (`EmitCopyShortStringValue`), джерело - будь-який `ShortString`-операнд (змінна, поле, виклик, конкатенація); `Index < 1` зводиться до 1, `Count` за лишком обрізається, `Index` за кінцем і `Count <= 0` дають порожній рядок. Дзеркало `ui/src/vy_ctrl.pas:214` `TextWidthUtf8(Copy(C.Text, ...))`, фікстура `kernel_shortstring_copy_value` (відмова `refuse_copy_in_expression` знята) | #2204 |
| `Insert(T, S, Index)` для `ShortString`-призначення (змінна й поле запису): `Index < 1` зводиться до 1, `Index > Length(S)` дописує в кінець, довжина обрізається до місткості `string[N]`; джерело `T` — рядкове значення `ShortString`, символ або `AnsiString` (у H+). Дзеркало `ui/src/vy_ctrl.pas:393` `Insert(T, C.Text, C.Caret + 1)`, фікстура `kernel_shortstring_insert` | #2204 |
| `Delete(S, Index, Count)` для `ShortString`-призначення: `Index < 1`, `Index > Length(S)` або `Count <= 0` — нічого (як FPC 3.2.2), `Count` обрізається до лишку, хвіст зсувається ліворуч. Дзеркало `ui/src/vy_ctrl.pas:406` `Delete(C.Text, P, C.Caret - P + 1)`, фікстура `kernel_shortstring_delete` | #2204 |
| `Copy(ShortString, …)` у порівнянні: `IsStringOperand` і `EmitStringOperand` бачать його як рядкове значення (доти `Copy(S, 2, 2) <> 'bc'` відмовляв `ceTypeMismatch`). Фікстура `kernel_shortstring_copy_expr` | #2204 |
| Вбудовані, записані через `System.` (`System.Copy`, `System.Length`, `System.Delete`, …): ім'я береться з поля `System.X`, аргументи — з дітей вузла виклику. Дзеркало `ui/src/vy_fm_fs.pas:345` `System.Copy(Dst, 1, Length(Src) + 1) = Src + '/'`, фікстура `kernel_system_qualified` | #2204 |
| `const S: AnsiString` в асемблерній підпрограмі (`assembler; nostackframe`): вказівник на дані рядка в тому самому регістрі System V, як FPC 3.2.2 (`[reg - 8]` — довжина); доти перевірка параметрів асемблерної підпрограми знала лише скаляри, переліки й вказівники. Дзеркало `kernel/src/wsm.rtlboot.pas:53` (`NoBasicEvent`), фікстура `kernel_asm_const_ansistring` | #2204 |
| `PEventState` і `PRTLEvent` — вбудовані вказівники System на порожні непрозорі записи: `SizeOf(P) = 8`, `SizeOf(P^) = 0`, `nil`-присвоєння й порівняння, приведення `PRTLEvent(PtrUInt(1))`. Дзеркало `kernel/src/wsm.rtlboot.pas:53` (`NoBasicEvent`, `NoEvent`), фікстура `kernel_system_event_pointer` | #2204 |
| `PUnicodeChar`/`PWideChar`, `UnicodeChar`/`WideChar` і `TSystemCodePage` — вбудовані типи System FPC: 16-бітний беззнаковий символ (2 байти) і вказівник на нього (8), кодова сторінка — 16-бітне беззнакове (`High = 65535`); Кісточка тримає їх як `ttWord`, вказівники — `PointerTo(ttWord)`. Символьний літерал у `UnicodeChar` лишається відмовою (`refuse_unicodechar_char_literal`). Дзеркало `kernel/src/wsm.rtlboot.pas:84` (`KernelUnicodeToAnsi`), фікстура `kernel_system_unicodechar` | #2204 |
| `UnicodeString` — вбудований 16-бітний рядок System FPC: змінна 8 байтів (вказівник на дані із заголовком, як в `AnsiString`), окремий опис `dkUnicodeStr` — довжина в заголовку в байтах, тож `Length`/`SetLength` не можна вести AnsiString-шляхом. Поки що працюють лише оголошення, параметри, `SizeOf`, `@S` і `Pointer(S)`; `SetLength`, `Length` і рядковий літерал — відмови (`refuse_unicodestring_setlength`, `refuse_unicodestring_length`, `refuse_unicodestring_literal`). Дзеркало `kernel/src/wsm.rtlboot.pas:101` (`KernelAnsiToUnicode`), фікстура `kernel_unicodestring_type` | #2204 |

**Межі множин:** backend підтримує лише множини з переліченим базовим типом
до 32 значень. Множини зі скалярною основою (зокрема `set of Byte` та
`set of Char`) поки відхиляються: однієї 32-бітової маски для них недостатньо.
Фікстура `refuse_set_byte_layout` підтверджує, що FPC зберігає обидва типи у
32 байтах і представляє елементи 0, 31, 32 та 255, а Кісточка відмовляє до
створення ELF замість тихого обрізання.

## Перший профіль граматики

Наведена граматика - компактна схема підтриманого ядра, не повна граматика FPC.
Синтаксичні діаграми Вірта для неї: [GRAMMAR.md](GRAMMAR.md) - з посиланням на
кожну процедуру розбору, щоб діаграма й код не розходились; звірку посилань
виконує `make kistochka-selftest` (`tests/grammar_check.lpr`). Нотація,
обов'язкова для всіх: [GRAMMAR-STYLE.md](GRAMMAR-STYLE.md).

```ebnf
source          = program | unit ;

program         = "program" identifier ";" uses? declarations
                  compound "." ;

unit            = "unit" qualified-name ";"
                  "interface" uses? declarations
                  "implementation" uses? declarations
                  "end" "." ;

uses            = "uses" qualified-name { "," qualified-name } ";" ;
declarations    = { const-section | type-section | var-section | routine } ;

const-section   = "const" { identifier [ ":" type-spec ] "=" const-value ";" } ;
const-value     = expression | "(" expression { "," expression } ")" ;
type-section    = "type" { identifier "=" type-spec ";" } ;
var-section     = "var" { identifier-list ":" type-spec [ "=" expression ] ";" } ;

routine         = ("procedure" | "function") identifier parameters?
                  [ ":" type-spec ] ";"
                  declarations compound ";" ;

parameters      = "(" [ parameter { ";" parameter } ] ")" ;
parameter       = [ "const" | "var" | "out" ]
                  identifier-list ":" type-spec ;

type-spec       = identifier | builtin-type
                | "^" type-spec
                | [ "packed" ] "array" "[" ( bound ".." bound | identifier )
                  "]" "of" type-spec
                | [ "packed" ] "record" field-declarations "end"
                | "(" identifier { "," identifier } ")" ;

compound        = "begin" { statement [ ";" ] } "end" ;
statement       = compound | assignment | call | if | while | for
                | repeat | case | restricted-asm | try-statement
                | break | continue ;

try-statement   = "try" { statement [ ";" ] } "finally"
                  { statement [ ";" ] } "end" ;

restricted-asm  = "asm" { simple-instruction | local-label } "end" ;

expression      = simple-expression [ relational-op simple-expression ] ;
simple-expression = [ "+" | "-" ] term { ("+" | "-" | "or" | "xor") term } ;
term            = factor { ("*" | "div" | "mod" | "and" | "shl" | "shr") factor } ;
factor          = "not" factor | "@" designator | designator
                | integer | character | boolean | "nil"
                | builtin-type "(" expression ")" | "(" expression ")" ;
```

Наявний набір типів охоплює `Byte`, `Word`, `LongWord`, `QWord`, `LongInt`, `Int64`, `Boolean`, `Char`, `Pointer`, `PtrUInt`, іменовані типи, вказівники, статичні масиви, записи й переліки. `packed record` і `packed array` зберігаються як окрема властивість вузла AST. Для `packed record` і для запису під `{$PACKRECORDS 1}`/`2`/`4` розкладка справді рахується зі стелею вирівнювання (фікстура `kernel_packrecords1` звіряє `SizeOf` із FPC); `packed array` лишається самим маркером, без окремої обіцянки. Для першого робочого профілю також потрібні блоки, умовні оператори, цикли, `case`, підпрограми та приведення вбудованих типів у формах, що перевіряються fixture-ами.

Це **не** означає підтримку всіх варіантів ObjFPC цих конструкцій. Межі задає реалізація й корпус перевірок нижче. Класи, винятки, `UnicodeString`/`WideString`, динамічні масиви, generics, необмежений assembler, довільні директиви компілятора, перевантаження та речова арифметика не входять до профілю. Байтові рядки `AnsiString`, `RawByteString` і `UTF8String` мають обмежений спільний FPC x86-64 ABI; автоматичне runtime-перекодування між різними кодовими сторінками не підтримується. Оператор `/` не приймається як цілочисельне ділення: у профілі є `div`.

## Семантика зараз

**Один робочий шлях.** CLI передає джерело через лексер, рекурсивний парсер та AST безпосередньо до кодогенератора. Генератор сам збирає потрібні оголошення й шукає змінні, типи та підпрограми у власних таблицях. Раніше поруч існували окремі `kistochka_resolver` і `kistochka_symbols`, але їх не викликав CLI, а `ResolvedSymbolId` не читав кодогенератор; ці дубльовані компоненти прибрано. Підтримані випадки захищені позитивними й негативними differential fixtures проти FPC. Успішний parse сам по собі не означає, що довільна програма семантично коректна.

Блок `{$asmmode att}` переписує в Intel-запис `kistochka_att.pas` і кодує той самий асемблер; усе поза профілем ядра - відмова (фікстури `kernel_att_asm`, `refuse_att_asm`).

Перший Intel-asm профіль потребує точної директиви `{$asmmode intel}` і модифікаторів процедури `assembler; nostackframe`. Дозволені лише безоперандні `cli`, `sti`, `hlt`, `pause`, `cld`, `ret`, `iretq`, `cpuid`, `xgetbv`, `rdtsc`, `rdtscp`, `syscall` (фікстура `kernel_asm_syscall`: прямий виклик ядра без BaseUnix); `jmp @label`; і двооперандні `mov`, `in`, `out` із простими атомами регістр/ім'я або беззнаковий літерал. Адресація пам'яті, size qualifiers, clobber-списки й невідомі мнемоніки відхиляються. Парсер зберігає asm як один непрозорий вузол AST; кодує його генератор (крок 6): регістри rax...r15, eax...r15d, ax...r15w, al...r15b, імена змінних з пам'яті (глобальні й локальні), `in`/`out` з `dx` або байтовою сталою, `jmp @мітка` (rel32). Регістри `r15` (глобальна база) і `rsp`/`rbp` (у підпрограмах з кадром) для запису заборонені; у суцільному `assembler; nostackframe`-тілі, де генератор довкола asm нічого не пише, крім `ret`, усі три вільні (asm сам зберігає й повертає r15); `ret` дописує сам генератор, як FPC, тож тіло `assembler; nostackframe` може закінчуватися будь-чим (у ядрі - `in al, 71h` у `wsm.rtc.pas`); явний `ret`/`iretq` у тілі лишається дозволеним і стоїть перед дописаним недосяжним. Фікстура `kernel_asm_nostackframe_return` звіряє обидві форми з FPC. Підпрограма-асемблер без параметрів. Ініціалізатори змінних поки відхиляються: синтаксичне прийняття не означає підтримки codegen.

## Компактна збірка

Ціль `kistochka-selftest` за замовчуванням додає `-CX -XX -Xs`: smartlinking для юнітів, smartlinking під час компонування та strip готового бінарника. Це налаштування локальне для Кісточки й не змінює глобальні `FPCFLAGS` або інші програми WSM. Його можна перевизначити через `KISTOCHKA_SIZE_FLAGS`.

Прапорці оптимізують склад і розмір executable; вони не змінюють мовну семантику й не є доказом сумісності. Розмір бінарника фіксується окремим бюджетним кроком після вимірювання exact-head CI.

## Ресурсні межі й відмови

Межі навмисно скінченні й перевіряються до виходу за буфер:
- файл джерела - не більше 1 MiB;
- AST - не більше 81920 вузлів на модуль (≈3-4 вузли на рядок: ~8 тисяч рядків; було 4096 і ~1000 рядків - стеля самозбірки; виміряно на ядрі: 3,8 вузла на рядок у wsm.pci, 4,2 у wsm.kheap, 2,0 у wsm.kernel_irq);
- таблиця символів - не більше 2048 символів і 128 областей;
- модулів - не більше 16: пул арен драйвера - типізований масив рівно з
  `ArenaPoolModules` (16) арен, по одній на розібраний модуль; 15 модулів плюс
  головна програма влазять, 17-та арена відхиляється кодом 2, а не переповнює
  стек обходу (`module_pool_limit.sh`; до 24.12 пул був байтовим буфером
  `16 * 3145728` і вміщував лише 13 арен, бо `TAstNode` - 56, а не 48 байтів);
- вкладеність парсера, парсера виразів і семантичного обходу - не більше 128 рівнів;
- підпрограм в ОДНОМУ модулі - не більше 512 (`KISTOCHKA_MAX_ROUTINES`), разом
  на прогін - не більше 2048 (`KISTOCHKA_MAX_TOTAL_ROUTINES`). Межа була 256:
  `kistochka_codegen.pas` мав рівно 256 підпрограм, тож будь-яка нова в ньому
  давала `ceTooLarge` на самозборі драйвера, хоч FPC такий юніт збирає
  (`kernel_routines_above_256` - 260 підпрограм). Тимчасовий слот виклику через
  змінну тепер лежить ПОЗА індексами справжніх підпрограм: раніше він стояв на
  індексі 256 і, щойно підпрограм ставало більше за 256, затирав запис
  підпрограми №256 (`kernel_routines_above_256`). `refuse_too_many_routines`
  тримає саму межу - 513 підпрограм відмовляє `ceTooLarge`.

Невідома конструкція або перевищення межі відхиляє файл із позицією та кодом помилки. Відмова є штатним результатом: Кісточка не повинна мовчки приймати непідтриманий синтаксис.

**Життєвий цикл джерел:** raw-buffer `ReadSource` звільняється після розгортання включень; тимчасові буфери include — після копіювання. Розгорнутий `Module.Source` належить запису модуля до завершення `GenerateElfModules`: у разі помилки координати діагностики обчислюються до звільнення, після чого всі джерела модулів відпускаються однією процедурою. Прапорець `--buffer-stats` призначений для самотесту й показує баланс map/unmap; у звичайному запуску статистика не друкується.

## Саморозбір

`kistochka-selftest` розбирає `kistochka/kistochka.lpr` тим самим парсером, який щойно зібрано (`tests/selfparse.sh`). Драйвер тягне решту модулів через `uses`, тож це перевірка всього компілятора, а не одного файлу. Без неї поломка на кшталт змінної з іменем вбудованого типу `Word` могла б пройти звичайні fixtures. Тепер самотест автоматично запускає драйвер на власних джерелах і окремо перевіряє двоетапну самозбірку.

Запуск із дерева репозиторію:

```sh
make -C tools/pascal kistochka-selftest
tools/pascal/kistochka/kistochka FILE.pas
tools/pascal/kistochka/kistochka --ast FILE.pas
```

CLI читає файл у фіксований буфер. Код завершення `0` означає, що frontend прийняв синтаксис або codegen створив ELF; `1` - синтаксична чи codegen-відмова; `2` - помилка аргументів, розміру файла чи введення-виведення. `--ast` додатково друкує вузли й байтові діапазони. `-dNAME` (можна кілька) оголошує компіляційний символ для `IFDEF`/`IFNDEF`, як у FPC; ним збірка ядра передає `-dWSM_KERNEL`. Директива `{$DEFINE NAME}` у джерелі додає такий самий символ (у неактивній гілці `IFDEF` не діє).

## Перша відтворювана самозбірка (20.12.2026)

Цього дня Кісточка вперше пройшла не лише саморозбір, а й двоетапне відтворення власного виконуваного компілятора:

1. **Stage 0:** Free Pascal 3.2.2 компілює `kistochka.lpr` і потрібні Pascal units.
2. **Stage 1:** отриманий FPC компілятор запускає Кісточку та генерує ELF із тих самих джерел.
3. **Stage 2:** Stage 1 запускається повторно й генерує ще один ELF із тих самих джерел.

`tests/selfbuild_stage_chain.sh` перевіряє, що Stage 1 і Stage 2 існують і `cmp` підтверджує їхню повну побайтову тотожність. Окремий локальний прогін дав:

- розмір Stage 1 і Stage 2: **322 751 байт**;
- SHA-256 обох: `86b1382a719d0ec574105ef80739a654450e676279cca5ab8438e4daec668f08`;
- результат: `KISTOCHKA-STAGE-CHAIN-PASS`.

Перевірка запускається автоматично наприкінці `make -C tools/pascal kistochka-selftest`; це не ручний експеримент, забутий поза CI. Повний локальний прогін на FPC 3.2.2 завершився з кодом 0 за 91,06 с: AST 40/40, 180 FPC fixtures, 2 ObjFPC fixtures, 288 assembler forms, KOI8-U 822/0; покриття `kernel/src` - parse 27/30 і codegen 10/30. Звіт для власного дерева Кісточки: `driver=1 parse=16 codegen=7`.

**Що саме доведено:** FPC-built Stage 0 породив Stage 1; сам Stage 1 повторно породив побайтно тотожний Stage 2. Це доказ відтворюваності другого покоління основного компілятора.

**Поведінка Stage 1:** тотожність поколінь не каже, чи компілятор правильний, тому той самий сценарій проганяє Stage 1 по наборах `compat/codegen` і `compat/objfpc`, порівнюючи з FPC (рядок `KISTOCHKA-STAGE1-BEHAVIOUR-PASS`). Це перевіряє лише те, що покрито фікстурами, і не замінює DDC.

**Чого ще не доведено:** FPC-built Stage 0 має 173 744 байти й SHA-256 `b7c91cbf125ce4e5944511f5810cc685aa6687b76ebe7ff38b13c7b29b378543`, тоді як Stage 1 має 322 751 байт і SHA-256 вище. Вони не збігаються. Отже, критерій побайтової рівності FPC-built і Kistochka-built компіляторів, повна кодогенерація всіх власних інструментів, повне ядро та образ Вишні ще попереду. DDC також не оголошується виконаним.

### Свіже порівняння Stage 0 і Stage 1

На `main` `86ccca1b7a8675d5f65e680bcfe8635aa2ae1c57` з FPC 3.3.1 у WSL побудовані:

| Артефакт | Розмір | SHA-256 |
|---|---:|---|
| Stage 0, зібраний FPC | 198 936 байтів | `86e857bf91e5c206b932a0ccd3c480fc7fbada97026b1b008b4374640661544d` |
| Stage 1, зібраний Кісточкою | 325 986 байтів | `da6f9600e4bb17b1d7fea8b047d5c2056d9ecb43f4b67fb6099e85268b42da23` |

`readelf` показує конкретну різницю формату: в Stage 0 є 7 програмних заголовків і 11 секцій, а в Stage 1 — 2 програмні заголовки й немає таблиці секцій. Точки входу також різні (`0x401000` і `0x4000b0`). Це підтверджує, що два компілятори зараз компонують різну структуру ELF; це ще не пояснює всі відмінності машинного коду й не доводить рівність FPC-built та Kistochka-built файлів. `selfbuild_stage_chain.sh` тепер щоразу друкує розмір і SHA-256 Stage 0 та Stage 1 і позначає їхню тотожність лише як діагностику; обов'язковою лишається сувора побайтова перевірка Stage 1 = Stage 2. Звідки саме береться різниця розмірів (увесь розрив дає FPC `-XX` smart linking, а не гірший код Кісточки; в однакових умовах, без `-XX`, Кісточка дає 433 791 проти 469 944) - у [вимірі](../../../docs/compilers/kistochka-stage0-stage1-diff.md).

Коміт, який закріпив перевірку в загальному самотесті: [1fec7a32](https://github.com/juv4uk/wsm-desktop/commit/1fec7a325cec011d804e0be337016793ce1672be).

## Докази сумісності

CI збирає ядро Кісточки закріпленим Free Pascal 3.3.1 у чистому режимі FPC. Кодогенератор, самотести Кісточки й `tests/grammar_check.lpr` також використовують `{$mode fpc}` без перемикачів; `Makefile` задає `-Mfpc` (`KISTOCHKA_TEST_FPCFLAGS`). Окремі фікстури `compat/objfpc/` збережено лише як ізольовані порівняльні свідки синтаксису ObjFPC; вони не входять до цільового коду Вишні.

Невеликий differential-корпус у `compat/` перевіряє арифметику, керування потоком, виклики підпрограм і приведення типів: Кісточка приймає ці джерела, FPC компілює їх, а створені тестові програми виконуються. Fixture `packed_types.pas` перевіряє packed-масив і запис: Кісточка приймає синтаксис, а FPC компілює й виконує програму. Окремий fixture `excluded_single.pas` FPC приймає, але Кісточка має відхилити (дійсні числа поза підмножиною). CI перевіряє незмінені файли `kernel/src` без вирізання директив і виводить
фактичне покриття. Зокрема, UTF-8 codepage-декларація перевіряється позитивним
fixture-ом; невідомий codepage - негативним.

Цей корпус доводить сумісність **лише для перевірених прикладів** на закріпленій у workflow версії FPC. Повна сумісність з усім ObjFPC, інші версії FPC, числова семантика всіх граничних випадків і виконання довільних програм - **NOT_VERIFIED**. Нові конструкції додаються лише разом із позитивним і негативним fixture-ами та перевіркою проти FPC.

Звіт `kistochka-kernel-report` окремо рахує розбір і backend-кодогенерацію кожного `kernel/src/*.pas`. Для перевірки backend кожен unit подається до `GenerateElfModules` разом із мінімальною програмою-споживачем; невідомі залежності та непідтримані конструкції лишаються відмовами, а не зараховуються як успіх. Локальна differential-перевірка на FPC 3.3.1 (21.12.2026): **parse 28/30, codegen 13/30**. Вбудовані нижні межі повного self-test — 24 parsed і 2 згенеровані модулі; вони блокують падіння нижче цих значень, а не кожне зменшення від поточного результату. Точний список PASS/NOT_YET і причини DEP_BLOCKED друкує `kistochka-kernel-report` наприкінці самотесту. Якщо `ceUnknownName` у головному модулі спричинений залежністю, яку Кісточка не розібрала, звіт пише `codegen DEP_BLOCKED` із назвою цієї залежності та рядком; якщо ім'я взагалі відсутнє в дереві (наприклад, `SysUtils`), рядок `codegen NOT_YET` отримує suffix `(немає в дереві: ...)`. Підсумковий рядок `deps:` показує, скільки залежностей не розібрано, скільки не знайдено, скільком модулям це дало `ceUnknownName`. Такі відмови не є стінами кодогенерації: спершу треба розібрати саму залежність. Пошукові теки звіту мусять збігатися зі збіркою ядра (`kernel/tools/wsm_build.lpr`): `kernel/src`, `kernel`, `ui/src` і `tools/pascal` — без останньої `wsm_sha256`, `wsm_komora_commit`, `wsm_komora_read` і `wsm_komora_types` виглядали як «немає в дереві», і `wsm.kernel_ahci`, `wsm.kernel_komora`, `wsm.kernel_virtio` отримували `ceUnknownName` замість `DEP_BLOCKED` на `wsm_komora_types.pas`. Ці межі перевіряються наприкінці `make -C tools/pascal kistochka-selftest`. Звіт оголошує `WSM_KERNEL` (`LexerAddDefine`), бо саме з `-dWSM_KERNEL` збирають ядро: без цього символу Кісточка бере гілку `vy_os_host` і показує стіну «немає в дереві: `SysUtils`» там, де ядро насправді йде в `vy_os_kernel`.

**Відстань до самозбірки.** Окрема ціль `make -C tools/pascal kistochka-selfbuild-report` ганяє той самий звіт на власних модулях Кісточки й показує, скільком із них вона дає AST (`parse`) і образ (`codegen`). Друкує дві групи: модулі замикання `uses` від `kistochka.lpr` (це і є стіна самозбірки) і решту - самотести та звіти, які стіною не є. Ратчет лежить у `tests/selfbuild-baseline.txt`, числа можуть лише зростати. Це міра простоти компілятора, а не швидкості: див. [журнал вимірювань](../../../docs/performance/KISTOCHKA-BENCHMARKS.md). Це вимір поточного покриття, а не твердження про готовність повного ядра.

**Ратчет корпусу ядра.** Звіт по `kernel/src` довго був лише виміром: 24.12 злиття двох PR на ту саму стіну лишило дубль `TKmIndexFrame`, `wsm.kernel_komora` і `wsm.kernel_virtio` втратили `codegen PASS`, число впало 27/46 -> 26/46, і жодна перевірка не почервоніла. Тепер `tests/kernel_coverage_ratchet.sh` звіряє звіт із `tests/kernel-coverage-baseline.txt`: модуль, який одного разу дав `codegen PASS`, більше його не втрачає, а числа `parse` і `codegen` можуть лише зростати. Новий PASS не ламає перевірку - скрипт підказує рядок для бази. Ратчет входить у `kistochka-selftest`, окремо - `make -C tools/pascal kistochka-kernel-ratchet`; сам скрипт має власний самотест на штучних звітах.

**Стан перевірки власних джерел (27.12.2026):** у каталозі Кісточки лишилося 13 Pascal-файлів (`12 .pas` і `kistochka.lpr`); після вилучення непідключених resolver/symbols кожен проходить AST і codegen (`parse 13/13`, `codegen 13/13`), а драйвер збирає сам себе. Останній блокер, `kistochka_kernel_report.pas`, більше не тягне ні `SysUtils`, ні `cwstring`: файли читає `open(2)`/`read(0)`/`close(3)`, каталог - `getdents64(217)`, середовище - `/proc/self/environ`, `Trim`/`Format`/`FileExists`/`FindFirst`/`Val` - власні, кириличні підписи - UTF-8 байтами літералів. Вивід збігається з FPC-версією побайтово і на власному дереві, і на корпусі ядра (`parse 40/41`, `codegen 23/41`). Самозібрана Кісточка (Stage 1) збирає власні самотести - expression, AST, lexer і головний - і всі чотири дають той самий вивід і той самий код виходу, що й FPC-збірка (`KISTOCHKA-STAGE1-SELFTESTS-PASS` у `tests/selfbuild_stage_chain.sh`). Цю рівність стереже `tests/selfbuild_report_selfhost.sh` (у `kistochka-selftest`): він збирає звіт самою Кісточкою й вимагає побайтово той самий вивід на обох корпусах - кодогенерація модуля ще не доказ, що програма поводиться правильно.

`tests/codegen.sh` додатково міряє **вартість одного оператора**: дві фікстури `kernel_operator_bytes_a` і `kernel_operator_bytes_b` містять 50 і 150 однакових `R := R + 1`, а нахил між їхніми розмірами дає байти на оператор без сталої частини (пролог, епілог, заголовок ELF). Число друкується рядком `OPERATOR_BYTES=` і анотацією в CI. Це той самий замір, яким #2387 наміряв 32 байти на оператор і який печхол #2389 опустив нижче 24.

## Наступні етапи

1. Розширювати кодогенерацію власного дерева Кісточки лише для реально потрібних конструкцій; перед додаванням мовної можливості спершу перевіряти, чи простіше переписати джерело в уже підтриманій підмножині FPC mode.
2. Закривати parse/codegen прогалини цільових модулів ядра й залежностей, зберігаючи точні позитивні та негативні fixtures проти FPC.
3. Дослідити й усунути причини різниці між FPC-built Stage 0 та Kistochka-built Stage 1; вимагати побайтової рівності лише після пояснення ELF layout і однакових умов компонування.
4. Після повного FPC-mode self-hosting окремо підготувати source manifest і trusted chain для DDC.

Кісточка вже є виконуваним компілятором із доведеною двоетапною самозбіркою основного компілятора; вона ще не є повністю самостійним інструментарієм для збирання всього дерева Вишні.

## Стан і ціль

Є лексер, парсер, AST та кодогенератор із власними таблицями оголошень. Директиви режиму (`{$mode fpc}`, окремий маркер `{$mode objfpc}` лише для старих порівняльних фікстур, `{$H+-}`, `{$J+-}`) та точні декларації
`{$codepage UTF8}` пропускається; інші кодові сторінки відхиляються.
Джерела репозиторію мають `{$CODEPAGE UTF8}`.

Умовна компіляція підтримує `{$IFDEF}`, `{$IFNDEF}`, `{$ELSE}` і `{$ENDIF}`:
імена директив та визначених символів нечутливі до ASCII-регістру; у пропущеній гілці рядки з подвоєними
лапками, `//`, вкладені `{...}` і `(*...*)` не видають текст усередині себе за директиви. Повторний `ELSE`,
зайвий `ENDIF` і незакритий умовний рівень відхиляються. Визначені лише `CPUX86_64`, `CPU64`,
`ENDIAN_LITTLE` і `UNIX`; інші символи не визначені. Include та невідомі директиви відхиляються;
виняток - точна `{$asmmode intel}` для вузького профілю вище і `{$POINTERMATH ON}`: він лише
знімає заборону на індексацію вказівника, яку Кісточка вже вміє (`kernel_pointermath_directive`),
тоді як `{$POINTERMATH OFF}` навпаки забороняє її й тому відхиляється. Саме ця директива тримала
`kernel/src/wsm.kernel_komora.pas` поза розбором - parse корпусу ядра 36/38 → 37/38. Позитивні фікстури -
`kernel_ifdef_lexical_skip` і `kernel_ifdef_casefold`, негативні - `reject_ifdef_*` (#2393).
Підтверджена локальна база за `make -C tools/pascal kistochka-selftest` від 21.12.2026:
**parse 28/30, codegen 13/30**; ці числа перевіряються наприкінці повного самотесту й не є доказом
готовності всього ядра.
Окремого resolver-проходу немає: перевірки підтриманої підмножини та пошук оголошень виконуються в кодогенераторі. Він створює статичний ELF64 для документованого профілю; непідтримані конструкції відхиляються, а файл не створюється.

**Поточний рубіж ядра:** розбір 28/30 і кодогенерація 13/30 файлів `kernel/src`. `string[95]` у `wsm.power.pas` має перевірений backend: точний розмір ShortString, обрізання присвоєння, `Length`, індексування та `Copy` у bounded destination. `Assigned` і cdecl-процедурні поля працюють для перевірених вказівників і регістрового System V ABI; `Default(TRecord)` занулює запис лише за точного збігу типів. Для Linux ELF перевірено глобальний `public name` у cdecl-процедур і асемблерної процедури `assembler; nostackframe`; обидва символи перевіряються в ELF від FPC і Кісточки (`kernel_public_name`). Решта parse-блокерів — `wsm.power_x86_64.pas` (відмова біля рядка 19) і залежність `wsm.entry.pas` від відсутнього в цій перевірці `bootloader_config.inc`. Наступна ціль — розібрати ці залежності, а потім послідовно розширювати кодогенерацію потрібних модулів.

## Рішення: Кісточка збирає нашу систему

Кісточка - **строга, явно обмежена підмножина Free Pascal**. Увесь компілятор і цільові модулі системи пишуться в чистому `{$mode fpc}` без `{$modeswitch ...}`. Передачу параметрів за посиланням задає `var`; результат функції присвоюється через її власне ім'я. Неявний `Result`, модифікатор параметра `out` і розширені записи не вмикаються перемикачами. Це не нова Pascal-подібна мова й не заміна Free Pascal. FPC є еталоном сумісності для кожної підтриманої конструкції; підтримка не виводиться з того, що синтаксис "схожий на Pascal".
**зібрати ядро, Вишню й bazar**, а не компілятор FPC. FPC написаний на класах,
яких у підмножині свідомо нема. Коли систему збиратиме Кісточка, FPC стане
звіркою, а не обов'язковою довірою.

Порядок кроків (кожен окремим PR, з тим самим прикладом під FPC):

1. [x] ELF64 напряму: `var LongInt`, присвоєння, `if`, `while`, `Halt`, цілі вирази.
2. [x] Процедури й функції з параметрами та локальними змінними.
3. [x] Решта цілих типів, `Boolean`, `Char`, константи, `for`, `repeat`, `case`.
4. [x] Масиви, записи, вказівники.
5. [x] Модулі (`unit`, `uses`).
6. [x] Вбудований асемблер і ціль PE/UEFI: перше зібране Кісточкою ядро (`compat/uefi/k0_hello.pas`: `kistochka -Tuefi -o BOOTX64.EFI`, завантажується в QEMU з OVMF і пише в порт `$E9`; `tests/uefi.sh`, `tests/asm_forms.sh`).
7. [ ] Повне прийняття всіх файлів `kernel/src`: локальна перевірка розбирає 38/39 і генерує
   20/39 модулів. Parse-блокери — `wsm.entry.pas` через відсутній згенерований
   `bootloader_config.inc` і `wsm.power_x86_64.pas` на рядку 19; точні codegen-блокери
   друкує `kistochka-kernel-report`. `cdecl` уже кодогенерується для перевірених System V
   підписів: до шести параметрів у регістрах (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`), scalar
   result і підтримані `var`; це охоплює тіла процедур та callback-поля записів
   (`kernel_cdecl`, `kernel_cdecl_simple`, `kernel_proctype_field_call`). Record за значенням,
   record-result, open arrays і вкладені cdecl-підпрограми залишаються відмовами;
   `stdcall`/`export` ще не підтримані; семантику `inline` окремо не підтверджено.
   Вкладена підпрограма дістає параметр обвідної через статичну ланку - і за
   значенням, і `var` (у рамці обвідної тоді лежить вказівник на місце
   викликача); передати такий параметр далі як `var`-аргумент теж можна
   (`kernel_nested_outer_varparam`). Саме це знімало відмову на
   `kernel/src/wsm.gop_surface.pas` і разом із нею на шести модулях, що його тягнуть.
   Для Linux ELF перевірено глобальний alias для cdecl і підтриманого asm-body;
   це не поширюється на UEFI-ціль або звичайний default ABI (`refuse_public_name_default_abi`;
   синтаксис модифікаторів описаний у
   [Free Pascal Reference Guide 3.2.2, §14.9](https://downloads.freepascal.org/fpc/docs-pdf/ref.pdf)).
   Інші прогалини: типи-підпрограми поза перевіреною підмножиною, параметри `var X` без типу,
   `public` без `name`, `export name '...'`, `[public, alias: '..']` і частина асемблерних форм; backend
   відмовляє замість генерувати неперевірений код. Відкриті масиви `array of T`
   у параметрі вже кодогенеруються: вказівник на елемент плюс прихована довжина, `List[I]` і
   `High(List)` (`kernel_open_array`). `string[N]` підтримує лише bounded ShortString-підмножину;
   без директиви H+ і саме ім'я `string` - це `ShortString[255]` (`kernel_string_type`);
   керовані `string` (режим H+)/`AnsiString`/`UnicodeString` і далі лише розбираються. Сталі-рядки
   `const M: ShortString = '...'`, `const B: string[4] = '...'` і `const M = '...'` без типу
   кодогенеруються (`kernel_shortstring_const`): це звичайна глобальна змінна `ShortString`
   лише для читання, тож `Length`, `M[i]`, `WriteLn` і передача в `const ShortString`
   працюють без окремих гілок. Стала з одного знака (`const L = 'A'`) лишається `Char` -
   так FPC приймає її в `Ord` і в присвоєнні `Char`. У позиції аргументу `const ShortString`
   та сама односимвольна стала стає рядком довжини 1 (`kernel_shortstring_char_literal_arg`):
   `Length` дає 1, `S[1]` - сам знак, а `#65` і `#$41` дають ту саму сталу, що й `'A'`.
   `+` над рядковими значеннями кодогенерується (`kernel_shortstring_concat`,
   `kernel_bounded_shortstring_concat`): операнд - змінна, параметр, літерал, результат
   виклику або така сама конкатенація; результат - новий блок `ShortString[255]` в арені
   підпрограми, довжина обрізається до 255, а присвоєння - до місткості призначення, як у FPC
   (200 + 100 знаків дають 255, 255 знаків у `string[10]` дають 10). Свідомі відмови:
   конкатенація як аргумент `const ShortString` і `Length(S + T)`. Керовані рядки-змінні, `Format`,
   `TStringList` і пошук у теці й далі не підтримані. Також розбираються
   `external name`, `T = type Byte`, типізовані константи,
   `(Base+Off)^`, `@PHw(X)^.Поле`, директиви `{$IFDEF CPUX86_64}`/`{$IFDEF UNIX}` та
   `{$I-}`/`{$I+}`, але їхня синтаксична підтримка не означає codegen-підтримки. В асемблері
   лишаються непідтримані форми; див. `refuse_*`. Далі: `{$I}` із згенерованим файлом.
8. [ ] Генерація коду для `kernel/src` (крок за кроком, кожне нове звіряється з FPC): цілі приведення `LongWord(X)` і сталі `LongWord($..)`, типізовані
   скалярні `const`, `AnsiChar`/`SizeInt`/`PtrUInt`, `PByte`/`PWord`/`PLongWord`/`PQWord`/`PLongInt`/`PInt64`,
   індексація `P[i]` і `Inc/Dec(P[, N])` для вказівників (крок за розміром цілі). Фікстури `kernel_constructs`,
   `kernel_casts`.
   **Асемблерні підпрограми:** `assembler; nostackframe` із параметрами (до шести скалярів і вказівників
   за значенням): виклик за System V (rdi, rsi, rdx, rcx, r8, r9; результат у rax, звужений до типу),
   фікстура `asm_abi`. Інструкції: `add/or/and/sub/xor/cmp` (reg,reg і reg,число зі знаком), `test`,
   `inc/dec/not/neg`, `push/pop`, `pushfq/popfq`, `movzx`, `jcc` на `@мітки`, `lea reg, [Змінна]` і
   `[rip + Підпрограма]`, `lidt/lgdt [reg]`, `call`/`jmp Підпрограма`; байти звірено з `objdump` (206 байтів
   у `asm_forms`).
   **Керуючі регістри:** `mov cr0/cr2/cr3/cr4, r64` (0F 22 /r) поряд із читанням `mov r64, crN` (0F 20 /r); джерело — лише 64-бітний регістр, як вимагає FPC. Фікстура `kernel_asm_control_write` (підпрограми з `cr*` не викликаються: з кільця 3 це #GP), 17 нових байтів `asm_forms` звірено з `objdump` (357 разом).
   **push/pop r15:** `push r15` і `pop r15` (41 57 / 41 5F) дозволені: генератор r15 лише читає (база глобальних), тож зберегти його навколо свого коду безпечно, а писати в нього (`mov r15, ...`) і далі заборонено; фікстура `kernel_asm_push_r15`, 4 нових байти `asm_forms` звірено з `objdump` (361 разом).
   **Запис у r15 і справжній rip:** у суцільному asm-тілі `mov r15, qword ptr [reg + зсув]` (8B /r) і `mov r15, imm` (B8+r) дозволені: генератор довкола такого тіла нічого не пише, крім `ret`, тож asm сам зберігає й повертає r15 (`push r15` / `pop r15`). Разом із тим `[rip + Змінна]` на Linux кодується справжньою rip-відносною адресою (mod 00, rm 101, disp32 = адреса .bss мінус кінець інструкції, поле дописується після заголовка, як `GlobalBaseFix`), а не `[r15 + зсув]`: поки r15 відданий під регістр гостя, `[r15 + зсув]` вів би в нікуди. У UEFI-цілі глобальні лежать у рамці на стеку, тож там `[rip + Змінна]` лишається r15-адресою і `asm_forms` (361 байт) не змінився. У звичайній підпрограмі й у вбудованому asm усередині неї запис у r15 (як і в rbp/rsp) і далі відмовлено - фікстури `refuse_asm_r15_frame`, `refuse_asm_frame_register`; дозвіл - фікстура `kernel_asm_r15_write`, дзеркало `wsm.vmx.pas` RunGuest/GuestCode.
   **Пам'ять в асемблері:** `[reg]`, `[reg+зсув]`, `[reg+reg*k+зсув]` (SIB; rsp/r12 і rbp/r13 враховано),
   `[rip+Змінна]` (на Linux - справжня rip-відносна адреса, в UEFI - r15/rbp-адреса), розміри `byte/word/dword/qword ptr`. Для `mov`
   (reg<->пам'ять, пам'ять<-число), `add/or/and/sub/xor/cmp`, `inc/dec/not/neg`, `lea`, `movzx`, `lidt/lgdt`;
   фікстура `asm_memory`, 82 нових байти `asm_forms` звірено з `objdump` (288 разом).
   **Рядки (`PAnsiChar`):** літерали `'ab'`, `'it''s'`, `'x'#9'y'`, `#10` стають байтами з кінцевим нулем у пулі
   в кінці образу; звернення - `lea rax,[rip+пул]` (код лишається незалежним від адреси, ELF і UEFI).
   Літерал передається в `PAnsiChar`-параметр, присвоюється `PAnsiChar`-змінній і результату функції; символьна
   стала (`Say(#10)`) там, де чекають `PAnsiChar`, - рядок з одного знака. Конкатенація частин
   (`'ab' + #10 + 'cd'`, зокрема у сталій `const M: PChar = ...`) збирається пулом як один рядок, а не
   цілою арифметикою. Фікстури `kernel_strings` і `kernel_string_concat`. Керовані
   `string`/`AnsiString` (лічильник посилань, купа) поки не підтримані: ядро вживає їх лише в кількох модулях.
   **Зсуви:** `shl`/`shr` зі змінною довжиною (`V shr (I * 4)`, лічильник у `cl`), для `Byte`/`Word` (розширення
   до 32 біт, як у FPC: `(B shr 4) * 10`) і для сталих без типу (`$F0F0F0F0 shr N`). Знакові вузькі типи
   (`ShortInt`, `SmallInt`) відмовлені. Лівим операндом може бути й результат побітового `and`/`or`/`xor`
   (`(Bus and $FF) shl 16` у `wsm.pci`): власного типу в такої дії немає, тож розрядність і знаковість
   беруться з класу виразу, а вузькі типи розширюються до 32 біт, як `Byte` і `Word`.
   Фікстури `kernel_shifts` і `kernel_shift_after_and`; `wsm.serial` і `wsm.rtc` проходять цей крок.
   **Глобальні, `var`, `Pointer`:** `GHead: LongInt = 0` (скалярні й вказівникові; значення рахує шматок коду, який
   викликається на старті перед головною програмою), `var`-параметри, `Pointer` без типу (сумісний з
   будь-яким вказівником, не розіменовується), приведення `PQ(X)`/`Pointer(X)`/`PByte(X)` з вказівника чи цілого,
   `export name '...'` на глобальній змінній (мітка ігнорується: власний образ не лінкується). Фікстури
   `kernel_globals`, `kernel_pointers`; `wsm.rtc` проходить кодогенерацію.
   **Самозбірка, крок 1:** вкладені `{ ... {$IFDEF} ... }` у коментарях (як у FPC), перевірка належності
   `X in [a, b, lo..hi]` зі сталими елементами (лексема `in`, вузол-набір з діапазонами, порівняння без таблиць;
   `in` лишається мнемонікою асемблера). Фікстура `kernel_inset`. Перелічення як типи вже підтримані; серед мовних стін самозбірки лишаються керовані масиви рядків (`const X: array of string = (...)`).
   **Самозбірка, `try ... finally`:** `try <оператори> finally <оператори> end` розбирається й кодується.
   Винятків у підмножині немає, тож блок "нарешті" - це звичайна послідовність після тіла; `except` і
   `raise` лишаються забороненими лексемами, тому `try ... except` відхиляється на своєму токені.
   `exit` усередині `try`-тіла виконує блоки "нарешті" зсередини назовні, як FPC, перш ніж
   повернутися; значення `exit(v)` записується в результат до "нарешті", тож його зміна там теж діє
   (`kernel_exit_try_finally`). Процедурне поле через вказівник `C^.Field(...)` у позиції оператора
   теж кодується (`kernel_pointer_field_proc_call`) - на цьому стояли `wsm_pci_mech1.pas` і
   `wsm_pci_x86_64.pas`. Фікстура `kernel_try_finally` звіряє код виходу 30 з FPC. Саме через цю конструкцію
   `kistochka_kernel_report.pas` раніше не розбирався.
   **Самозбірка, `ShortString`:** тип має розкладку FPC - 256 байтів, `[0]` довжина,
   `[1..255]` байти, - і власну ознаку в дескрипторі, хоч і лежить як масив `Char`.
   Працюють оголошення змінної, параметра й результату функції (результат повертається
   прихованим вказівником, як запис), присвоєння літерала, `S := T` цілим копіюванням,
   `S[K]` і `Length(S)`. Фікстура `kernel_shortstring` звіряє код виходу 20 з FPC.
   Обмежений тип `string[N]` має точний розмір `N+1` і обрізає присвоєння до `N` байтів;
   для нього також перевірено `Length`, індексацію, `Copy` у bounded destination та const-
   аргумент літерала (`kernel_bounded_shortstring`). Різні межі залишаються різними типами.
   Ця підтримка зняла ShortString-блокер: повна перевірка підтверджує збірку
   `kistochka.lpr` і Stage 1 → Stage 2. Читання файлів драйвер робить через власні
   `open/read/close` системні виклики без файлового RTL; нетипізований `File` тут не використовується.
   **Самозбірка, порівняння рядків:** `=`, `<>`, `<`, `<=`, `>`, `>=` над `ShortString`
   і рядковим літералом (зокрема односимвольним) дають `Boolean`. Порівняння йде
   побайтово: спершу спільний префікс беззнаково, і лише якщо він збігся - за довжиною,
   тож `'ab' < 'abc'`, а `'ab' = 'ab'` не залежить від того, де лежать байти. Доти
   `S = T` відмовляв `ceTypeMismatch`: літерал у пулі - це адреса `PChar`, змінна -
   адреса блока `ShortString`, і `=` порівнював би вказівники. Фікстура
   `kernel_shortstring_compare` звіряє змінну проти змінної, змінну проти літерала,
   літерал проти літерала, `string[4]`, параметр `const ShortString` і глобальну змінну.
   Межа: обабіч має бути місце - змінна, параметр або літерал; вираз із рядковим
   результатом (виклик, `Copy`) у порівнянні `ShortString` відмовляє, бо для нього
   потрібен буфер. Для `AnsiString` це вже не так - див. `Copy` у розділі про довгі рядки.
   **Самозбірка, `Default(TRecord)`:** присвоєння нульового значення дозволене лише для
   точного того самого record-типу; codegen очищає рівно `Size` байтів. Вкладений запис
   і поля перевіряє `kernel_default_record`; несумісні record-типи відхиляються
   (`refuse_codegen_default_record_mismatch`). Це не підтримує `Default` як довільний вираз.
   **Самозбірка, `Write` і `WriteLn`:** вбудовані процедури пишуть у stdout сисколом
   `write(1, ...)` з власної кодогенерації - RTL не лінкується. Аргументи друкуються по черзі,
   як у FPC: рядковий літерал - своїми байтами (довжина відома з пулу), `ShortString` -
   довжиною з байта `[0]` і байтами за нею, ціле - десятковим зі знаком (буфер на стеку,
   ділення на 10), `Char` - одним байтом, `PChar` - байтами до першого `#0` (довжина
   рахується з самого рядка, а не з літерала, тож працює й для покажчика зі змінної);
   `WriteLn` дописує `#10`. Фікстури `kernel_write_stdout` і `kernel_writeln_pchar`
   звіряють і код виходу, і сам вивід байт у байт (`tests/codegen.sh` тепер порівнює
   stdout усіх фікстур). Цей вивід входить у перевірений self-build драйвера.
   **`Boolean` у `Write`/`WriteLn`:** друкується `TRUE` або `FALSE`, як FPC, а не `1`/`0`.
   Працюють змінна, літерал `True`/`False`, порівняння й результат функції; обидві сталі
   лежать у пулі рядків, а вибір - один `test al, al` і два переходи. Фікстура
   `kernel_writeln_boolean`. Доти змінна друкувалася як `1`/`0`, а вираз і результат
   функції відмовляли `ceUnsupported`. Межі: `Real` відмовляє, у UEFI-цілі `Write` теж
   відмовляє.
   **Старший біт беззнакового:** `QWord` понад 2^63 більше не відмова. Стала
   `QWord(1) shl 63` згортається в QWord, `QWord($8000000000000000) shr 63` дає 1 (зсув
   логічний, а не знаковий), а `WriteLn` друкує `18446744073709551615`, не `-1` - десятковий
   вивід беззнакових більше не вважає їх знаковими. Нетипізоване `1 shl 63` FPC рахує в
   `Int64` і друкує як `-9223372036854775808`; Кісточка робить так само - біти ті самі, клас не
   підмінюємо. Фікстура `kernel_unsigned_top_bit`; саме на цьому стояв `wsm.paging.pas`
   (маски сторінок), і тепер він кодогенерується.
   **Множини:** `set of T` як тип розбирається, `[a, b]`, `[lo..hi]` і `[]` праворуч від `:=` кодогенератор
   будує сталою маскою `LongWord` (32 елементи), `S := T` копіює маску, а `X in S` перевіряє біт
   маски (ліворуч - ціле, праворуч - і літерал, і множина-змінна; `X` поза 0..31 дає "ні",
   а не загорнутий зсув). Фікстури `kernel_set_value` і `kernel_set_in` звіряють код виходу з FPC.
   Множина має власний дескриптор (`dkSet`), тому `S := LongWord` і `LongWord := S` більше не
   компілюються: це різні типи.
   `+` - об'єднання, `*` - перетин, `-` - різниця: побітові `or`/`and`/`and not` над маскою,
   як у FPC. Обидва операнди set-операцій мають бути множинами; різні типізовані множини
   та змішування множини зі скаляром у set-операції чи порівнянні відхиляються
   (`refuse_codegen_set_scalar_operand`,
   `refuse_codegen_set_scalar_comparison`). Фікстури звіряються з FPC.
   Лишаються межами: `Include`/`Exclude`, множини зі скалярною основою (`Byte`,
   `Char` тощо) - вони відхиляються, бо backend має лише одну 32-бітову маску, - і
   `kA in [kA, kC]` зі сталими-переліками (літерал із перелікових імен відмовляє).
   Межу `set of Byte`/`set of Char` звіряє `refuse_set_byte_layout` проти FPC.
   `New` та виділення пам'яті належать окремій смузі власного RTL (#2203).
   **Масив, індексований переліком:** `array[TEnum] of T` - межі виміру беруться з оголошення
   переліку (`0..High(TEnum)`), а не з тексту; індекс - значення того ж переліку. Інші типи-індекси
   (`Byte`, `Boolean`, `Char`, піддіапазони) лишаються відмовою backend. Фікстура `kernel_enum_index`
   дає код виходу 28, як FPC.
   **`forward;`:** заголовок підпрограми зараз, тіло далі в тому ж модулі; виклики до тіла записуються як
   виправлення й закриваються, коли тіло з'явилось (взаємна рекурсія); forward без тіла - відмова
   (`refuse_forward_unresolved`). Фікстура `kernel_forward`.
   **Заголовок у `interface`, тіло нижче:** прохід заголовків реєструє всі підпрограми модуля до
   генерації тіл, тож виклик із тіла, що стоїть вище за тіло викликаного, знаходить адресу -
   без `forward;`. Заголовок без тіла вважається такою самою обіцянкою, як `forward`, і виклик до
   нього без тіла лишається відмовою (`refuse_forward_unresolved`). Справжній дубль імені -
   `ceDuplicateName` (`refuse_duplicate_routine`). Фікстури `kernel_call_below` (код виходу 40)
   і модуль `kmod_call_below`; це знімає відмову codegen для `wsm.cpu`. Вкладені підпрограми,
   оголошені нижче за місцем виклику, лишаються відмовою: таблиця `Routines` модульна.
   **Рівень підпрограми відомий до її тіла:** запис у таблиці `Routines` бере `Level` і
   `ParentRoutine` тоді, коли слот народжується (прохід заголовків), а не коли з'явиться тіло.
   Інакше виклик `forward`-підпрограми з тіла, що стоїть вище, читав рівень запису, який лишив
   попередній скомпільований модуль, і йшов у гілку статичної ланки - `ceUnsupported` там, де
   FPC приймає. Фікстура `kernel_forward_above`; повторний прогін в одному процесі (звіт
   компілює файли поспіль) стереже `tests/report_repeat.sh`.
   **Захоплення змінних вкладеної підпрограми (статична ланка, #2386):** вкладена
   підпрограма читає й змінює локальні змінні та параметри за значенням обвідної
   підпрограми; підтримані сусідні виклики й два рівні вкладеності. Позитивні
   фікстури: `kernel_nested_capture` (локальні змінні, сусідній виклик і два рівні),
   `kernel_nested_capture_value_param` (окремо параметр за значенням) та
   `kernel_nested_capture_result_slot` (результат-запис і збереження кадру `Caller`).
   **Результат-запис як аргумент.** Запис, народжений викликом, можна передати в
   `const TRecord`-параметр: виклик кладе його в тимчасовий блок арени викликача, і
   далі йде адреса блока - та сама форма, що для `const ShortString`. Працює й
   вкладений виклик (`Shifted(Origin(), 2, 3)`). `var`-параметр лишається відмовою:
   там потрібне місце, яке можна змінити, а не тимчасовий блок; FPC відмовляє так
   само (`refuse_var_record_result`). Позитивна фікстура -
   `kernel_record_result_argument`; саме ця форма потрібна була
   `kernel/src/wsm.crash_screen.pas` для `ColorOf(...)` у `WsmGopSurfaceFillRect`.
   Непідтримані найближчі `var`/`out` і посилальні `const`-параметри дають
   контрольовану відмову, а не пошук однойменного значення в старшій області
   (`refuse_nested_capture_var_shadow`, `refuse_nested_capture_out_shadow`,
   `refuse_nested_capture_const_record_shadow`). Локальні `const`-сталі теж
   поки не захоплюються (`refuse_nested_capture_const_local`). Глибина статичної
   ланки обмежена вісьмома рівнями (`ceTooLarge`,
   `refuse_nested_capture_depth`).
   **`Модуль.Ім'я` для глобальної змінної:** глобальну змінну чи сталу можна назвати
   разом із її модулем - і ззовні, і з самого модуля (`kistochka_codegen.Target := Target`
   у самозборі). Беруться лише глобальні змінні видимого модуля: поле запису й виклик
   `Модуль.Підпрограма(...)` лишаються окремими гілками. Фікстури `kernel_qualified_global`
   і модуль `kmod_qualified` звіряють код виходу з FPC.
   Разом із цим виправлено адресу тіла: вкладені підпрограми емітуються раніше за пролог
   батька, тож `Position` тепер ставиться перед прологом - інакше виклик батька стрибав
   у першу вкладену (стара фікстура `kernel_nested_routine` цього не ловила: там обидві
   повертали те саме).
   **Кодування джерела:** tracked Pascal-файли зберігаються в UTF-8, але лексер і
   генератор Кісточки трактують вміст літерала як байти й не декодують його.
   UTF-8 текстовий літерал дає UTF-8 байти; явне перетворення KOI8-U <-> UTF-8
   належить адаптерам (#2507), а не лексеру. Фікстура `kernel_koi8u_literal`
   лишається UTF-8 файлом, але задає legacy KOI8-U payload через `#$xx` escapes;
   `Ord()` перевіряє байти, а FPC та Кісточка мають однаковий код виходу.
   **Типізовані сталі масиви:** `const C: array[a..b] of T = (e1, ...)` - глобальні та локальні константи у
   статичному сховищі; підтримано цілі типи, `Char`, `ShortString`, `AnsiString`, а для `PChar` - символьні й рядкові літерали. Стартовий фрагмент заповнює
   сховище до головної програми. Кількість елементів має точно збігатися з діапазоном, а кожен елемент
   мусить бути сталим виразом: змінні та виклики підпрограм відхиляються до генерації коду.
   **Типізована стала-рядок:** `const C: string = '...'` у режимі H+ (AnsiString) і
   `const M: ShortString = '...'` - у статичному сховищі лежить вказівник, а байти з
   заголовком довжини - у пулі; елемент `AnsiString` у сталій-масиві - так само
   вісім байтів-вказівник на свій блок у пулі. Елементом мусить бути літерал.
   Межа кроку: елемент такої сталої ще не годиться як операнд порівняння чи
   конкатенації (`Masks[1] = ''`) - там потрібна копія в змінну.
   Фікстура `kernel_constarray_ansistring` дає код виходу 20, як FPC.
   Фікстура `kernel_constarray` дає код виходу 40, як FPC; `refuse_constarray_count`,
   `refuse_constarray_runtime`, `refuse_constarray_range` і `refuse_constarray_write`
   перевіряють несталі вирази, вихід за межу типу та незмінність масиву.
   **Процедурні типи (#2193):** `type T = function(..): R;` / `procedure(..)` - вказівник із сигнатурою,
   `@Підпрограма`, `nil`, `Assigned`, параметр і змінна такого типу та виклик через змінну або поле запису.
   Основа поля - будь-який десигнатор, не лише голе ім'я: `P^.F(...)` і
   `C^.WritePort32(...)` (фікстура `kernel_proctype_field_deref`) - так ядро кличе
   колбеки запису; раніше основа мусила бути `akIdentifier`, і виклик падав
   `ceUnknownName`. Стіна `wsm_pci_mech1.pas` зсунулася з рядка 108 на 113.
   Для перевірених `cdecl`-підписів працює System V ABI (до шести регістрових параметрів, scalar result;
   open arrays і вкладені cdecl-підпрограми відхиляються). Позитивні fixtures `kernel_proctypes`,
   `kernel_assigned_proctype` перевіряють callback-поле й `out`-аргумент; `refuse_proctype_asm` лишає
   `@` asm-підпрограм fail-closed. Масиви процедурних типів, `stdcall` і `export` поки не підтримуються.
   **`cdecl` + `assembler; nostackframe` з параметром:** адреса асемблерної routine доходить
   до процедурної змінної, якщо конвенція названа явно. `function CmosRead(Reg: Byte): Byte;
   cdecl; assembler; nostackframe` приймається: аргументи приходять у регістрах System V
   (перший - `dil`), прологу й рамки немає, тож слоти рамки на `cdecl`-параметри асемблерної
   routine більше не рахуються - саме на них відмовляла межа `FrameSlots > Ord(IsFunction)`.
   Імені параметра в такому тілі немає: там регістри, і локальна змінна не заводиться, щоб
   невідоме ім'я падало, а не читало `[rbp+0]`. `@` asm-routine БЕЗ `cdecl` лишається
   відмовою (`refuse_proctype_asm`): виклик через покажчик поклав би аргументи в стек, а тіло
   читає регістри. Фікстура `kernel_asm_cdecl_address` бере адресу такої routine, кладе її в
   змінну й у параметр процедурного типу і звіряє з FPC і stdout, і код виходу. На цьому
   стояв `kernel/src/wsm.rtc.pas` (`WsmRtcReadWithReader(@CmosRead, ...)`): codegen корпусу
   ядра 19/39 -> 20/39.
   **`const`-запис у процедурному типі:** `const`-параметр запису або масиву в підписі
   `function(..)` - це посилання, як `var`, а не копія: так само, як у власній рутині, і так
   само, як передає FPC. Раніше такий підпис відхилявся `ceUnsupported`, хоч рутина з тим
   самим `const`-записом уже приймалася - розходження всередині одного правила. Фікстура
   `kernel_proctype_const_record` (форма `TPCIPortRead32` із `kernel/wsm_virtio_pci.pas`);
   знімає відмову codegen на рядку 33 цього модуля.
   **Виклик процедурної змінної з поля запису в позиції оператора:** `P.Fence(9);` і
   `D.Platform.Fence(D.Platform.Context);` - саме так викликає `kernel/wsm_virtio_blk.pas:138`.
   У виразі парсер дає `akFieldExpression`, а в позиції оператора - імена підряд
   (`D`, `Platform`, `Fence`), і `Call` бачив після `D` крапку й відмовляв. Тепер ланцюжок
   проходить той самий `StepField`, що й у `Designator`; приймається лише основа-запис, тож
   `P.A` (поле після виклику) лишається відмовою (`refuse_call_selector`). Фікстура
   `kernel_proctype_field_call_stmt`. У корпусі ядра `ceUnsupported` 10 -> 8: `wsm.kernel_komora.pas`
   і `wsm.kernel_virtio.pas` пройшли далі й упираються вже не в генератор, а в одиниці поза
   пошуком звіту (`wsm_sha256`, `wsm_komora_*`).
   `Default(TRecord)` занулює лише record того самого точного типу (`kernel_default_record`), а різні
   типи відхиляються (`refuse_codegen_default_record_mismatch`). Далі: поля `Pointer` у записах і
   `^TBlock` уперед, `{$I}` з генерованим файлом.

   **`string` у режимі коротких рядків:** без директиви H+ ім'я `string` означає те саме, що
   `ShortString[255]`: 256 байтів, `[0]` - довжина, `[1..255]` - байти. Працюють оголошення
   змінної, поля, параметра й результату функції, присвоєння літерала, `S[K]`, `Length`,
   `SizeOf`, `Copy` і передача в `const`-параметр. Фікстура `kernel_string_type` звіряє з FPC
   і код виходу, і сам stdout. У модулі з H+ те саме ім'я означає `AnsiString`; директиву шукає
   скан тексту повз коментарі й рядкові літерали, тому згадка H+ у коментарі режим не міняє.

   **`AnsiString` (режим довгих рядків):** незмінний рядок зі сталої. Літерал лягає в пул
   тією самою розкладкою, що в FPC: 24 байти заголовка (кодова сторінка, розмір елемента,
   лічильник посилань -1, довжина), далі байти й нуль. Підтримано змінну, параметр, результат
   функції й сталу; присвоєння літерала та іншого `AnsiString`; `Length` (для nil - 0, як у
   FPC), `Write`/`WriteLn`, читання `S[i]` з одиниці, порівняння `=`, `<>`, `<`, `>`, `<=`,
   `>=`. Фікстура `kernel_ansistring_literal` звіряє з FPC і stdout, і код виходу.
   **Елемент масиву:** `A[K]` у `array[..] of string` читається, присвоюється
   (літералом і зі змінної) і `Length(A[K])` бере довжину з заголовка за
   вказівником - сталий і змінний індекс, порожній рядок і nil дають 0, як у
   FPC. Фікстура `kernel_ansi_array_length`. Саме цю форму вживає
   `kistochka_kernel_report.pas`: `Length(DepSources[Count])`, де
   `DepSources: array[0..N-1] of AnsiString`. До цього кроку `Length` над
   елементом масиву відмовляв `ceUnsupported`: гілка `akIndexExpression`
   приймала лише `ShortString`.
   **Конкатенація** тепер теж у підмножині (`objfpc_ansistring_concat`): `S + T`, `S + 'x'`,
   `'x' + S`, `S + C`, `C + S`, три доданки, `S := C` і `Length` від конкатенації чи
   результату виклику. Результат - блок із тимчасової арени підпрограми з тим самим
   заголовком, лічильник посилань -1 (статичний, не звільняється), тож арена належить
   рамці й рекурсія отримує власний блок. Межа: дані вкладаються у 232 байти, довше
   обрізається, як ShortString до 255. Це знімало стіну `kernel/wsm_block_info.pas`
   (`Hex2`, `DecByte`, `Bdf`) - модуль, який тримав `kernel_ahci`, `kernel_nvme`,
   `kernel_virtio`. Решта меж - окремі відмови, не тиха підміна:
   `S[i] := 'x'` тепер із copy-on-write (фікстура `kernel_ansistring_index_write`):
   якщо лічильник посилань блока не 1 (стала пулу), рядок копіюється в купу
   SetLength, і нова стала не псується. **`SetLength(S, N)`** тепер
   у підмножині (`kernel_ansistring_setlength`): новий блок береться з bump-купи в
   `.bss` (64 МБ, у файлі `.bss` нічого не займає), заголовок той самий, що у сталої
   з пулу, старі байти копіюються до `min(стара, нова)`, від'ємна довжина дає
   порожній рядок, як у FPC. Старий блок не звільняється: його могла тримати інша
   змінна. Працює для змінної, елемента масиву й `Result`; переповнення купи -
   явний вихід із кодом 1, а не тихо обрізаний рядок.
   **`Copy(S, Index, Count)`** теж у підмножині (`kernel_ansistring_copy`): FPC дає
   новий рядок, тож результат - блок із тимчасової арени з тим самим заголовком, що в
   конкатенації, і вживати його можна будь-де у виразі, зокрема в порівнянні й у
   `Length`. Index < 1 зводиться до 1, Index за кінцем і Count <= 0 дають порожній
   рядок, Count обрізається до кінця рядка; двоаргументна форма `Copy(S, Index)`
   копіює все до кінця. Межа та сама, що в конкатенації: 231 байт даних, довше
   обрізається. Для `ShortString` `Copy` лишається на шляху призначення (`X := Copy(...)`).
   Саме цей виклик тримав `kistochka_kernel_report.pas`: `Copy(Text, StartPos,
   EndPos - StartPos)` у `ReadSource`.
   Це знімало відмову на `{$H+}`-модулях `kistochka_koi8u_literals.pas` і
   `kistochka_kernel_report.pas`, де наступною стіною був `uses SysUtils, Classes`.

   **`const AnsiString` в асемблерній підпрограмі й `PEventState`/`PRTLEvent` (31.12.2026, #2204).**
   Стіна `kernel/src/wsm.rtlboot.pas:53` (той самий рядок у `wsm_kernel.lpr`):
   заголовок `function NoBasicEvent(EventAttributes: Pointer; AManualReset,
   InitialState: Boolean; const Name: AnsiString): PEventState; assembler;
   nostackframe;` відмовляв `ceUnsupported`. Два різні місця однієї
   перевірки:
   - `PEventState` і `PRTLEvent` - вбудовані типи System FPC, вказівники на
     порожні непрозорі записи (`SizeOf(P) = 8`, `SizeOf(P^) = 0`; імені
     самого запису в FPC немає). Кісточка їх не знала, тож `ResolveType`
     відмовляв на типі результату. Тепер це один опис `OpaquePointerDesc`
     (вказівник на запис нульового розміру) у `TypeByName`,
     `IsKnownTypeName` і `CastPointerDesc` - останній потрібен для
     `PRTLEvent(PtrUInt(1))`, як `NoEvent` у wsm.rtlboot.pas. Фікстура
     `kernel_system_event_pointer` звіряє `SizeOf`, `nil`-порівняння й
     приведення з FPC.
   - `const S: AnsiString` в асемблерній підпрограмі - це вказівник на дані
     рядка в тому самому регістрі System V, як у FPC; перевірка параметрів
     асемблерної підпрограми знала лише `dkScalar`, `dkEnum`, `dkPointer`,
     тож `dkAnsiStr` (за значенням і `const`) відмовляв. Тепер `dkAnsiStr` у
     списку; виклик і так кладе аргумент у регістр System V
     (`EmitPopArgument`), тіло читає `[reg - 8]` як довжину. Фікстура
     `kernel_asm_const_ansistring` (заголовок із wsm.rtlboot.pas:53, довжина
     `const`-параметра, процедура з таким параметром).

   Звірка: обидві фікстури проходять `tests/codegen.sh` побайтно проти FPC
   3.2.2. Стіна `wsm.rtlboot.pas` переїхала з рядка 53 на рядок 84
   (`PUnicodeChar` у `KernelUnicodeToAnsi`); `wsm_kernel.lpr` - туди ж.
   Корпус ядра: parse 52/52, codegen 43/52 (лічильник не змінився - обидва
   файли ще мають далі PUnicodeChar, TSystemCodePage, TThreadManager).

   **`PUnicodeChar` і `TSystemCodePage` (01.01.2027, #2204).**
   Стіна `kernel/src/wsm.rtlboot.pas:84` (той самий рядок у `wsm_kernel.lpr`):
   заголовок `procedure KernelUnicodeToAnsi(Source: PUnicodeChar; var Dest:
   RawByteString; CodePage: TSystemCodePage; Len: SizeInt);` відмовляв
   `ceUnsupported` на `PUnicodeChar`. FPC тримає `UnicodeChar`/`WideChar`
   як 16-бітний беззнаковий символ, `PUnicodeChar`/`PWideChar` - вказівник
   на нього, `TSystemCodePage` - 16-бітне беззнакове (`High = 65535`).
   Кісточка тепер знає ці імена в `TypeByName` (усі три як `ttWord`),
   `NamedTypeDesc` і `CastPointerDesc` (вказівник на `ttWord`), а також в
   `IsKnownTypeName`. Фікстура `kernel_system_unicodechar` звіряє `SizeOf`,
   запис `P^`, `Ord` і приведення з FPC; межа - символьний літерал у
   `UnicodeChar` лишається відмовою (`refuse_unicodechar_char_literal`),
   у rtlboot його немає.
   Звірка: обидві фікстури проходять `tests/codegen.sh` побайтно проти FPC
   3.2.2. Стіна `wsm.rtlboot.pas` переїхала з рядка 84 на рядок 101
   (`UnicodeString` у `KernelAnsiToUnicode`); `wsm_kernel.lpr` - туди ж.
   Корпус ядра: parse 52/52, codegen 43/52 (лічильник не змінився - обидва
   файли ще мають далі `UnicodeString`, `TThreadManager`).

   **`UnicodeString` (02.01.2027, #2204).**
   Стіна `kernel/src/wsm.rtlboot.pas:101` (той самий рядок у `wsm_kernel.lpr`):
   заголовок `procedure KernelAnsiToUnicode(Source: PAnsiChar; CodePage:
   TSystemCodePage; var Dest: UnicodeString; Len: SizeInt);` відмовляв
   `ceUnsupported` на `UnicodeString` у параметрі. FPC для x86-64 тримає
   `UnicodeString` як вісім байтів - вказівник на 16-бітні дані із заголовком,
   але довжина в заголовку там у БАЙТАХ, тобто вдвічі більша за `Length`.
   Тому опис окремий (`dkUnicodeStr`), а не `dkAnsiStr`: інакше `Length` і
   `SetLength` пішли б AnsiString-шляхом і мовчки дали б неправильне число.
   Кісточка тепер знає ім'я в `ResolveType` і `IsKnownTypeName`, тримає його
   як вказівник (`ExprOfDesc`, `StoreType`, `AssignableDesc`, читання
   змінної-значення). Фікстура `kernel_unicodestring_type` звіряє `SizeOf`,
   `var`-параметр із `@D` та `Pointer(S)` із FPC; `SetLength`, `Length` і
   рядковий літерал лишаються відмовами
   (`refuse_unicodestring_setlength`, `refuse_unicodestring_length`,
   `refuse_unicodestring_literal`).
   Звірка: усі чотири фікстури проходять `tests/codegen.sh` побайтно проти FPC
   3.2.2. Стіна `wsm.rtlboot.pas` переїхала з рядка 101 на рядок 303
   (`TStandardCodePageEnum` у `Utf8CodePage`); `wsm_kernel.lpr` - туди ж.
   Корпус ядра: parse 52/52, codegen 43/52 (лічильник не змінився - обидва
   файли ще мають далі `UnicodeString` у тілі, `TUnicodeStringManager`,
   `TThreadManager`).

   **Приведення `AnsiString(P)` з `PChar`/`PAnsiChar` (26.12.2026, #2204):** копіює
   байти до першого нуля в блок тимчасової арени (той самий заголовок, що в
   конкатенації; 231 байт даних, довше обрізається), `nil` і порожній `PChar` дають
   порожній рядок. Результат - повноцінний `AnsiString`: працює в присвоєнні,
   `Length`, порівнянні й конкатенації. Фікстура `kernel_ansistring_pchar_cast`.
   Саме цю форму вживає `kernel/src/wsm.vmx.pas:1295` - `Step := AnsiString(FailStep)`.

   **`Insert`/`Delete` для `ShortString` і вбудовані через `System.` (27.12.2026, #2204):**
   наступні стіни після `Copy(ShortString, ...)` як виразу - `Insert` у
   `ui/src/vy_ctrl.pas:393` (`Insert(T, C.Text, C.Caret + 1)`, поле
   `string[127]`, `T: string`), `Delete` у `:406` (`Delete(C.Text, P,
   C.Caret - P + 1)`) і `System.Copy` у `ui/src/vy_fm_fs.pas:345`
   (`System.Copy(Dst, 1, Length(Src) + 1) = Src + '/'`). Тепер:
   `Insert(T, S, Index)` пише прямо в `ShortString`-призначення (індекс < 1
   зводиться до 1, за кінцем - дописує, довжина обрізається до місткості;
   `T` буває `ShortString`-значенням, символом або `AnsiString`, останній
   перетворюється в тимчасовий блок `ShortString[255]`); `Delete(S, Index,
   Count)` для `ShortString` - `Index < 1`, `Index > Length(S)` чи `Count <= 0`
   нічого не роблять (як FPC 3.2.2), `Count` обрізається до лишку; вбудовані
   читаються й через `System.` (`BuiltinNameIs`, `SystemNameNode`, у
   `Intrinsic` ім'я - `NameNode`). Заразом `Copy(ShortString, ...)` тепер
   бере участь у порівнянні (`IsStringOperand`, `EmitStringOperand`), чого
   не було: `Copy(S, 2, 2) <> 'bc'` відмовляв `ceTypeMismatch`. Фікстури
   `kernel_shortstring_insert`, `kernel_shortstring_delete`,
   `kernel_shortstring_copy_expr`, `kernel_system_qualified`. Корпус ядра:
   parse 52/52, codegen 43/52. Стіна п'яти модулів тепер
   `ui/src/vy_galaxy.pas:64` - `uses Math` (дійсні числа й `Double`), а
   `vy_drop.pas:25` і `vy_fm_name.pas:147` - `ceTooLarge`.

   **Точний знімок kernel corpus з CI, 27.12.2026 16:21 UTC (`main`):** parse 52/52,
   codegen 43/52; дев'ять `NOT_YET` не є помилками розбору:
   - `wsm.boot_desktop`, `wsm.desktop`, `wsm.kernel_input`, `wsm.scene_bridge` -
     спільний ланцюг `vy_galaxy.pas:64` (`Math`/`Double`; далі `BaseUnix`, `ctypes`, `Sockets`);
   - `wsm.entry` - `ceTooLarge` у `vy_fm_name.pas:147` (замкнений набір залежностей також містить `Math`, `ctypes`);
   - `wsm.kernel_xhci`, `wsm.kernel_xhci_hid` - `ceTooLarge` у `vy_drop.pas:25` (у ланцюгу є `Math`, `BaseUnix`, для HID ще `ctypes`);
   - `wsm.rtlboot` і `wsm_kernel.lpr` - відсутній у дереві `heapmgr`.
   Отже, наступний крок - замкнути або прибрати зайві залежності цих модулів, а не
   додавати весь `Math`/host RTL у ядро компілятора.

   **`Abs` і односимвольний елемент сталої-масиву рядків (27.12.2026, #2204):**
   стіна `ui/src/vy_events.pas:357` - `(Abs(X - T.X) <= DblSlop)` у
   `ClickIsDouble` - давала `ceUnknownName` (звіт писав «немає в дереві:
   `Math`»), і через неї стояли п'ять модулів ядра: `wsm.boot_desktop`,
   `wsm.desktop`, `wsm.entry`, `wsm.kernel_input`, `wsm.scene_bridge`.
   `Abs` тепер вбудована (`Intrinsic`, як `Odd`): знаковий операнд -
   `mov rdx, rax` / `sar rdx, 63` / `xor rax, rdx` / `sub rax, rdx` плюс
   звуження-розширення до типу (`Abs(Low(LongInt))` = `Low(LongInt)`, як у
   FPC), беззнаковий - самі біти; `Char`/`Boolean`/покажчик - `ceTypeMismatch`
   (`refuse_abs_char`). Фікстура `kernel_abs` звіряє з FPC і код виходу, і
   stdout. Наступна стіна того самого ланцюга - `ui/src/vy_layout.pas:47`:
   `const UkPunctPlain: array[0..10] of string = ('-', '=', ...)`.
   Розкладка сталої-масиву рядків уже була (пул AnsiString), але
   `IsShortStringLiteralElement` приймав лише `akStringLiteral`, тож
   односимвольний `'-'` (`akCharacterLiteral`) валив увесь файл
   `ceTypeMismatch`. Тепер обидва види - рядок довжини 1, як у FPC.
   Фікстура `kernel_const_string_char_elem`. Обидві зміни разом зсунули стіну
   цих п'яти модулів до `ui/src/vy_ctrl.pas:214` - `Copy` обмеженого
   `ShortString` як аргумент виразу (`TextWidthUtf8(Copy(C.Text, ...))`),
   це вже окрема межа; корпус ядра лишається parse 52/52, codegen 43/52.
   Дорогою: `KISTOCHKA_MAX_MODULES` 32 -> 64 подвоїв пул арен звіту
   (`DepArenas`: 64 x 3 670 028 = 234 881 792 байти), і `MaxGlobals` 256 МБ
   перестав уміщати його разом із рештою глобальних - `kistochka_kernel_report.pas`
   падав `ceTooLarge`, тож `make kistochka-selftest` був червоний. Тепер
   `MaxGlobals` 512 МБ (усе ще `.bss`, у файлі образу цих байтів немає).

   **Елемент масиву `Char` як операнд конкатенації (24.12.2026, #2204).**
   `S := S + Buf[I]` над `array of Char`, `PChar[I]` і `AnsiString[I]` тепер
   у підмножині (`kernel_ansistring_char_concat`): `IsCharOperandNode` знав
   лише символьний літерал, `Chr(...)` і змінну-`Char`, а вузол
   `akIndexExpression` не питався зовсім, тож операнд не ставав ані
   символом, ані `AnsiString` - `ceTypeMismatch`. Тепер питається опис
   індексу: якщо це `dkScalar` зі `ScalarOf = ttChar`, вузол - значення
   `Char`, як і в FPC. Обхід через локальний `Char` більше не потрібен.

   **Символ-значення в конкатенації `ShortString` (24.12.2026, #2204).**
   У режимі `H-` FPC приймає `C + 'b'`, `S + C`, `C + C` і `S := C` для
   `ShortString`-цілі. Кісточка відмовляла `ceTypeMismatch`: рядковий шлях
   питав лише `IsStringOperandNode`, який символ не бачить. Тепер
   `IsStringOrCharValue` визнає й символ-значення (змінну, поле, елемент
   масиву, виклик, `Chr`), і конкатенація в `H-` бере його як рядок із
   одного знака (`kernel_shortstring_char_concat`). Це знімало стіну
   `kernel/src/wsm.kernel_hw.pas:239` (`WsmHwBdfName`: ланцюг
   `HexDigitChar(..) + ':' + ...`); наступна стіна там - `Exit('0')` у
   функції, що повертає `ShortString` (рядок 246).

   **Нетипізована стала-рядок у режимі `H+` (24.12.2026, #2204).**
   `const Greeting = 'hello'` у `{$H+}`-модулі FPC типує як `AnsiString`, а
   не `ShortString`, тож `S := Greeting`, порівняння й конкатенація з нею
   мають працювати (`kernel_const_string_ansistring`). Кісточка оголошувала
   таку сталу `ShortString`-ом завжди й відмовляла `ceTypeMismatch` на
   присвоєнні в `AnsiString`. Тепер у `H+` вона йде шляхом сталої-вказівника
   (`DeclareConstPointer` з `AnsiStringDesc`): блок із заголовком у пулі,
   у слоті - адреса даних. У режимі без `H+` стала лишається
   `ShortString`-ом, як і була; літерал з одного знака й далі стає `Char`
   (`TryConst`).
   `kistochka_koi8u_literals.pas` більше цієї стіни не має: файл читається
   open/read/close, каталог - `getdents64`, аргументи - `/proc/self/cmdline`,
   вивід - без `Format`, тож модуль збирається Кісточкою (межа `codegen=15/16`
   у `tests/selfbuild-baseline.txt`). Дорогою кодогенератор навчився того, що
   FPC mode дозволяє завжди: вказівник будь-якого типу сумісний з будь-яким
   іншим вказівником (фікстура `kernel_pointer_arg_types`). `var`-параметр
   лишається точно типовим. Стіною лишився `kistochka_kernel_report.pas`
   (`cwstring`).
   Це знімає `SayModel(const S: string)` у `kernel/src/wsm.kernel_ahci.pas` і
   `kernel/src/wsm.kernel_nvme.pas`.

   **Присвоєння між `ShortString` і `AnsiString` у режимі `H+` (24.12.2026, #2204).**
   FPC перетворює їх неявно в обидва боки, Кісточка відмовляла
   `ceTypeMismatch`: `AnsiString` приймав рівно `AnsiString`, а
   `ShortString`-приймач - лише `ShortString` того самого дескриптора
   (`kernel_shortstring_ansistring_assign`). Тепер:
   - `AnsiString := ShortString` (змінна, поле запису, параметр, результат
     виклику) - `EmitAnsiFromShortString` бере блок `ShortString` (байт `[0]`
     довжина, байти з `[1]`) і кладе його в блок арени з тим самим
     заголовком, що в конкатенації: розмір елемента 1, посилань -1,
     64-бітна довжина, термінатор;
   - `ShortString := AnsiString` - `EmitAnsiToShortStringDest` копіює
     `min(довжина, місткість)` байтів і пише довжину в `[0]`, тобто з
     обрізанням до місткості призначення, як FPC (11 знаків у `string[10]`
     дають 10).

   Це знімало дві стіни поспіль: `Name := Info.Brand` (`string :=
   string[48]`) у `kernel/wsm_hwinfo.pas` і `WsmHwInfo.Brand :=
   WsmHwBrandText(Regs)` (`string[48] := string`) у
   `kernel/src/wsm.hwreport.pas`. Далі та сама пара файлів упирається в
   `SetLength` над полем-`ShortString` (`wsm.hwreport.pas:83`) і `Length`
   над полем-`ShortString` - це окремі відмови, не тиха підміна.

   **`SetLength` над `ShortString` (24.12.2026, #2204).** У FPC довжина
   `ShortString` лежить у байті `[0]` блока, тож `SetLength(S, N)` не
   виділяє нічого - лише пише нову довжину (`kernel_shortstring_setlength`).
   `N < 0` дає 0, `N` більший за оголошену місткість обрізається до неї
   (`string[12]` із `SetLength(S, 30)` має довжину 12), байти за новою
   довжиною не занулюються (FPC їх теж не чіпає). Працює для змінної й поля
   запису. Це знімало стіну `kernel/src/wsm.hwreport.pas:83`
   (`SetLength(WsmHwInfo.Vendor, 12)`): разом із перетворенням
   `ShortString` ↔ `AnsiString` модуль `wsm.hwreport.pas` стає
   `codegen PASS` (покриття ядра 27/46 → 28/46).

   Це поведінка закріпленого в ядрі FPC 3.3.1. FPC 3.2.2, яким збирає Bazar,
   тут розходиться: він не дивиться на місткість (`SetLength(S, 30)` дає 30) і
   `N < 0` кладе молодшим байтом (`-4` → 252). Тому фікстура цих двох випадків
   не друкує: інакше вона перевіряла б версію компілятора, а не Кісточку, і
   один із двох прогонів `codegen.sh` був би червоний завжди.

   **`Length`/`High`/`Low` над полем-динамічним масивом (25.12.2026, #2204).**
   `Length(S.Items)`, де `Items: array of T` - поле запису, відмовляв
   `ceUnsupported`: загальна гілка `Length` приймала лише `AnsiString` і
   `ShortString`, а динамічний масив знала тільки для змінної. Тепер опис
   динамічного масиву приймається в усіх трьох гілках (змінна, елемент
   масиву, будь-який вираз, що лишає вказівник у rax), а `High`/`Low` так
   само бачать поле запису й елемент масиву (`kernel_dynarray_field_bounds`).
   Дорогою: `Low` над динамічним масивом і відкритим масивом-параметром
   повертав довжину (на одиницю зменшувала лише гілка `High`), а має 0.
   Це знімало стіну `ui/src/vy_os.pas:289` (`Length(S.Items)` у
   `TOsStringSet`), на якій стояли шість модулів ядра: `wsm.boot_desktop`,
   `wsm.desktop`, `wsm.entry`, `wsm.kernel_disks`, `wsm.kernel_power`,
   `wsm.scene_bridge`. Наступна їхня стіна - `vy_os.pas:407`
   (`Result := ImplFormat(Fmt, Args)`, відкритий масив у параметрі).

   **Поля-рядки й відкритий масив-параметр (25.12.2026, #2204).** Дві стіни,
   що лишалися після цього. Перша: `Length(D.Model)` у
   `kernel/wsm_ahci.pas:679`, де `Model: string[40]` - поле запису йшло в
   загальну гілку `Expression`, а вона на полі-рядку відмовляла
   `ceTypeMismatch`; тепер `akFieldExpression` і `akDereferenceExpression`
   беруть дескриптор із `DesignatorDesc` і адресу з `Designator` (байт `[0]`
   у `ShortString`, заголовок `[ptr-8]` в AnsiString і динамічного масиву),
   фікстура `kernel_length_string_field`. Друга: `Result := ImplFormat(Fmt,
   Args)` у `ui/src/vy_os.pas:407` - виклик вимагав од аргументу відкритого
   масиву сталої довжини `Descs[D].Hi - Descs[D].Lo + 1`, а параметр
   `array of T` - це вказівник із прихованою довжиною в окремому слоті рамки.
   Тепер слот розіменовується, а довжина береться з прихованого слота тієї ж
   рамки; фікстура `kernel_open_array_param_pass`. Разом це зняло стіну
   `vy_os.pas:407` і відкрило `wsm.kernel_power` (codegen 29/47 -> 30/47).
   Динамічний масив як аргумент відкритого масиву тоді ще відмовляв: він
   має довжину в заголовку, а не в рамці.

   **Динамічний масив в відкритий параметр (25.12.2026, #2204).**
   `SeenCode(Result, AFrom, NA, Code)` у `ui/src/vy_fontparse.pas:145` передає
   `AFrom: array of LongInt` у `const A: array of LongInt` - і виклик
   відмовляв `ceTypeMismatch`, бо гілка відкритого аргументу знала лише
   статичний масив. Тепер аргумент-динамічний масив віддає вказівник на дані
   зі свого слота, а приховану довжину читає з заголовка `[ptr-8]` (порожній і
   `nil` - 0) уже після іменованих аргументів, у той самий слот, що й
   довжину статичного масиву. Фікстура `kernel_open_array_dynarg`. Стіна
   зсунулася на `vy_utf8.pas:10` (`RawByteString`, `ceUnsupported`).

   **`Length` над відкритим масивом-параметром (25.12.2026, #2204).**
   `Length(A)` у `Sum(const A: array of LongInt)` відмовляв `ceUnsupported`:
   гілка `Length` приймала лише `AnsiString`, `ShortString` і динамічний
   масив, а опис відкритого масиву - це вказівник із прихованою довжиною в
   слоті рамки виклику. `High(A)` і `Low(A)` цей слот уже читали, тож
   `Length` тепер бере ту саму приховану довжину, лише без `- 1`; фікстура
   `kernel_open_array_length` (`const` і звичайний параметр, `High`/`Low`
   поруч, передавання далі відкритим масивом, два відкритих масиви, `Byte`,
   `AnsiString`, записи).

   **Обмежений рядок: ініціалізатор і `Exit` (25.12.2026, #2204).** Стіна
   `ui/src/vy_disk_view.pas:75` - `Input: string[DiskViewInputMax] = ''`:
   перевірка забороняла ініціалізатор для всього з `Kind = dkArray`, а
   ShortString - це `dkArray` зі `ShortStr`. Тепер блок заповнює стартовий
   thunk тим самим присвоєнням ShortString, що й `S := '...'` (блок-джерело
   з пулу, копія з обрізанням), фікстура `kernel_shortstring_global_init`.
   Наступна стіна того ж файлу - `vy_disk_view.pas:89` `Exit('0')` у
   `function U64: TDiskNum` (`string[31]`): результат-ShortString
   повертається прихованим вказівником, а гілка `Exit(x)` ішла в
   `ExpressionForDesc`, який на ShortString-значенні відмовляв
   `ceTypeMismatch`. Тепер `Exit(літерал)` і `Exit(змінна)` беруть блок
   через `EmitStringOperandAddress` і копіюють у буфер викликача
   `EmitShortStringCopyToDest`, фікстура `kernel_exit_shortstring`. Обидві
   зміни не рухають ратчет самі: `kernel_disks` далі впирається в
   `vy_disk_view.pas:94` (`Chr(...) + S`, конкатенація символу з ShortString).
   **`RawByteString` (25.12.2026, #2204).** `ui/src/vy_utf8.pas:10`
   (`NextUtf8CodePoint(const S: RawByteString; ...)`) відмовляв
   `ceUnsupported`: Кісточка знала `AnsiString` і `ShortString`, а
   `RawByteString` - ні. У FPC це `AnsiString` без кодової сторінки, а
   Кісточка кодової сторінки не моделює взагалі, тож `RawByteString` тепер
   дає той самий опис, що й `AnsiString`. Фікстура `kernel_rawbytestring`.
   Стіна ланцюга зсунулася на `ui/src/vy_frame.pas:277` (дійсні числа).

   **Стан таблиці `Routines` між компіляціями (25.12.2026, #2204).** Звіт
   корпусу ядра показував для `wsm.kernel_input.pas` відмову `ceUnsupported`
   у `wsm.kernel_irq.pas:27`, хоч окремо `wsm.kernel_irq.pas` проходив.
   Причина не в `kernel_irq`: `ResultByRef` ставила лише гілка функції, а
   таблиця `Routines` між модулями й між викликами `GenerateElfModules` не
   чиститься. Процедура без результату, якій діставався слот по функції з
   результатом-записом з іншого модуля, успадковувала `ResultByRef = True` і
   відмовляла на перевірці `cdecl`. Тепер поле скидається там, де
   народжується слот. Самотест `kistochka_codegen_reuse_selftest.pas`
   компілює в одному процесі дві програми - функцію з результатом-записом і
   процедуру `cdecl` - і падає, якщо скидання прибрати; сам файл Кісточка
   збирає сама, тож межа самозбірки в `tests/selfbuild-baseline.txt` 17 -> 18
   на обох числах. Числа корпусу ядра не змінилися (parse 45/47,
   codegen 30/47): стіна `wsm.kernel_input.pas` тепер справжня -
   `vy_fontparse.pas:145`.

   **TMemoryManager: менеджер купи з System (25.12.2026, #2204).** Стіна
   `kernel/src/wsm.kheap.pas:330` - `MM: TMemoryManager;`: тип оголошено в
   System, а не в дереві, тож `NamedTypeDesc` давав `ceUnsupported`, і
   `wsm.kheap` (а з ним `wsm_kernel.lpr`) не кодогенерувалися. Тепер
   `TMemoryManager` - вбудований запис (нині 104 байти, з `TryGetMem` із FPC 3.3.1): `NeedLock` (1 байт на
   зсуві 0) і вісім покажчиків через 8 байтів (шість із сигнатурами
   `function(Size: PtrUInt): Pointer` тощо, `InitThread`/`DoneThread`/
   `RelocateHeap` - процедури, `GetHeapStatus`/`GetFPCHeapStatus` - просто
   покажчики: їхні результати-записи поза підмножиною). `GetMemoryManager`
   і `SetMemoryManager` переносять 96 байтів між змінною й слотом у `.bss`.
   Власної купи-менеджера в образі Кісточки немає (виділення - статична
   арена), тож слот спершу нульовий: `GetMemoryManager` до першого
   `SetMemoryManager` віддає `NeedLock = 0` і нульові покажчики, а після
   нього - той самий запис, що й FPC. У UEFI-цілі обидві процедури
   відмовляють, як `ExitCode`. Фікстура `kernel_memorymanager`; `wsm.kheap`
   проходить, codegen 30/47 -> 31/47 (ратчет корпусу оновлено).
   **Відмова від перемикачів мовного режиму (27.12.2026).** Попередню
   підтримку `{$modeswitch result}`, `{$modeswitch out}` і
   `{$modeswitch advancedrecords}` прибрано з цільового профілю. У чистому
   FPC mode функція повертає значення через власне ім'я; параметр із записом
   передається через `var`; неявне ім'я `Result`, модифікатор `out` та
   розширені записи не є частиною мови Вишні. Позитивні фікстури з перемикачами
   вилучено, а відмови `refuse_fpc_result_without_switch` і
   `reject_fpc_out_without_switch` залишено як контрольні докази.

   **Нетипізований `var`-параметр асемблерної підпрограми (25.12.2026, #2204).**
   Стіна `kernel/src/wsm.vmx.pas:224` - `procedure InvEptSingle(var
   Descriptor); assembler; nostackframe;` (invept бере адресу дескриптора
   EPT). `DeclareRoutineHeader` відмовляв `ceUnsupported` на будь-якому
   нетипізованому параметрі, а перевірка асемблерних параметрів пропускала
   `var` лише під `cdecl`. Тепер нетипізований `var` приймається в
   асемблерній підпрограмі: викликач передає адресу будь-якої змінної
   (`ReferenceArgument` з `AnyType`), а тіло бачить її в регістрі System V, як
   FPC 3.2.2 (`mov rax, rdi` повертає `@X`). Типізований `var` в
   асемблерній підпрограмі без `cdecl` теж передається адресою. У звичайній
   підпрограмі нетипізований параметр і далі відмова (`ceUnsupported`): її
   тіло мусило б знати розкладку. Фікстура `kernel_asm_untyped_var_param`
   (глобальна, локальна, елемент масиву, поле запису; `AddrOf` повертає
   `@X`); `refuse_asm_parameters` тепер показує запис за значенням, який
   лишається відмовою. `wsm.vmx.pas` після цього доходить до наступної стіни
   - `wsm.vmx.pas:105` `shl rdx, 32` (мнемоніки `shl`/`shr` у вбудованому
   асемблері немає), тож числа корпусу ядра не змінилися: parse 46/47,
   codegen 30/47.

   **Записи:** лише звичайні поля й явна розкладка. Секції
   `private/public` та `property` вилучено з цільової підмножини: старий
   `wsm_dma` уже спрощено до звичайного запису, тож спеціальний синтаксис
   більше не потрібен. Доступ до даних задається полями та процедурами
   зовнішнього модуля, без прихованої поведінки запису.

   **Переліки:** члени мають порядкові значення від нуля, але кожне
   оголошення зберігає власну ідентичність типу. Без `{$Z1}` ширина -
   чотири байти, як у FPC за замовчуванням; після `{$Z1}` - один байт
   до 256 членів і два байти для більшого підтриманого переліку.
   Присвоєння дозволено лише значенням того самого типу. Фікстура
   `kernel_enum` перевіряє ширину, `Ord`, порівняння, `case` і `for`.
   Множини як типи (`set of TKind`) - окремий крок.

   **Вказівник уперед:** `PRec = ^TRec` до оголошення `TRec` - місце
   під тип виділяється одразу, вміст дописується, коли оголошення
   з'являється, тож `P^.Field` працює. Саме так починається
   `kistochka_ast.pas` (`PAstArena = ^TAstArena`). Фікстура
   `kernel_forward_ptr`.

   **Запис як `const`-параметр:** `At(const L: TLexer; ...)` - запис
   передається за посиланням, як `var`, але писати в нього заборонено.
   Той самий `const`-параметр можна передати далі в іншу підпрограму;
   у `var` сталу передати не можна. Фікстури `kernel_const_record`
   і `kernel_const_forward`.

   **Типізована стала-вказівник:** `const D: PChar = '...'` - рядок
   живе в пулі, стала тримає на нього вказівник. Саме так у лексері
   оголошено директиви (`{$asmmode intel}` тощо). Фікстура
   `kernel_const_pchar`.

   **KOI8-U як явний legacy payload.** Кісточка не перекодовує рядкові літерали:
   `#$xx` дає рівно цей байт, типізована стала-вказівник тримає байти без змін.
   Фікстура `kernel_koi8u_literal` використовує UTF-8 source з KOI8-U escapes,
   зокрема `і` = A6 та `ґ` = AD, і перевіряє результат через `Ord()`.
   `tests/koi8u_literals.sh` окремо перевіряє тимчасові legacy-входи з сирими
   KOI8-U-байтами; такі байти не зберігаються у tracked Pascal-source.
   Самотест лексера доводить, що legacy input проходить без перекодування.

   **Ім'я належить модулю (самозбірка, крок 2):** однакове ім'я
   підпрограми, типу чи глобальної в різних модулях - не повторне
   оголошення. Саме так `kistochka_lexer`, `kistochka_parser` і
   `kistochka_expression_parser` мають кожен свій `Advance`. Пошук
   іде спершу у власному модулі (там зв'язок знімається остаточно),
   а неоднозначне ім'я береться з останнього зібраного модуля - як
   FPC бере його з останнього модуля в `uses`. Повторне оголошення в
   тому самому модулі лишається відмовою `ceDuplicateName`. Фікстура
   `kernel_unit_scope` (модулі `kmod_scope_a`, `kmod_scope_b`) дає код
   виходу 31, як FPC: `FromA` бачить власний `Mark` з `a`, а програма -
   `Mark` з `b`.

   **`Low(X)` / `High(X)`:** межі масиву беруться з дескриптора
   символу, не з обчислення виразу: `Expression` на масиві відмовляє,
   бо символ має `TypeId = ttNone` і не є вказівником. Фікстура
   `kernel_low_high` (перевіряє і `array[0..3]`, і `array[2..7]`).

   **Кодування джерела:** парсер може синтаксично розпізнати директиви
   `koi8-u`, `21866` і `utf8`, але не конвертує байти. Tracked Pascal-source
   мусить бути UTF-8 із `{$CODEPAGE UTF8}`; `tests/koi8u_literals.sh` створює
   тимчасові legacy-входи, щоб перевірити збереження байтів парсером.

   **`Move(Src, Dest, Count)`:** копіює байти `rep movsb`, адреси беруться як
   в `FillChar`: `P^` - значення самого вказівника (і для нетипізованого
   `Pointer` теж), ім'я - адреса змінної. Порядок аргументів - як у FPC
   (`procedure Move(const source; var dest; count: SizeInt)`): перший -
   джерело, другий - призначення. Перекриття ділянок підтримується, як у
   `memmove`: якщо приймач лежить вище джерела, копіюємо від кінця до
   початку (`std; rep movsb; cld`), інакше - вперед. Приймач мусить бути
   writable: `const`-параметр відхиляється, бо FPC оголошує `var dest`
   (фікстури `kernel_move_overlap`, `refuse_move_const_dest`).
   Своя підпрограма з іменем `Move` має пріоритет над вбудованою.

   **`@` над місцем без права запису:** адреса не потребує права запису, тож
   `@X` приймається і для `const`-параметра (масиву, запису й скаляра), і для
   змінної циклу: FPC ці вирази теж приймає, а адреса рахується від місця, не
   від копії. Саме так рахує контрольну суму `kernel/wsm_block.pas:262`
   (`Fnv1a32(@Payload[0], PayloadLength)` від `const Payload: TBlockPayload`);
   доти це була відмова `ceTypeMismatch`, і через неї стояв увесь
   `wsm_block.pas` та тринадцять модулів, що його тягнуть. Фікстура
   `kernel_const_param_address` звіряє байти й адреси з FPC. Запис через таку
   адресу фікстура не перевіряє: FPC його не забороняє, але покладатися на
   нього в підмножині не варто.

   **`@` елемента AnsiString:** `@Name[1]` і `@S[I]` теж беруть справжню
   адресу: байти рядка лежать за вказівником, який тримає змінна чи параметр,
   і для `const`-параметра це ті самі байти викликача - FPC передає AnsiString
   покажчиком, а не копією значення (на відміну від `const`-скаляра, який
   лишається відмовою в `refuse_write_const_param_elem`). Доти тут була
   відмова `ceTypeMismatch`: елемент AnsiString не має права запису, а `@`
   його вимагав. Саме так `kernel/src/wsm.kernel_komora.pas:433` передає ім'я
   файла в `KmPutFile` (`@Name[1]`), тож тепер кодогенеруються
   `wsm.kernel_komora.pas` і `wsm.kernel_virtio.pas` - корпус ядра
   `codegen 27/46`. Фікстура `kernel_ansistring_element_address` звіряє байти
   й зсув адреси з FPC; запис у байт AnsiString - copy-on-write
   (`kernel_ansistring_index_write`).

  **Арифметика вказівників:** `P + N` і `P - N` зсувають на `N`
   елементів, а не байтів: `^LongInt + 1` - це 4 байти. FPC масштабує
   саме так, і без цього зсув типового вказівника був би неправильний
   (тому раніше стояла відмова `refuse_pointer_arith`). Фікстура
   `kernel_pointer_arith`.

   **`@` асемблерної routine без `cdecl` як Pointer:** адреса входу - просте
   значення, тож її можна покласти в `Pointer`-змінну, поле запису й
   `Pointer`-параметр (`InstallGate(0, @WsmException0, Selector)` у
   `kernel/src/wsm.kernel_irq.pas`). Відмова лишилася там, де адреса стає
   процедурним значенням - присвоєння в процедурну змінну й передача в
   параметр процедурного типу (`refuse_proctype_asm`,
   `refuse_proctype_asm_param`): виклик через покажчик поклав би аргументи в
   стек, а тіло читає регістри. Перевірка стоїть у `ExpressionForDesc` на цілі
   з сигнатурою (`Descs[D].Sig`), а не на самому `@`. Фікстура
   `kernel_asm_address_pointer`: адреса лягає в змінну, поле й параметр, дві
   різні routine дають різні адреси. `wsm.kernel_irq.pas` проходить
   кодогенерацію; корпус ядра - `codegen 23/41`.

Виміри швидкості проти FPC: [перший](../../../docs/benchmarks/2026-12-17-kistochka-vs-fpc.md), [повторний після кроків 4-7](../../../docs/benchmarks/2026-12-17-kistochka-vs-fpc-2.md).

## Кісточка у Вишні

У віконному редакторі Pascal меню **"Кісточка"** має команди "Зібрати Кісточкою"
(Shift+F9) і "Запустити Кісточкою" (Ctrl+Shift+F9). Це той самий конвеєр, що й F9 для FPC:
збереження, асинхронний процес, панель діагностик із переходом до рядка, запуск результату.
Збирач `kistochka` викликається з прапорцем `--diag`, який друкує помилки у форматі FPC
`файл(рядок,стовпець) Error: текст`, тож розбір діагностик спільний. Шукається `WSM_KISTOCHKA`,
далі `kistochka` у PATH, далі `tools/pascal/kistochka/kistochka` від поточної теки.
Звичайні F9 і Ctrl+F9 лишаються за FPC.

## Генератор коду

`kistochka -o ВИХІД ФАЙЛ.pas` пише статичний ELF64 для Linux x86-64 без
асемблера, лінкера, RTL і libc. Приймає:

- `program`, `const` (скалярні сталі, типізовані сталі-рядки `string`/`ShortString` та типізовані сталі масиви `array[a..b] of T = (...)`
  з цілими типами, `Char`, `ShortString`, `AnsiString` та `PChar` із символьними й рядковими літералами; елементи - лише сталі вирази; кількість точна),
  `var` типів `Byte`,
  `Word`, `LongWord`, `QWord`, `ShortInt`, `SmallInt`, `LongInt`, `Int64`,
  `Boolean`, `Char`; `begin...end`, присвоєння, `if`, `while`, `for ... to/downto`,
  `repeat ... until`, `case` із діапазонами та `else`, `Halt`, `Inc`, `Dec`,
  вбудовані `FillChar` (`rep stosb`; і типізований `P^`, і голий `Pointer` -
  `kernel_fillchar_deref`) і `Move` (`rep movsb`, `kernel_move`);
  `Break` і `Continue` у всіх трьох циклах, зокрема у вкладених (`Continue`
  у `for` переходить до кроку лічильника, у `repeat` - до перевірки умови);
- вирази `+ - * div mod`, `and or xor not` (над `Boolean` - з коротким
  замиканням), `shl`/`shr`, порівняння, `Ord`, `Chr`;
- `type`-секції: перелічення з окремою ідентичністю типу; без `{$Z1}` - 4 байти, з `{$Z1}` - компактна ширина (1 байт до 256 членів, 2 байти для більшого підтриманого переліку). Присвоєння приймає лише значення того самого типу; підтримано порівняння, `Ord`, `case` і лічильник `for`. `kernel_enum` перевіряє ширину 4/1/2 байти, `refuse_enum_type_mismatch` і `refuse_enum_integer_assignment` - відмову від несумісних присвоєнь; множини (`set of`) ще не реалізовані.
  вказівники `^T`, псевдоніми; `A[i]`, `R.F`, `P^`, `@x`, `nil`, порівняння
  вказівників, `SizeOf` (розкладка як у FPC: природне вирівнювання), зокрема
  `SizeOf(P^)` - розмір цілі, а не самого вказівника (`kernel_sizeof_deref`), `Inc`/`Dec`
  над елементами; присвоєння цілого запису чи масиву одного типу, зокрема
  в елемент індексованого масиву (`kernel_record_indexed_assign`: індекс-виклик,
  самоприсвоєння й сусідній елемент). Перелічення звіряє `kernel_enum` (1- і 2-байтові випадки); `refuse_enum_type_mismatch` і `refuse_enum_integer_assignment` перевіряють несумісні присвоєння. Множини як тип (`set of`) та їхні операції ще не реалізовані;
- `uses` і `unit`: `kistochka -o ВИХІД [-Fu ТЕКА]... ПРОГРАМА.pas` збирає
  програму разом з усіма модулями, яких вона потребує (шукає `ім'я.pas` поруч із
  програмою й у теках `-Fu`), у порядку залежностей. З модуля видно все, що
  оголошене в interface; заголовки interface без тіла - лише обіцянка, а
  підпрограма живе у своєму implementation. Приватні імена implementation теж
  потрапляють у спільну таблицю, тож конфлікт імен дає відмову. Складені імена
  модулів (`uses wsm.memmap` <-> `wsm.memmap.pas`) підтримані: крапка не
  обрізається, ім'я в `uses` звіряється з іменем у заголовку `unit` (фікстури
  `kmod.dotted` і `kmod_dotted_use`, тест `module_names.sh`). Секції
  `initialization`/`finalization` виконуються як у FPC (фікстури
  `kernel_module_init_order`, `kernel_module_finalize_halt`), крім UEFI-цілі,
  де `finalization` відмовляє; циклів між модулями і стандартних модулів
  (`SysUtils` тощо) немає;
- `procedure` і `function` цих типів з параметрами за значенням, `const` та
  `var`, локальні змінні, присвоєння результату через ім'я функції, `Exit`,
  `Exit(x)`, рекурсію.

Арифметика як у FPC x86-64: цілі обчислюються в 64 бітах зі знаком, у змінну
потрапляють молодші біти її типу (`Byte` 200 + 100 дає 44). `QWord` рахується
без знака; змішувати його зі знаковою змінною не можна - крім порівняння з
32-бітним операндом: FPC розширює вужчий бік додаванням нулів і порівнює
беззнаково (`QWord(5) > LongInt(-1)` - FALSE, бо -1 стає $FFFFFFFF), і
Кісточка робить так само (фікстура `kernel_mixed_unsigned`); `QWord` проти
`Int64` лишається відмовою. Сталі перевіряються на
діапазон при присвоєнні. `shl`/`shr` приймаються лише для `LongInt`,
`LongWord`, `Int64`, `QWord` і сталого лічильника: для вужчих типів FPC зсуває в
розрядності типу, і це не звірено. `Char` і `Boolean` не змішуються з цілими
без `Ord`/`Chr`. Лічильник `for` - ціла локальна (у програмі глобальна)
змінна, яку тіло не змінює; після виходу з циклу її значення не гарантоване.
Ділення на нуль - код виходу 200. Локальні змінні й внутрішній слот результату спочатку нульові; це деталь реалізації, а не синтаксис Pascal. Порядок обчислення
аргументів та операндів - зліва направо; FPC його не фіксує. Ще нема
керованих рядків, купи (`New`/`GetMem`), динамічних масивів і записів за значенням у параметрах і
результатах, `SizeOf` виразу, межових перевірок, вкладених підпрограм, `forward`, перевантаження й
типових значень. Усе інше відхиляється, файл не створюється. Ініціалізатори
змінних генератор поки відхиляє, навіть коли фронтенд приймає їхній синтаксис.
Ціль `-Tuefi` дає PE32+ EFI-застосунок (вхід у прошивку за MS x64 ABI: збережено
rdi, rsi, r15; вихід - `ret` зі статусом у rax).

`tests/codegen.sh` компілює кожен приклад із `compat/codegen/` і FPC, і
Кісточкою та порівнює коди виходу; `*.pas.txt` - приклади, які треба відхилити.

**Межі `AnsiString` (H+) у кодогенерації.** Результат конкатенації й `Copy` живе в тимчасовій арені рамки: вона зникає разом із рамкою, тож зберігати такий рядок у глобальному списку чи повертати з функції не можна - власний блок дає `SetLength`. Даних у блоці конкатенації до 231 байта. Довгий текст збирається в один блок `SetLength` (купа в `.bss`, 64 МБ; блоки не звільняються) - саме так `kistochka_kernel_report.pas` читає джерела: два проходи, перший рахує довжину, другий пише. Саме тому цей звіт збирається Кісточкою і працює так само, як FPC-версія.




## Ланцюг довіри й майбутній DDC

**Поточний статус DDC: `NOT_YET_APPLICABLE`.** Кісточка вже відтворює основний компілятор у ланцюжку Stage 0 -> Stage 1 -> Stage 2, причому Stage 1 і Stage 2 збігаються побайтно. Але повне власне джерельне дерево інструментів ще не кодогенерується, а FPC-built Stage 0 і Kistochka-built Stage 1 різні. Самого збігу Stage 1/2 недостатньо для DDC: потрібна відповідність перевірюваного candidate binary за повністю зафіксованого trusted chain.

Після завершення повного FPC-mode self-hosting потрібен окремий етап **Diverse Double-Compiling (DDC)** за методом Девіда Вілера (issue [#1894](https://github.com/juv4uk/wsm-desktop/issues/1894)). Для self-parenting схеми, де джерело батьківського компілятора збігається з джерелом компілятора під перевіркою, процедура має бути такою:

1. Зафіксувати повний source manifest Кісточки, commit, усі залежності, режими FPC/ObjFPC для кожного файла, compiler flags, target ABI та середовище збірки.
2. Незалежний довірений компілятор `c_T` (початково FPC) компілює джерела Кісточки `s_A` у **Stage 1**. Довіра до FPC не припускається автоматично: його точна версія, походження, bootstrap lineage та здатність коректно компілювати всі використані конструкції мають бути окремо обґрунтовані.
3. **Stage 1** запускається й компілює ті самі `s_A` у **Stage 2**.
4. Stage 2 порівнюється побайтно з конкретним candidate/release executable Кісточки `c_A`, який перевіряється. Порівнюється саме **бінарник компілятора**, а не ядро й не результати довільних програм.
5. Порівняння виконується trusted-процесом exact-byte comparison (`cmp`); SHA-256, source manifest, toolchain identity та параметри збірки зберігаються як аудитний звіт. Будь-яка непояснена розбіжність завершує job помилкою.

Окремий runner реалізовано в `tests/ddc_check.sh`, цілі Makefile — `kistochka-ddc` і `kistochka-ddc-selftest`. DDC не входить до звичайного `kistochka-selftest` і не змінює його Stage 1 = Stage 2 gate. Для фактичного запуску треба явно передати candidate executable, backend `ppcx64` довіреного FPC, FPC driver і reviewed trust record; також потрібен зафіксований каталог `fpc.cfg`. Без будь-якого з цих входів runner друкує `KISTOCHKA-DDC-NOT_YET_APPLICABLE` і повертає код 2, а не PASS. При наявності всіх входів він звіряє зафіксовані версії/хеші, target, прапорці та source/config manifests, компілює Stage 1 довіреним FPC, Stage 2 — Stage 1, після чого порівнює Stage 2 із candidate через `cmp`. Невідповідність або зміна джерела чи FPC config під час запуску завершує перевірку помилкою.

Trust record — окремий reviewed файл із цими полями (усі SHA-256 — 64 lowercase hex):

```text
format=1
reviewed=yes
source_revision=<revision>
source_manifest_sha256=<hash>
trusted_compiler_version=<version>
trusted_compiler_driver_sha256=<hash>
trusted_compiler_backend_sha256=<hash>
compiler_config_manifest_sha256=<hash>
trusted_compiler_source=<source-uri>
trusted_compiler_source_commit=<commit>
trusted_compiler_bootstrap_sha256=<hash>
dependency_manifest_sha256=<hash>
compiler_flags_sha256=<hash>
target_abi=<processor-os>
build_environment=<environment-id>
candidate_sha256=<hash>
```

Запис є заявою про provenance, а не автоматичним доказом довіри: його значення, джерела компілятора, залежностей і bootstrap lineage мають бути незалежно перевірені та reviewed до запуску. Приклад виклику після підготовки цих даних: `make -C tools/pascal kistochka-ddc KISTOCHKA_DDC_TRUSTED_BACKEND=/path/to/ppcx64 KISTOCHKA_DDC_CONFIG_DIR=/path/to/fpc-cfg KISTOCHKA_DDC_CANDIDATE=/path/to/candidate KISTOCHKA_DDC_TRUST_RECORD=/path/to/reviewed-record`. Ціль без параметрів повідомить `NOT_YET_APPLICABLE`. Самотест використовує контрольний фіктивний toolchain лише для перевірки runner та точного byte-comparison; він не є DDC-доказом.

Runner використовує інформаційні опції FPC `-iV`, `-iTP` та `-iTO`, щоб звірити версію і target; див. [FPC User's Guide, Appendix A: command-line options](https://www.freepascal.org/docs-html/current/user/userap1.html). `PPC_CONFIG_PATH` і `PPC_EXEC_PATH` задають каталог конфігурації та вибір backend у поточному FPC bootstrap-скрипті. Це не підтверджує походження чи довіру до обраного FPC — вони лишаються окремими передумовами.

Перед увімкненням DDC треба зробити збірку детермінованою: контролювати часові мітки, абсолютні шляхи, build IDs, порядок секцій, випадковість та інші зовнішні входи. Не можна мовчки ігнорувати різні байти. Stage 0, runner, джерела, доставка артефактів і засіб порівняння входять у межу довіри.

**Не плутати три різні докази:**

- differential-тести зараз порівнюють поведінку невеликих програм;
- self-regeneration перевіряє, чи компілятор відтворює себе власним executable;
- DDC додає незалежний trusted compiler як Stage 0 і перевіряє відповідність candidate binary його джерельному коду через Stage 1 -> Stage 2.

Навіть успішний DDC не доводить, що сам вихідний код нешкідливий або семантично правильний, і не дає абсолютної "100% чистоти". Він підтверджує source<->executable correspondence лише за явно задокументованих припущень щодо trusted compiler, середовища, джерел і comparator. Поки ці умови не виконані, CI має звітувати `NOT_YET_APPLICABLE`, ніколи не підміняючи пропуск DDC статусом PASS.
