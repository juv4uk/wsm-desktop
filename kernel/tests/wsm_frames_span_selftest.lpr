{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест суміжних серій фізичних кадрів (wsm.frames): те, що потрібно DMA-кільцям
  і таблицям сторінок, які зв'язуються лінійно. Карта й бітмап будуються в пам'яті
  програми, дисків і мережі не торкаємось. }
program wsm_frames_span_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.frames;

const
  RegionBytes = 24;
  FrameBytes = 4096;
  MiB = QWord(1024) * 1024;
  { Дві придатні області по 4 MiB із розривом між ними. }
  LowBase = QWord($1000000);
  LowEnd = QWord($1400000);
  HighBase = QWord($2000000);
  HighEnd = QWord($2400000);
  RegionFrames = 1024;

var
  Failures: LongInt;
  Map: array[0..RegionBytes * 3 - 1] of Byte;
  Bits: array[0..4095] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure PutU32(Buf: PByte; Offset: PtrUInt; V: LongWord);
begin
  Move(V, (Buf + Offset)^, 4);
end;

procedure PutU64(Buf: PByte; Offset: PtrUInt; V: QWord);
begin
  Move(V, (Buf + Offset)^, 8);
end;

procedure SetRegion(Buf: PByte; Index: LongInt; First, Last: QWord; Kind: LongWord);
var
  R: PByte;
begin
  R := Buf + PtrUInt(Index) * RegionBytes;
  PutU64(R, 0, First);
  PutU64(R, 8, Last);
  PutU32(R, 16, Kind);
end;

var
  F: TWsmFrames;
  FrameError: TWsmFramesError;
  Physical, Available, Low, High: QWord;
  Ok, Freed: Boolean;

