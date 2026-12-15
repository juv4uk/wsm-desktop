{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Піксельні знаки дій WSM: 12 власних монохромних спрайтів 32x32.
  Старший біт відповідає лівому пікселю рядка; прозорий фон не змінюється.
  Малюнки самостійні й не залежать від шрифту або зовнішньої бібліотеки.
}
unit vy_action_symbols;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  ActionSymbolSize = 32;
  ActionSymbolCount = 12;
  ActionOpen = 0;
  ActionSave = 1;
  ActionSearch = 2;
  ActionConfirm = 3;
  ActionCancel = 4;
  ActionAdd = 5;
  ActionRemove = 6;
  ActionRefresh = 7;
  ActionHelp = 8;
  ActionBack = 9;
  ActionNext = 10;
  ActionHome = 11;

function ActionSymbolName(Symbol: LongInt): string;
{ Чи зафарбований піксель (X,Y); хибний результат для невідомого знака або координат. }
function ActionSymbolPixel(Symbol, X, Y: LongInt): Boolean;
function ActionSymbolInkCount(Symbol: LongInt): LongInt;
procedure DrawActionSymbol(var F: TFrame; X, Y, Symbol: LongInt; Inverse: Boolean);

implementation

const
  ActionNames: array[0..ActionSymbolCount - 1] of string[31] = (
    'Відкрити', 'Зберегти', 'Пошук', 'Підтвердити', 'Скасувати', 'Додати',
    'Вилучити', 'Оновити', 'Довідка', 'Назад', 'Далі', 'Оселя'
  );
  { 32 біти на рядок: старший біт це X=0. Нульові біти прозорі. }
  ActionArt: array[0..ActionSymbolCount - 1, 0..ActionSymbolSize - 1] of LongWord = (
    ( { Відкрити }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $1FFC0000,
      $1FFE0000,
      $1FFF0000,
      $1FFFFFF8,
      $1FFFFFF8,
      $1FFFFFF8,
      $18000038,
      $18000038,
      $18000078,
      $18000078,
      $18000078,
      $18000078,
      $180000F8,
      $180000F8,
      $1FFFFFF8,
      $1FFFFFF8,
      $1FFFFFF8,
      $1FFFFFF8,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Зберегти }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $0001E000,
      $00F9EF80,
      $007DFF00,
      $003FFE00,
      $001FFC00,
      $000FF800,
      $0007F000,
      $0003E000,
      $0FE1C3F8,
      $1FE083FC,
      $1FE003FC,
      $1C00001C,
      $1C00001C,
      $1FFFFFFC,
      $1FFFFFFC,
      $0FFFFFF8,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Пошук }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $001F0000,
      $007FC000,
      $01FFF000,
      $03E0F800,
      $03803800,
      $07001C00,
      $07001C00,
      $0E000E00,
      $0E000E00,
      $0E000E00,
      $0E000E00,
      $0E000E00,
      $07001C00,
      $07001C00,
      $03803800,
      $03E0FC00,
      $01FFFE00,
      $007FDF00,
      $001F0F80,
      $000007C0,
      $000003E0,
      $000001F0,
      $000000F8,
      $0000007C,
      $00000038,
      $00000010,
      $00000000,
      $00000000
    ),
    ( { Підтвердити }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000010,
      $00000038,
      $0000007C,
      $000000F8,
      $000001F0,
      $000001E0,
      $000003C0,
      $000007C0,
      $00000F80,
      $00001F00,
      $04003E00,
      $0E007C00,
      $1F00F800,
      $0F81F000,
      $07C1E000,
      $03E3C000,
      $01F7C000,
      $00FF8000,
      $007F0000,
      $003E0000,
      $001C0000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Скасувати }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00800080,
      $01C001C0,
      $03E003E0,
      $01F007C0,
      $00F80F80,
      $007C1F00,
      $003E3E00,
      $001F7C00,
      $000FF800,
      $0007F000,
      $0003E000,
      $0007F000,
      $000FF800,
      $001F7C00,
      $003E3E00,
      $007C1F00,
      $00F80F80,
      $01F007C0,
      $03E003E0,
      $01C001C0,
      $00800080,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Додати }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $0007E000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Вилучити }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $0FFFFFF0,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Оновити }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000800,
      $0007EF80,
      $001FFFF8,
      $007FFFF8,
      $00F81FF0,
      $01E01FF0,
      $01C000E0,
      $038000E0,
      $03800040,
      $07000040,
      $07000000,
      $07000000,
      $07000000,
      $07000000,
      $07000000,
      $03800000,
      $03800000,
      $01C00000,
      $01E00600,
      $00F81F00,
      $007FFE00,
      $001FF800,
      $0007E000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Довідка }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $0007F000,
      $001FFC00,
      $003FFE00,
      $007FFF00,
      $00FC1F80,
      $00F00780,
      $01F007C0,
      $00600380,
      $00000F80,
      $00001FC0,
      $00007F80,
      $0000FE00,
      $00007C00,
      $0000F000,
      $0000F000,
      $0000E000,
      $0001E000,
      $0001E000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $0001C000,
      $00022000,
      $00022000,
      $00022000,
      $0001C000,
      $00000000
    ),
    ( { Назад }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00080000,
      $001C0000,
      $003E0000,
      $007C0000,
      $00F80000,
      $00F00000,
      $01E00000,
      $03C00000,
      $07C00000,
      $0F800000,
      $1FFFFFF8,
      $0FFFFFF8,
      $1FFFFFF8,
      $0FFFFFF8,
      $07C00000,
      $03C00000,
      $01E00000,
      $00F00000,
      $00F80000,
      $007C0000,
      $003E0000,
      $001C0000,
      $00080000,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Далі }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00000800,
      $00001C00,
      $00003E00,
      $00001F00,
      $00000F80,
      $00000780,
      $000003C0,
      $000001E0,
      $000001F0,
      $000000F8,
      $0FFFFFFC,
      $0FFFFFF8,
      $0FFFFFFC,
      $0FFFFFF8,
      $000001F0,
      $000001E0,
      $000003C0,
      $00000780,
      $00000F80,
      $00001F00,
      $00003E00,
      $00001C00,
      $00000800,
      $00000000,
      $00000000,
      $00000000,
      $00000000
    ),
    ( { Оселя }
      $00000000,
      $00000000,
      $00000000,
      $00000000,
      $00008000,
      $0001C000,
      $0003E000,
      $000FF800,
      $001FFC00,
      $003FFE00,
      $007FFF00,
      $00FF7F80,
      $01FC1FC0,
      $07F80FF0,
      $0FF007F8,
      $1FE003FC,
      $0FFFFFF8,
      $07FFFFF0,
      $03FFFFE0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $01F80FC0,
      $00000000,
      $00000000,
      $00000000
    )
  );

