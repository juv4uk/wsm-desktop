{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фізичного розподільника: лише буфери в пам'яті, без пристроїв і дисків. }
program wsm_frames_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.frames, wsm.memmap;

const
  RegionBytes = WSM_MEMMAP_REGION_BYTES;

var
  Checks, Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if Cond then
    WriteLn('PASS ', What)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure PutU64(Buf: PByte; Offset: PtrUInt; Value: QWord);
begin
  Move(Value, (Buf + Offset)^, SizeOf(Value));
end;

procedure PutU32(Buf: PByte; Offset: PtrUInt; Value: LongWord);
begin
  Move(Value, (Buf + Offset)^, SizeOf(Value));
end;

procedure SetRegion(Buf: PByte; Index: LongInt;
  First, Last: QWord; Kind: LongWord);
var
  R: PByte;
begin
  R := Buf + PtrUInt(Index) * RegionBytes;
  PutU64(R, 0, First);
  PutU64(R, 8, Last);
  PutU32(R, 16, Kind);
end;

procedure BaseMap(Buf: PByte);
begin
  { Навмисно не за адресним порядком:
    usable [0xA000,0xDFFF), bootloader [0x9000,0xA000),
    reserved [0,0x1000), usable [0x1000,0x9000). }
  SetRegion(Buf, 0, $A000, $DFFF, 0);
  SetRegion(Buf, 1, $9000, $A000, 1);
  SetRegion(Buf, 2, $0000, $1000, 2);
  SetRegion(Buf, 3, $1000, $9000, 0);
end;

procedure TestQueryAndAllocation;
const
  Expected: array[0..10] of QWord = (
    $1000, $2000, $3000, $4000, $5000, $6000,
    $7000, $8000, $A000, $B000, $C000
  );
var
  Map: array[0..RegionBytes * 4 - 1] of Byte;
  Bitmap: array[0..15] of Byte;
  Frames: TWsmFrames;
  RequiredBytes, FrameCount, Address: QWord;
  Error: TWsmFramesError;
  I: LongInt;
  Ok: Boolean;
begin
  BaseMap(@Map[0]);
  FillChar(Bitmap, SizeOf(Bitmap), $A5);

  Ok := WsmFramesBitmapRequiredBytes(@Map[0], 4,
    RequiredBytes, FrameCount, Error);
  Check(Ok and (Error = wfeNone), 'розмір bitmap обчислюється для несортованої карти');
  Check((RequiredBytes = 4) and (FrameCount = 13),
    'два біти на кожен фрейм, нульовий фрейм зарезервований');

  Ok := WsmFramesInit(Frames, @Map[0], 4, @Bitmap[0],
    SizeOf(Bitmap), $9000, Error);
  Check(Ok and (Error = wfeNone) and Frames.Ready,
    'bitmap приймається лише в пам’яті завантажувача');
  Check((Frames.FrameCount = 13) and (WsmFramesAvailable(Frames) = 11),
    'вільні лише повні сторінки з областей kind=0');
  Check((Bitmap[0] and 3) = 0,
    'фізичний фрейм нуль лишається зарезервованим');

  for I := 0 to High(Expected) do
  begin
    Ok := WsmFramesAlloc(Frames, Address);
    Check(Ok and (Address = Expected[I]),
      'виділяється очікуваний фрейм #' + IntToStr(I + 1));
  end;
  Check(WsmFramesAvailable(Frames) = 0, 'лічильник вільних фреймів доходить до нуля');
  Ok := WsmFramesAlloc(Frames, Address);
  Check((not Ok) and (Address = 0), 'вичерпання повертає відмову й нульову адресу');

  Check(not WsmFramesFree(Frames, 0), 'нульовий фрейм не звільняється');
  Check(not WsmFramesFree(Frames, $9000), 'зарезервований фрейм bitmap не звільняється');
  Check(not WsmFramesFree(Frames, $1001), 'невирівняна адреса не звільняється');
  Check(not WsmFramesFree(Frames, $D000), 'адреса поза межею карти не звільняється');

  Check(WsmFramesFree(Frames, $4000), 'виділений фрейм звільняється');
  Check(WsmFramesAvailable(Frames) = 1, 'лічильник збільшується після звільнення');
  Check(not WsmFramesFree(Frames, $4000), 'подвійне звільнення відхиляється');
  Ok := WsmFramesAlloc(Frames, Address);
  Check(Ok and (Address = $4000), 'звільнений фрейм повторно використовується');
  Check(WsmFramesFree(Frames, $4000), 'повторно виділений фрейм знову звільняється');
end;

procedure TestPartialPages;
var
  Map: array[0..RegionBytes * 4 - 1] of Byte;
  Bitmap: array[0..7] of Byte;
  Frames: TWsmFrames;
  Address: QWord;
  Error: TWsmFramesError;
  I: LongInt;
  Ok: Boolean;
begin
  { Часткові крайні сторінки не стають доступними:
    [0x1100,0x8FFF) дає тільки повні сторінки 0x2000..0x7FFF. }
  SetRegion(@Map[0], 0, $9000, $A000, 1);
  SetRegion(@Map[0], 1, $1100, $8FFF, 0);
  SetRegion(@Map[0], 2, $0000, $1100, 2);
  SetRegion(@Map[0], 3, $8FFF, $9000, 2);

  Ok := WsmFramesInit(Frames, @Map[0], 4, @Bitmap[0],
    SizeOf(Bitmap), $9000, Error);
  Check(Ok and (Error = wfeNone), 'часткова карта пам’яті приймається');
  Check(WsmFramesAvailable(Frames) = 6,
    'неповні сторінки на краях не видаються');

  for I := 2 to 7 do
  begin
    Ok := WsmFramesAlloc(Frames, Address);
    Check(Ok and (Address = QWord(I) * WSM_FRAME_BYTES),
      'не видається частково покрита сторінка #' + IntToStr(I));
  end;
  Check(not WsmFramesAlloc(Frames, Address),
    'після шести повних сторінок інших вільних немає');
  Check(not WsmFramesFree(Frames, $1000), 'часткова початкова сторінка зарезервована');
  Check(not WsmFramesFree(Frames, $8000), 'часткова кінцева сторінка зарезервована');
end;

procedure TestFailClosed;
var
  Map: array[0..RegionBytes * 5 - 1] of Byte;
  Bitmap: array[0..15] of Byte;
  Frames: TWsmFrames;
  RequiredBytes, FrameCount: QWord;
  Error: TWsmFramesError;
  Ok: Boolean;
begin
  BaseMap(@Map[0]);
  FillChar(Bitmap, SizeOf(Bitmap), $A5);

  Ok := WsmFramesInit(Frames, @Map[0], 4, @Bitmap[0], 3, $9000, Error);
  Check((not Ok) and (Error = wfeBitmapTooSmall),
    'замалий bitmap відхиляється');
  Check((Bitmap[0] = $A5) and (not Frames.Ready),
    'помилкова ініціалізація не змінює bitmap');

  Ok := WsmFramesInit(Frames, @Map[0], 4, @Bitmap[0],
    SizeOf(Bitmap), $1000, Error);
  Check((not Ok) and (Error = wfeBitmapNotReserved),
    'bitmap у вільній пам’яті не приймається');

  Ok := WsmFramesInit(Frames, @Map[0], 4, @Bitmap[0],
    SizeOf(Bitmap), High(QWord) - 2, Error);
  Check((not Ok) and (Error = wfeAddressOverflow),
    'переповнення фізичної адреси bitmap відхиляється');

  SetRegion(@Map[0], 4, $8000, $A000, 2);
  Ok := WsmFramesBitmapRequiredBytes(@Map[0], 5,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeOverlappingRegions),
    'перетин областей різного типу відхиляється');

  SetRegion(@Map[0], 0, $5000, $1000, 0);
  Ok := WsmFramesBitmapRequiredBytes(@Map[0], 1,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeInvalidMap),
    'кінець перед початком відхиляється');

  SetRegion(@Map[0], 0, $0000, $1000, 1);
  SetRegion(@Map[0], 1, $1000, $2000, 2);
  SetRegion(@Map[0], 2, $2000, $3000, 3);
  SetRegion(@Map[0], 3, $3000, $4000, 1);
  Ok := WsmFramesBitmapRequiredBytes(@Map[0], 4,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeNoUsableFrames),
    'карта без повних kind=0 сторінок не має вільних фреймів');

  Ok := WsmFramesBitmapRequiredBytes(nil, 1,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeInvalidMap), 'nil карта відхиляється');
  Ok := WsmFramesBitmapRequiredBytes(@Map[0], 0,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeInvalidMap), 'нуль областей відхиляється');
  Ok := WsmFramesBitmapRequiredBytes(@Map[0], WSM_MEMMAP_MAX_REGIONS + 1,
    RequiredBytes, FrameCount, Error);
  Check((not Ok) and (Error = wfeInvalidMap), 'забагато областей відхиляється');
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM physical frame allocator self-test');
  TestQueryAndAllocation;
  TestPartialPages;
  TestFailClosed;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_FRAMES_SELFTEST_OK');
end.