begin
  Failures := 0;

  { 1. Карта: пам'ять завантажувача з бітмапом, дві придатні області, розрив. }
  Check((QWord(PtrUInt(@Bits[0])) >= QWord($400000)) and
    (QWord(PtrUInt(@Bits[0])) + SizeOf(Bits) <= QWord($1000000)),
    'бітмап лежить у пам''яті завантажувача');
  SetRegion(@Map[0], 0, QWord($400000), QWord($1000000), 1);
  SetRegion(@Map[0], 1, LowBase, LowEnd, 0);
  SetRegion(@Map[0], 2, HighBase, HighEnd, 0);
  Ok := WsmFramesInit(F, @Map[0], 3, @Bits[0], SizeOf(Bits),
    QWord(PtrUInt(@Bits[0])), FrameError);
  Check(Ok, 'карта приймається');
  Check(FrameError = wfeNone, 'без помилки');
  Available := WsmFramesAvailable(F);
  Check(Available = 2 * RegionFrames, 'придатних кадрів 2048');

  { 2. Скільки вільних під стелею. }
  Low := WsmFramesAvailableBelow(F, HighBase);
  High := WsmFramesAvailableBelow(F, 0);
  Check(Low = RegionFrames, 'під стелею 32 MiB лише нижня область');
  Check(High = 2 * RegionFrames, 'без стелі — обидві області');
  Check(WsmFramesAvailableBelow(F, LowBase) = 0, 'стеля на самій базі -> 0');
  Check(WsmFramesAvailableBelow(F, LowBase + 3 * FrameBytes) = 3,
    'стеля на три кадри -> 3');

  { 3. Серія з трьох кадрів під стелею. }
  Check(WsmFramesAllocSpan(F, 3, HighBase, Physical), 'серія з трьох кадрів');
  Check(Physical = LowBase, 'серія починається з першого вільного кадру');
  Check(WsmFramesAvailable(F) = Available - 3, 'три кадри справді взяті');
  Check(WsmFramesAvailableBelow(F, HighBase) = RegionFrames - 3,
    'лічильник під стелею зменшився на три');
  Check(not WsmFramesFreeSpan(F, Physical, 4),
    'серія більша за взяте не звільняється (усе-або-нічого)');
  Check(WsmFramesAvailable(F) = Available - 3, 'невдале звільнення нічого не змінило');
  Check(WsmFramesFreeSpan(F, Physical, 3), 'серія звільняється цілком');
  Check(WsmFramesAvailable(F) = Available, 'усі кадри повернуто');

  { 4. Суміжність: серія більша за область не складається через розрив. }
  Check(not WsmFramesAllocSpan(F, RegionFrames + 1, 0, Physical),
    'серія через розрив карти -> False');
  Check(Physical = 0, 'після відмови фізична адреса 0');
  Check(WsmFramesAvailable(F) = Available, 'відмова не з''їла жодного кадру');

  { 5. Стеля справді обмежує: усе, що нижче, вичерпується. }
  Check(WsmFramesAllocSpan(F, RegionFrames, HighBase, Physical), 'уся нижня область');
  Check(Physical = LowBase, 'нижня область починається з бази');
  Check(WsmFramesAvailableBelow(F, HighBase) = 0, 'під стелею вільного немає');
  Check(not WsmFramesAllocSpan(F, 1, HighBase, Physical),
    'під стелею не лишилось нічого -> False');
  Check(WsmFramesAllocSpan(F, 1, 0, Physical), 'без стелі кадр є');
  Check(Physical = HighBase, 'без стелі видається верхня область');
  Check(WsmFramesFreeSpan(F, Physical, 1), 'кадр верхньої області звільняється');

  { 6. Усе-або-нічого для звільнення: чужий кадр усередині серії. }
  Check(WsmFramesFreeSpan(F, LowBase, 2), 'перші два кадри звільняються');
  Check(not WsmFramesFreeSpan(F, LowBase, 3),
    'серія, що містить уже вільний кадр, не звільняється');
  Check(WsmFramesAvailableBelow(F, HighBase) = 2, 'лічильник не змінився');
  Check(WsmFramesFreeSpan(F, LowBase + 2 * FrameBytes, RegionFrames - 2),
    'решта нижньої області звільняється');
  Check(WsmFramesAvailable(F) = Available, 'усе повернуто');

  { 7. Некоректні аргументи — відмова без змін. }
  Check(not WsmFramesAllocSpan(F, 0, 0, Physical), 'нульова серія -> False');
  Check(not WsmFramesAllocSpan(F, Available + 1, 0, Physical),
    'серія більша за вільне -> False');
  Check(not WsmFramesAllocSpan(F, 1, LowBase, Physical),
    'стеля на базі -> False (кадр 0 зарезервований)');
  Check(not WsmFramesFreeSpan(F, LowBase + 1, 1), 'невирівняна адреса -> False');
  Check(not WsmFramesFreeSpan(F, 0, 1), 'кадр 0 не звільняється');
  Check(not WsmFramesFreeSpan(F, HighEnd, 1), 'адреса за картою -> False');
  Check(not WsmFramesFreeSpan(F, LowBase, 0), 'нульова серія не звільняється');
  Check(WsmFramesAvailable(F) = Available, 'усі відмови не змінили лічильник');

  { 8. Повторне звільнення не проходить мовчки. }
  Check(WsmFramesAllocSpan(F, 2, 0, Physical), 'серія з двох кадрів');
  Freed := WsmFramesFreeSpan(F, Physical, 2);
  Check(Freed, 'серія звільнена');
  Check(not WsmFramesFreeSpan(F, Physical, 2), 'повторне звільнення -> False');
  Check(WsmFramesAvailable(F) = Available, 'лічильник після повторного звільнення');

  if Failures = 0 then
  begin
    WriteLn('WSM-K2 FRAMES SPAN SELFTEST PASS');
    Halt(0);
  end;
  WriteLn('WSM-K2 FRAMES SPAN SELFTEST FAIL count=', Failures);
  Halt(1);
end.