function ActionSymbolName(Symbol: LongInt): string;
begin
  if (Symbol < 0) or (Symbol >= ActionSymbolCount) then
    Exit('');
  Result := ActionNames[Symbol];
end;

function ActionSymbolPixel(Symbol, X, Y: LongInt): Boolean;
begin
  Result := False;
  if (Symbol < 0) or (Symbol >= ActionSymbolCount) or
     (X < 0) or (X >= ActionSymbolSize) or
     (Y < 0) or (Y >= ActionSymbolSize) then
    Exit;
  Result := (ActionArt[Symbol, Y] and (LongWord(1) shl (31 - X))) <> 0;
end;

function ActionSymbolInkCount(Symbol: LongInt): LongInt;
var
  Row, Col: LongInt;
begin
  Result := 0;
  if (Symbol < 0) or (Symbol >= ActionSymbolCount) then
    Exit;
  for Row := 0 to ActionSymbolSize - 1 do
    for Col := 0 to ActionSymbolSize - 1 do
      if ActionSymbolPixel(Symbol, Col, Row) then
        Inc(Result);
end;

procedure DrawActionSymbol(var F: TFrame; X, Y, Symbol: LongInt; Inverse: Boolean);
var
  Row, Col: LongInt;
begin
  if (Symbol < 0) or (Symbol >= ActionSymbolCount) then
    Exit;
  for Row := 0 to ActionSymbolSize - 1 do
    for Col := 0 to ActionSymbolSize - 1 do
      if ActionSymbolPixel(Symbol, Col, Row) then
        FrameSet(F, X + Col, Y + Row, not Inverse);
end;

end.
