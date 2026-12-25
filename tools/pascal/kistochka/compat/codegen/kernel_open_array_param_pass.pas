{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Відкритий масив, що сам прийшов параметром, передається далі відкритим
  масивом: `ImplFormat(Fmt, Args)` з `Args: array of string`.

  Стіна ui/src/vy_os.pas:407. Виклик вимагав, щоб аргумент відкритого масиву
  був сталим масивом (`Descs[D].Kind = dkArray`) - з нього бралася стала
  довжина `Hi - Lo + 1`. Параметр `array of T` - це вказівник (dkPointer) із
  прихованою довжиною в окремому слоті рамки, тож `Hi`/`Lo` у нього немає, і
  передавання далі відмовляло `ceTypeMismatch`.

  Тепер такий аргумент розіменовує слот рамки (rax - вказівник на дані), а
  приховану довжину бере з прихованого слота тієї ж рамки.

  Що перевіряється:

  - один відкритий масив передається далі без змін: довжина й елементи ті
    самі;
  - два відкритих масиви в одному виклику (приховані довжини в тому самому
    порядку, що й іменовані аргументи);
  - відкритий масив у `const`- і у звичайному параметрі;
  - `High` і `Low` параметра-відкритого масиву (Low = 0, як у FPC).

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
program kernel_open_array_param_pass;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

function Sum(const A: array of LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(A) do
    Result := Result + A[I];
end;

function Bounds(const A: array of LongInt): LongInt;
begin
  Result := High(A) * 10 + Low(A);
end;

function Twice(const A: array of LongInt): LongInt;
begin
  Result := Sum(A) * 2;
end;

function Pair(const A: array of LongInt; const B: array of LongInt): LongInt;
begin
  Result := Sum(A) * 100 + Sum(B);
end;

function ViaParam(A: array of LongInt): LongInt;
begin
  { Той самий параметр двічі: обидва рази має прийти та сама довжина. }
  Result := Sum(A) + Sum(A) + Bounds(A);
end;

var
  V: array[0..2] of LongInt;
  W: array[0..1] of LongInt;

begin
  V[0] := 1;
  V[1] := 2;
  V[2] := 3;
  W[0] := 10;
  W[1] := 20;

  if Sum(V) <> 6 then Halt(1);
  if Twice(V) <> 12 then Halt(2);
  if Bounds(V) <> 20 then Halt(3);
  if ViaParam(V) <> 6 + 6 + 20 then Halt(4);
  if Pair(V, W) <> 6 * 100 + 30 then Halt(5);

  WriteLn(Sum(V), ' ', Twice(V), ' ', Bounds(V));
  WriteLn(ViaParam(V), ' ', Pair(V, W));
  Halt(6);
end.
