{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест wsm.paging: тотожні таблиці сторінок ядра x86_64 у пам'яті програми.
  Нічого не вмикає, CR3 не пише, пристроїв не торкається. Перевіряє, що збудовані
  записи містять саме фізичні адреси арени (зокрема коли вказівник і фізична
  адреса різні), що арена вичерпується явною відмовою, що зіпсований запис
  Translate не приймає, і що арену можна взяти кадрами з wsm.frames. }
program wsm_paging_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.paging, wsm.frames;

const
  RawBytes = 64 * 1024;
  MiB = QWord(1024) * 1024;
  GiB = QWord(1024) * 1024 * 1024;
  RegionBytes = 24;
  { Зсув лінійного відображення для перевірки «вказівник ≠ фізична адреса». }
  Delta = QWord(2) * MiB;

var
  Failures: LongInt;
  Raw: array[0..RawBytes - 1] of Byte;
  Bits: array[0..4095] of Byte;
  Map: array[0..RegionBytes * 3 - 1] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function AlignUp(V: PtrUInt; A: PtrUInt): PtrUInt;
begin
  Result := (V + (A - 1)) and not (A - 1);
end;

procedure PutU32(Buf: PByte; Offset: PtrUInt; V: LongWord);
begin
  Move(V, (Buf + Offset)^, 4);
end;

procedure PutU64(Buf: PByte; Offset: PtrUInt; V: QWord);
begin
  Move(V, (Buf + Offset)^, 8);
end;

procedure SetRegion(Buf: PByte; Index: Integer; First, Last: QWord; Kind: LongWord);
var
  R: PByte;
begin
  R := Buf + PtrUInt(Index) * RegionBytes;
  PutU64(R, 0, First);
  PutU64(R, 8, Last);
  PutU32(R, 16, Kind);
end;

var
  P: TWsmPaging;
  S: TWsmPagingStats;
  F: TWsmFrames;
  FrameError: TWsmFramesError;
  Arena: PByte;
  BridgeArena: PByte;
  ArenaBytes, ArenaPhysical, Phys, PageBytes, Saved: QWord;
  BridgeBytes, BridgePhysical: QWord;
  R, B, Ok: Boolean;
  Pml4, Pdpt, Pd: PQWord;
  I: LongInt;
  Taken: QWord;
  Available, Below, HugeBase: QWord;

