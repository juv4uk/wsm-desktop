{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.paging: тотожні таблиці сторінок ядра x86_64 у пам'яті програми.
  Нічого не вмикає, CR3 не пише, пристроїв не торкається. Перевіряє, що збудовані
  записи справді ведуть на ту саму фізичну адресу, що арена вичерпується явною
  відмовою, і що зіпсований запис Translate не приймає. }
program wsm_paging_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.paging;

const
  RawBytes = 64 * 1024;
  MiB = QWord(1024) * 1024;
  GiB = QWord(1024) * 1024 * 1024;

var
  Failures: LongInt;
  Raw: array[0..RawBytes - 1] of Byte;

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

var
  P: TWsmPaging;
  S: TWsmPagingStats;
  Arena: PByte;
  ArenaBytes: PtrUInt;
  Phys, PageBytes, Back: QWord;
  R, B: Boolean;
  Pml4, Pdpt, Pd: PQWord;
  Saved: QWord;

begin
  Failures := 0;
  Arena := PByte(AlignUp(PtrUInt(@Raw[0]), 4096));
  ArenaBytes := RawBytes - PtrUInt(Arena - PByte(@Raw[0]));

  { 1. Непридатна арена — явна відмова. }
  Check(not WsmPagingInit(P, nil, ArenaBytes, WSM_PAGING_WRITABLE), 'nil арена -> False');
  Check(not WsmPagingInit(P, Arena + 1, ArenaBytes - 1, WSM_PAGING_WRITABLE),
    'невирівняна арена -> False');
  Check(not WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES - 1,
    WSM_PAGING_WRITABLE), 'замала арена -> False');
  Check(not P.Initialized, 'після відмови структура недійсна');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'недійсна структура не перекладає');

  { 2. Порожні таблиці: корінь у арені, одна таблиця. }
  R := WsmPagingInit(P, Arena, ArenaBytes, WSM_PAGING_WRITABLE);
  Check(R, 'арена приймається');
  S := WsmPagingStats(P);
  Check(S.Tables = 1, 'спочатку лише PML4');
  Check(S.Root = QWord(PtrUInt(Arena)), 'корінь = початок арени');
  Check(WsmPagingRootPhysical(P) = QWord(PtrUInt(Arena)), 'фізична адреса кореня');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'порожні таблиці нічого не перекладають');

  { 3. Нульова межа — відмова, а не порожнє відображення. }
  Check(not WsmPagingMapIdentity2MiB(P, 0), 'межа 0 -> False');

  { 4. Тотожне відображення 8 MiB. }
  R := WsmPagingMapIdentity2MiB(P, 8 * MiB);
  Check(R, '8 MiB відображаються');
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
  Check(QWord(PtrUInt(Pdpt)) = QWord(PtrUInt(Arena)) + 4096, 'PDPT одразу за PML4');
  Pd := PQWord(PtrUInt(Pdpt[0] and WSM_PAGING_ADDRESS_MASK));
  Check(QWord(PtrUInt(Pd)) = QWord(PtrUInt(Arena)) + 8192, 'PD одразу за PDPT');
  Check(Pd[0] and WSM_PAGING_LARGE <> 0, 'запис PD позначений як сторінка 2 MiB');
  Check((Pd[0] and WSM_PAGING_LARGE_MASK) = 0, 'перша сторінка починається з 0');
  Check((Pd[1] and WSM_PAGING_LARGE_MASK) = 2 * MiB, 'друга сторінка починається з 2 MiB');
  Check((Pd[0] and WSM_PAGING_ADDRESS_MASK) = 0, 'адреса першої сторінки = 0');

  { 9. Зіпсований запис Translate не приймає (мутація). }
  Saved := Pd[0];
  Pd[0] := Saved and not WSM_PAGING_PRESENT;
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'без біта PRESENT не перекладається');
  Pd[0] := Saved;
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'після відновлення запису перекладається');

  { 10. Арена вичерпується явною відмовою, а не мовчазним обрізанням. }
  Check(WsmPagingInit(P, Arena, WSM_PAGING_MIN_ARENA_BYTES,
    WSM_PAGING_WRITABLE), 'мінімальна арена приймається (рівно три таблиці)');
  Check(P.Initialized, 'мінімальна арена дійсна');
  Check(not WsmPagingMapIdentity2MiB(P, GiB + 2 * MiB),
    'мінімальній арені бракує четвертої таблиці -> False');
  Check(not P.Initialized, 'після вичерпання структура недійсна');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'після вичерпання не перекладає');

  { 11. Повторна ініціалізація тієї самої арени чиста: старі записи не течуть. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, WSM_PAGING_WRITABLE), 'повторна ініціалізація');
  Check(WsmPagingStats(P).Tables = 1, 'після повторної ініціалізації лише PML4');
  Check(not WsmPagingTranslate(P, 0, Phys, PageBytes), 'старі записи не лишились');
  Check(WsmPagingMapIdentity2MiB(P, 2 * MiB), 'відображення після повторної ініціалізації');
  Check(WsmPagingTranslate(P, MiB, Phys, PageBytes), 'переклад після повторної ініціалізації');
  Check(Phys = MiB, 'переклад тотожний');

  { 12. Без біта запису — лише читання. }
  Check(WsmPagingInit(P, Arena, ArenaBytes, 0), 'арена без права запису');
  Check(WsmPagingMapIdentity2MiB(P, 2 * MiB), 'відображення лише для читання');
  Pml4 := PQWord(Arena);
  B := (Pml4[0] and WSM_PAGING_WRITABLE) = 0;
  Check(B, 'записи без WSM_PAGING_WRITABLE лишаються лише для читання');
  Check(WsmPagingTranslate(P, 0, Phys, PageBytes), 'читання перекладається');
  Check(Phys = 0, 'читання тотожне');

  if Failures = 0 then
  begin
    WriteLn('WSM-K2 PAGING SELFTEST PASS');
    Halt(0);
  end;
  WriteLn('WSM-K2 PAGING SELFTEST FAIL count=', Failures);
  Halt(1);
end.
