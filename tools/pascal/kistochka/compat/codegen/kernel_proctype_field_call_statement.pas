{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик-оператор через поле запису: B.Act(5) і D.Platform.Fence(...).
  Парсер для оператора будує пласкі ідентифікатори (B, Act), а не
  akFieldExpression, тож кодогенератор має знайти поле текстом. }
program kernel_proctype_field_call_statement;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TAction = procedure(X: LongInt);
  TFence = procedure(Context: Pointer);
  TPlat = record
    Fence: TFence;
    Context: Pointer;
  end;
  TBox = record
    Act: TAction;
  end;
  TDev = record
    Platform: TPlat;
  end;

var
  B: TBox;
  D: TDev;
  Seen: LongInt;

procedure Bump(X: LongInt);
begin
  Seen := Seen + X;
end;

procedure Fence(Context: Pointer);
begin
  if Context = nil then Seen := Seen + 100;
end;

procedure Run(var Dev: TDev);
begin
  Dev.Platform.Fence(Dev.Platform.Context);
end;

begin
  Seen := 0;
  B.Act := @Bump;
  B.Act(5);
  D.Platform.Fence := @Fence;
  D.Platform.Context := nil;
  D.Platform.Fence(nil);
  Run(D);
  if Seen <> 205 then Halt(Seen mod 256);
end.
