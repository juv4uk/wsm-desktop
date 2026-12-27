{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Нетипізована стала-ShortString (`const Tag = '...'`) як аргумент `PAnsiChar`:
  FPC перетворює її неявно й передає вказівник на ПЕРШИЙ ЗНАК блока (адреса
  блока + 1, байт довжини пропущено). Змінну ShortString FPC у такий
  параметр не приймає - її стереже refuse_shortstring_var_pchar_arg.

  Стіна: kernel/src/wsm.kernel_virtio.pas:173
  `StartsWith(Payload, Len, ScratchTag)` зі `ScratchTag = 'WSM-K6 SCRATCH'`
  у {$mode fpc} без H+: Invoke кликав ExpressionForDesc, і ceTypeMismatch
  спиняв модуль.

  Що перевіряється:

  - стала в параметр `PAnsiChar` і читання байтів `Tag[I]` до нуля;
  - рядковий літерал у той самий параметр (працювало й до патча);
  - довжина блока стала (`Length(Tag)` = 14) і `Ord(Tag[0])` = Ord('W') -
    байт довжини в рядок не потрапляє;
  - стала як `const`-аргумент `ShortString` і як звичайне значення;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$CODEPAGE UTF8}
program kernel_shortstring_const_pchar_arg;

const
  ScratchTag = 'WSM-K6 SCRATCH';
  Short = 'AB';

type
  TBlockPayload = array[0..511] of Byte;

function StartsWith(const Payload: TBlockPayload; Len: LongWord;
  Tag: PAnsiChar): Boolean;
var
  I: LongWord;
begin
  I := 0;
  while Tag[I] <> #0 do
  begin
    if (I >= Len) or (Payload[I] <> Byte(Tag[I])) then
    begin
      StartsWith := False;
      Exit;
    end;
    Inc(I);
  end;
  StartsWith := True;
end;

function FirstByte(Tag: PAnsiChar): LongInt;
begin
  FirstByte := Ord(Tag[0]);
end;

function CountChars(Tag: PAnsiChar): LongInt;
var
  I: LongInt;
begin
  I := 0;
  while Tag[I] <> #0 do
    Inc(I);
  CountChars := I;
end;

var
  P: TBlockPayload;
  S: ShortString;
  I: LongInt;
begin
  S := 'WSM-K6 SCRATCH!';
  for I := 1 to Length(S) do
    P[I - 1] := Byte(S[I]);
  WriteLn(StartsWith(P, Length(S), ScratchTag));
  WriteLn(StartsWith(P, 4, ScratchTag));
  WriteLn(StartsWith(P, Length(S), Short));
  WriteLn(FirstByte('lit'));
  WriteLn(FirstByte(ScratchTag));
  WriteLn(CountChars(ScratchTag));
  WriteLn(Length(ScratchTag));
end.
