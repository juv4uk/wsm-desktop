{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вказівник на QWord, оголошений ПІСЛЯ рутини з відкритим масивом
  `array of QWord`: `PQWord = ^QWord` діставав опис відкритого масиву
  (dkPointer, Target = QWord, Sig = -1, IsOpenArrayDesc = True), і виклик
  `Put(@Q)` із звичайним параметром-вказівником ішов гілкою відкритого
  масиву → ceUnsupported на аргументі-приведенні.

  Стіна: kernel/src/wsm.kernel_virtio.pas → wsm.kernel_hw.pas:165
  `WsmMmioWindowInit(..., PQWord(PtrUInt(...)), ...)`: у замиканні
  wsm_komora_commit (`array of QWord` у TreeGeometry) стоїть перед
  wsm.kernel_hw (`PQWord` у wsm_mmio_map).

  Що перевіряється:

  - `Put(@Q)` і `Put(PQWord(PtrUInt(@Q)))` - звичайний параметр-вказівник;
  - `Bump(@Q, 5)` - два параметри, другий QWord;
  - `Zero(A)` і `SumOpen(A)` - відкритий масив працює й далі, `High(A)` дає
    справжню довжину;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_pointer_after_open_array;

procedure Zero(var A: array of QWord);
begin
  A[0] := 0;
end;

type
  PQWord = ^QWord;

procedure Put(P: PQWord);
begin
  P^ := 42;
end;

procedure Bump(P: PQWord; N: QWord);
begin
  P^ := P^ + N;
end;

function SumOpen(const A: array of QWord): QWord;
var
  I: LongInt;
begin
  SumOpen := 0;
  for I := 0 to High(A) do
    SumOpen := SumOpen + A[I];
end;

var
  Q: QWord;
  A: array[0..2] of QWord;
begin
  A[0] := 1;
  A[1] := 2;
  A[2] := 3;
  Zero(A);
  Put(@Q);
  Put(PQWord(PtrUInt(@Q)));
  Bump(@Q, 5);
  WriteLn(Q);
  WriteLn(SumOpen(A));
end.
