{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Рідна роздільність монітора з EDID: перший детальний опис таймінгу базового
  блоку. Чиста функція: ні прошивки, ні пам'яті ядра. Використовує її лише
  завантажувач. }
unit wsm.edid;

{$mode fpc}{$modeswitch out}{$modeswitch result}
{$CODEPAGE UTF8}

interface

{ False, коли блок короткий, зіпсований або не містить детального таймінгу:
  тоді роздільність не вгадуємо. }
function EdidNative(Data: PByte; Size: PtrUInt; out W, H: LongWord): Boolean;

implementation

function EdidNative(Data: PByte; Size: PtrUInt; out W, H: LongWord): Boolean;
const
  BlockBytes = 128;
  FirstTiming = 54;
var
  I: LongInt;
  Sum: LongWord;
begin
  Result := False;
  W := 0;
  H := 0;
  if (Data = nil) or (Size < BlockBytes) then
    Exit;
  if (Data[0] <> 0) or (Data[7] <> 0) then
    Exit;
  for I := 1 to 6 do
    if Data[I] <> $FF then
      Exit;
  Sum := 0;
  for I := 0 to BlockBytes - 1 do
    Inc(Sum, Data[I]);
  if (Sum and $FF) <> 0 then
    Exit;
  { Нульова піксельна частота означає, що це не таймінг, а текстовий опис. }
  if (Data[FirstTiming] = 0) and (Data[FirstTiming + 1] = 0) then
    Exit;
  W := Data[FirstTiming + 2] or (LongWord(Data[FirstTiming + 4] and $F0) shl 4);
  H := Data[FirstTiming + 5] or (LongWord(Data[FirstTiming + 7] and $F0) shl 4);
  Result := (W > 0) and (H > 0);
end;

end.