begin
  Failures := 0;
  Arena := PByte(AlignUp(PtrUInt(@Raw[0]), 4096));
  ArenaBytes := RawBytes - QWord(PtrUInt(Arena) - PtrUInt(@Raw[0]));
  ArenaPhysical := QWord(PtrUInt(Arena));      { тотожне відображення }

  { 1. Непридатна арена — явна відмова. }
  Check(not WsmPagingInit(P, nil, ArenaBytes, ArenaPhysical,
    WSM_PAGING_WRITABLE), 'nil арена -> False');
  Check(not WsmPagingInit(P, Arena + 1, ArenaBytes - 1, ArenaPhysical + 1,
    WSM_PAGING_WRITABLE), 'невирівняна арена -> False');
  Check(not WsmPagingInit(P, Arena, ArenaBytes, 0,
    WSM_PAGING_WRITABLE), 'нульова фізична адреса -> False');
  Check(not WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical + 1,
    WSM_PAGING_WRITABLE), 'невирівняна фізична адреса -> False');
  Check(not WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES - 1,
    ArenaPhysical, WSM_PAGING_WRITABLE), 'замала арена -> False');
  Check(not P.Initialized, 'після відмови структура недійсна');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'недійсна структура не перекладає');

  { 2. Тотожна арена: корінь — та сама фізична адреса. }
  R := WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE);
  Check(R, 'арена приймається');
  S := WsmPagingStats(P);
  Check(S.Tables = 1, 'спочатку лише PML4');
  Check(S.Delta = 0, 'тотожне відображення: зсув 0');
  Check(WsmPagingRootPhysical(P) = ArenaPhysical, 'фізична адреса кореня = арена');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'порожні таблиці нічого не перекладають');

  { 3. Межа відображення мусить бути кратна сторінці 2 MiB. }
  Check(not WsmPagingMapIdentity2MiB(P, 0), 'межа 0 -> False');
  Check(not WsmPagingMapIdentity2MiB(P, 8 * MiB + 1),
    'межа не кратна 2 MiB -> False, а не мовчазне відображення останньої сторінки');
  Check(WsmPagingStats(P).Tables = 1, 'відмова межі не витратила таблиць');
  Check(WsmPagingMapIdentity2MiB(P, 8 * MiB + 1) = False, 'повторна відмова межі');

  { 4. Тотожне відображення 8 MiB. }
  Check(WsmPagingMapIdentity2MiB(P, 8 * MiB), '8 MiB відображаються');
  S := WsmPagingStats(P);
  Check(S.Tables = 3, 'PML4 + PDPT + PD = 3 таблиці');
  Check(S.MappedBytes = 8 * MiB, 'відображено 8 MiB');
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'адреса 0 перекладається');
  Check(Phys = 0, 'адреса 0 веде на 0 (тотожно)');
  Check(PageBytes = 2 * MiB, 'сторінка 2 MiB');
  Check(WsmPagingTranslate(P, 2 * MiB - 1, Phys, PageBytes), 'кінець першої сторінки');
  Check(Phys = 2 * MiB - 1, 'кінець першої сторінки тотожний');
  Check(WsmPagingTranslate(P, 2 * MiB, Phys, PageBytes), 'початок другої сторінки');
  Check(Phys = 2 * MiB, 'друга сторінка тотожна');
  Check(WsmPagingTranslate(P, 8 * MiB - 1, Phys, PageBytes), 'останній байт 8 MiB');
  Check(Phys = 8 * MiB - 1, 'останній байт тотожний');
  Check(not WsmPagingTranslate(P, 8 * MiB, Phys, PageBytes), 'за межею не відображено');
  Check(not WsmPagingTranslate(P, GiB - 1, Phys, PageBytes), 'інший гігабайт не відображено');

  { 5. Повторне відображення не дублює таблиць. }
  Check(WsmPagingMapIdentity2MiB(P, 8 * MiB), 'повторне відображення приймається');
  S := WsmPagingStats(P);
  Check(S.Tables = 3, 'таблиць усе ще 3');
  Check(S.MappedBytes = 8 * MiB, 'відображених байтів усе ще 8 MiB');

  { 6. Цілий гігабайт лишається в тих самих таблицях. }
  Check(WsmPagingMapIdentity2MiB(P, GiB), '1 GiB відображається');
  S := WsmPagingStats(P);
  Check(S.Tables = 3, '1 GiB = 512 записів одного PD, таблиць 3');
  Check(S.MappedBytes = GiB, 'відображено рівно 1 GiB');
  Check(WsmPagingTranslate(P, GiB - 1, Phys, PageBytes), 'останній байт гігабайта');
  Check(Phys = GiB - 1, 'останній байт гігабайта тотожний');
  Check(not WsmPagingTranslate(P, GiB, Phys, PageBytes), 'за 1 GiB не відображено');

  { 7. Другий гігабайт потребує ще одного PD. }
  Check(WsmPagingMapIdentity2MiB(P, GiB + 4 * MiB), '1 GiB + 4 MiB відображається');
  S := WsmPagingStats(P);
  Check(S.Tables = 4, 'другий гігабайт додав один PD');
  Check(WsmPagingTranslate(P, GiB + 3 * MiB, Phys, PageBytes), 'адреса в другому гігабайті');
  Check(Phys = GiB + 3 * MiB, 'другий гігабайт тотожний');

  { 8. Записи справді зв'язані між собою, а не випадково збігаються. }
  Pml4 := PQWord(Arena);
  Check(Pml4[0] and WSM_PAGING_PRESENT <> 0, 'PML4[0] присутній');
  Check((Pml4[0] and WSM_PAGING_WRITABLE) <> 0, 'PML4[0] дозволяє запис');
  Pdpt := PQWord(PtrUInt(Pml4[0] and WSM_PAGING_ADDRESS_MASK));
  Check(QWord(PtrUInt(Pdpt)) = ArenaPhysical + 4096, 'PDPT одразу за PML4');
  Pd := PQWord(PtrUInt(Pdpt[0] and WSM_PAGING_ADDRESS_MASK));
  Check(QWord(PtrUInt(Pd)) = ArenaPhysical + 8192, 'PD одразу за PDPT');
  Check(Pd[0] and WSM_PAGING_LARGE <> 0, 'запис PD позначений як сторінка 2 MiB');
  Check((Pd[0] and WSM_PAGING_LARGE_MASK) = 0, 'перша сторінка починається з 0');
  Check((Pd[1] and WSM_PAGING_LARGE_MASK) = 2 * MiB, 'друга сторінка починається з 2 MiB');

  { 9. Зіпсований запис Translate не приймає (мутація). }
  Saved := Pd[0];
  Pd[0] := Saved and not WSM_PAGING_PRESENT;
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'без біта PRESENT не перекладається');
  Pd[0] := Saved;
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'після відновлення запису перекладається');

  { 10. Вказівник і фізична адреса різні: записи містять фізичні адреси, а обхід
       користується зсувом. Це та сама арена, лише «зсунута» на Delta. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical - Delta,
    WSM_PAGING_WRITABLE), 'арена зі зсувом приймається');
  S := WsmPagingStats(P);
  Check(S.Delta = Delta, 'зсув обчислено з пари адрес');
  Check(S.Root = ArenaPhysical - Delta, 'корінь — фізична адреса, не вказівник');
  Check(WsmPagingRootPhysical(P) = ArenaPhysical - Delta, 'RootPhysical — фізична');
  Check(WsmPagingMapIdentity2MiB(P, 4 * MiB), '4 MiB відображаються зі зсувом');
  Pml4 := PQWord(Arena);
  Check((Pml4[0] and WSM_PAGING_ADDRESS_MASK) = ArenaPhysical - Delta + 4096,
    'PML4[0] містить фізичну адресу PDPT, а не вказівник');
  Pdpt := PQWord(PtrUInt(Pml4[0] and WSM_PAGING_ADDRESS_MASK) + Delta);
  Check((Pdpt[0] and WSM_PAGING_ADDRESS_MASK) = ArenaPhysical - Delta + 8192,
    'PDPT[0] містить фізичну адресу PD');
  Check(WsmPagingTranslate(P, 3 * MiB, Phys, PageBytes), 'переклад зі зсувом');
  Check(Phys = 3 * MiB, 'переклад зі зсувом тотожний');

  { 11. Арена вичерпується явною відмовою, а не мовчазним обрізанням. }
  Check(WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES, ArenaPhysical,
    WSM_PAGING_WRITABLE), 'мінімальна арена приймається (рівно три таблиці)');
  Check(P.Initialized, 'мінімальна арена дійсна');
  Check(not WsmPagingMapIdentity2MiB(P, GiB + 2 * MiB),
    'мінімальній арені бракує четвертої таблиці -> False');
  Check(not P.Initialized, 'після вичерпання структура недійсна');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'після вичерпання не перекладає');

  { 12. Повторна ініціалізація тієї самої арени чиста: старі записи не течуть. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE),
    'повторна ініціалізація');
  Check(WsmPagingStats(P).Tables = 1, 'після повторної ініціалізації лише PML4');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'старі записи не лишились');
  Check(WsmPagingMapIdentity2MiB(P, 2 * MiB), 'відображення після повторної ініціалізації');
  Check(WsmPagingTranslate(P, MiB, Phys, PageBytes), 'переклад після повторної ініціалізації');
  Check(Phys = MiB, 'переклад тотожний');

  { 13. Без біта запису — лише читання. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, 0), 'арена без права запису');
  Check(WsmPagingMapIdentity2MiB(P, 2 * MiB), 'відображення лише для читання');
  Pml4 := PQWord(Arena);
  B := (Pml4[0] and WSM_PAGING_WRITABLE) = 0;
  Check(B, 'записи без WSM_PAGING_WRITABLE лишаються лише для читання');
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'читання перекладається');
  Check(Phys = 0, 'читання тотожне');

  { 14. Арена з розподільника кадрів wsm.frames. }
  { Карта: пам'ять завантажувача з бітмапом, дві придатні області з розривом. }
  Check((QWord(PtrUInt(@Bits[0])) >= QWord($400000)) and
    (QWord(PtrUInt(@Bits[0])) + SizeOf(Bits) <= QWord($1000000)),
    'бітмап лежить у пам''яті завантажувача');
  SetRegion(@Map[0], 0, QWord($400000), QWord($1000000), 1);
  SetRegion(@Map[0], 1, QWord($1000000), QWord($2000000), 0);
  SetRegion(@Map[0], 2, QWord($3000000), QWord($4000000), 0);
  Ok := WsmFramesInit(F, @Map[0], 3, @Bits[0], SizeOf(Bits),
    QWord(PtrUInt(@Bits[0])), FrameError);
  Check(Ok, 'розподільник кадрів приймає карту');
  Check(FrameError = wfeNone, 'розподільник кадрів без помилки');
  Available := WsmFramesAvailable(F);
  Check(Available = 8192, 'придатних кадрів 8192');

  Check(not WsmPagingArenaFromFrames(F, 0, 0, BridgeArena, BridgePhysical, BridgeBytes),
    'нульова арена -> False');
  Check(WsmFramesAvailable(F) = Available, 'відмова не з''їла кадрів');
  Check(WsmPagingArenaFromFrames(F, 3, 0, BridgeArena, BridgePhysical, BridgeBytes),
    'арена з трьох кадрів');
  Check(BridgePhysical = QWord($1000000), 'арена починається з першого вільного кадру');
  Check(BridgeBytes = 3 * 4096, 'арена — три таблиці');
  Check(QWord(PtrUInt(BridgeArena)) = BridgePhysical, 'зсув 0: вказівник = фізична');
  Check(WsmFramesAvailable(F) = Available - 3, 'три кадри справді взяті');
  Check(WsmFramesFree(F, BridgePhysical), 'перший кадр арени повертається');
  Check(WsmFramesFree(F, BridgePhysical + 4096), 'другий кадр арени повертається');
  Check(WsmFramesFree(F, BridgePhysical + 2 * 4096), 'третій кадр арени повертається');
  Check(WsmFramesAvailable(F) = Available, 'усі кадри повернуто');

  { Розрив у карті: арена не може бути несуміжною, тож відмова й повернення. }
  Taken := 0;
  I := 0;
  while I < 4095 do
  begin
    Phys := 0;
    Check(WsmFramesAlloc(F, Phys), 'кадр видано під час підготовки розриву');
    Inc(Taken);
    Inc(I);
  end;
  Check(Taken = 4095, 'перша область майже вичерпана');
  Available := WsmFramesAvailable(F);
  Check(not WsmPagingArenaFromFrames(F, 3, 0, BridgeArena, BridgePhysical, BridgeBytes),
    'несуміжні кадри -> False');
  Check(WsmFramesAvailable(F) = Available, 'узяті кадри повернуто після відмови');
  Check(BridgeArena = nil, 'після відмови вказівник арени не виданий');

  { 15. Сторінки 1 GiB: увесь фізичний простір двома таблицями. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE),
    'арена для сторінок 1 GiB');
  Check(not WsmPagingMapIdentity1GiB(P, 0), 'межа 0 -> False');
  Check(not WsmPagingMapIdentity1GiB(P, GiB + 1), 'межа не кратна 1 GiB -> False');
  Check(P.Initialized, 'непридатна межа не зіпсувала структуру');
  Check(WsmPagingMapIdentity1GiB(P, 512 * GiB), '512 GiB відображаються');
  S := WsmPagingStats(P);
  Check(S.Tables = 2, 'PML4 + одна PDPT = 2 таблиці на 512 GiB');
  Check(S.MappedBytes = 512 * GiB, 'відображено 512 GiB');
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'адреса 0 перекладається');
  Check(Phys = 0, 'адреса 0 тотожна');
  Check(PageBytes = GiB, 'сторінка 1 GiB');
  Check(WsmPagingTranslate(P, GiB - 1, Phys, PageBytes), 'кінець першого гігабайта');
  Check(Phys = GiB - 1, 'кінець першого гігабайта тотожний');
  Check(WsmPagingTranslate(P, 4 * GiB + 5, Phys, PageBytes), 'адреса над 4 GiB');
  Check(Phys = 4 * GiB + 5, 'адреса над 4 GiB тотожна (MMIO BAR вище 4 GiB)');
  Check(WsmPagingTranslate(P, 512 * GiB - 1, Phys, PageBytes), 'останній байт 512 GiB');
  Check(Phys = 512 * GiB - 1, 'останній байт тотожний');
  Check(not WsmPagingTranslate(P, 512 * GiB, Phys, PageBytes), 'за межею не відображено');

  { 16. Перетин рівнів — явна відмова, а не псування таблиць. }
  Check(not WsmPagingMapIdentity2MiB(P, 4 * MiB), '2 MiB поверх 1 GiB -> False');
  Check(not P.Initialized, 'після перетину структура недійсна');
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE),
    'нова арена після перетину');
  Check(WsmPagingMapIdentity2MiB(P, 4 * MiB), 'спершу 2 MiB');
  Check(not WsmPagingMapIdentity1GiB(P, GiB), '1 GiB поверх 2 MiB -> False');
  Check(not P.Initialized, 'після зворотного перетину структура недійсна');

  { 17. Вичерпання арени на сторінках 1 GiB. }
  Check(WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES, ArenaPhysical,
    WSM_PAGING_WRITABLE), 'мінімальна арена для 1 GiB');
  Check(WsmPagingMapIdentity1GiB(P, 1024 * GiB), '1024 GiB = дві PDPT, рівно три таблиці');
  Check(WsmPagingStats(P).Tables = 3, 'таблиць три');
  Check(WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES, ArenaPhysical,
    WSM_PAGING_WRITABLE), 'мінімальна арена знову');
  Check(not WsmPagingMapIdentity1GiB(P, 2048 * GiB),
    '2048 GiB потребують п''яти таблиць -> False');
  Check(not P.Initialized, 'після вичерпання структура недійсна');

  { 17б. Той самий 2 MiB-діапазон на іншу фізичну адресу — перекриття, не повтор. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE),
    'арена для перевірки 2 MiB-перекриття');
  Check(WsmPagingMapIdentity2MiB(P, 4 * MiB), '4 MiB тотожно');
  Pd := PQWord(PtrUInt(PQWord(PtrUInt(PQWord(Arena)[0] and
    WSM_PAGING_ADDRESS_MASK))[0] and WSM_PAGING_ADDRESS_MASK));
  Saved := Pd[0];
  Pd[0] := (Saved and not WSM_PAGING_LARGE_MASK) or (2 * MiB);
  Check(not WsmPagingMapIdentity2MiB(P, 4 * MiB),
    'той самий 2 MiB-діапазон на іншу фізичну адресу -> False');
  Check(not P.Initialized, 'після 2 MiB-перекриття структура недійсна');
  Pd[0] := Saved;

  { 18. Вікно 1 GiB-сторінок із довільною віртуальною базою: так ядро, скомпоноване
       на 0xffffffff80000000, опише свій образ і вікно фізичної пам'яті. }
  HugeBase := QWord($FFFFFFFF80000000);  { та сама вища половина, що в linker.ld }
  Check(WsmPagingInit(P, Arena, ArenaBytes, ArenaPhysical, WSM_PAGING_WRITABLE),
    'арена для вікна');
  Check(not WsmPagingMapWindow1GiB(P, HugeBase, 4 * GiB, 8 * GiB),
    'вікно виходить за верхню межу адрес -> False');
  Check(P.Initialized, 'відмова за межу не зіпсувала структуру');
  Check(not WsmPagingMapWindow1GiB(P, HugeBase + 1, 4 * GiB, 2 * GiB),
    'віртуальна база не кратна 1 GiB -> False');
  Check(not WsmPagingMapWindow1GiB(P, 0, 3 * GiB + 1, 4 * GiB),
    'фізична база не кратна 1 GiB -> False');
  Check(not WsmPagingMapWindow1GiB(P, 0, 0, 4 * GiB + 1),
    'межа не кратна 1 GiB -> False');
  Check(P.Initialized, 'непридатні аргументи не зіпсували структуру');

  Check(WsmPagingMapWindow1GiB(P, HugeBase, 4 * GiB, 2 * GiB),
    'вікно образу: вища половина -> фізичні 4 GiB');
  Check(WsmPagingTranslate(P, HugeBase, Phys, PageBytes), 'початок вікна перекладається');
  Check(Phys = 4 * GiB, 'початок вікна веде на фізичні 4 GiB');
  Check(PageBytes = GiB, 'сторінка вікна 1 GiB');
  Check(WsmPagingTranslate(P, HugeBase + GiB + 7, Phys, PageBytes),
    'другий гігабайт вікна перекладається');
  Check(Phys = 5 * GiB + 7, 'другий гігабайт веде на фізичні 5 GiB');
  Check(WsmPagingTranslate(P, HugeBase + 2 * GiB - 1, Phys, PageBytes), 'кінець вікна');
  Check(Phys = 6 * GiB - 1, 'кінець вікна тотожний фізичному');
  Check(not WsmPagingTranslate(P, HugeBase + 2 * GiB, Phys, PageBytes), 'за вікном не відображено');
  Check(not WsmPagingTranslate(P, HugeBase - 1, Phys, PageBytes), 'перед вікном не відображено');
  Check(WsmPagingStats(P).MappedBytes = 2 * GiB, 'у вікні образу рівно 2 GiB');

  { Вікно фізичної пам'яті за зсувом завантажувача — окремий PML4-запис. }
  Check(WsmPagingMapWindow1GiB(P, QWord($FFFF800000000000), 0, 8 * GiB),
    'вікно фізичної пам''яті за зсувом');
  Check(WsmPagingTranslate(P, QWord($FFFF800000000000) + GiB, Phys, PageBytes),
    'адреса у вікні фізичної пам''яті');
  Check(Phys = GiB, 'вікно фізичної пам''яті веде на ту саму фізичну адресу');
  Check(WsmPagingStats(P).Tables = 3, 'PML4 + дві PDPT = 3 таблиці');

  { Повторне відображення того самого — не помилка, іншої фізичної адреси — помилка. }
  Check(WsmPagingMapWindow1GiB(P, HugeBase, 4 * GiB, 2 * GiB),
    'повторне те саме відображення приймається');
  Check(WsmPagingStats(P).MappedBytes = 10 * GiB, 'повтор не додав байтів');
  Check(not WsmPagingMapWindow1GiB(P, HugeBase, 32 * GiB, GiB),
    'той самий гігабайт на іншу фізичну адресу -> False');
  Check(not P.Initialized, 'після перекриття структура недійсна');

  if Failures = 0 then
  begin
    WriteLn('WSM-K2 PAGING SELFTEST PASS');
    Halt(0);
  end;
  WriteLn('WSM-K2 PAGING SELFTEST FAIL count=', Failures);
  Halt(1);
end.
