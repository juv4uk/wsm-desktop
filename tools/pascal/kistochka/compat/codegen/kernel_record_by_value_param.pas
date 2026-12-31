{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис-параметр за значенням (`procedure P(E: TRec)`): викликач копіює
  запис у тимчасовий блок рамки й передає його адресу, а тіло читає запис
  через вказівник (plReference). Зміни в підпрограмі викликач не бачить.

  Стіна: ui/src/vy_faily_view.pas:260 `procedure OpenFolder(E: TFatEntry)` -
  запис-параметр за значенням відмовляв ceUnsupported.

  Що перевіряється:

  - читання полів запису-параметра;
  - `E.A := 99` у тілі не змінює запис викликача;
  - вкладений запис-параметр і запис-параметр у виклику іншої підпрограми;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_record_by_value_param;

type
  TRec = record
    A, B: LongInt;
  end;

procedure Show(E: TRec);
begin
  WriteLn(E.A, ' ', E.B);
  E.A := 99;
  WriteLn(E.A);
end;

function Sum(R: TRec): LongInt;
begin
  Sum := R.A + R.B;
end;

procedure Outer(E: TRec);
  procedure Inner(F: TRec);
  begin
    WriteLn(F.A * 2);
  end;
begin
  Inner(E);
  WriteLn(Sum(E));
end;

var
  R: TRec;
begin
  R.A := 1;
  R.B := 2;
  Show(R);
  WriteLn(R.A);
  Outer(R);
end.
