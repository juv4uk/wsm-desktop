{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик процедурної змінної з поля запису В ПОЗИЦІЇ ОПЕРАТОРА.
  У виразі парсер дає akFieldExpression, а в позиції оператора - імена
  підряд (Dev, Platform, Fence). Саме так викликає Fence
  kernel/wsm_virtio_blk.pas: D.Platform.Fence(D.Platform.Context).
  Тут і однорівневе поле, і вкладений запис, і аргумент із того самого поля. }
program kernel_proctype_field_call_stmt;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TFence = procedure(Context: LongInt);
  TPlatform = record
    Context: LongInt;
    Fence: TFence;
  end;
  TDevice = record
    Platform: TPlatform;
  end;

var
  Dev: TDevice;
  Io: TPlatform;

procedure ShowFence(Context: LongInt);
begin
  WriteLn('fence ', Context);
end;

begin
  Io.Context := 4;
  Io.Fence := @ShowFence;
  Io.Fence(9);

  Dev.Platform.Context := 7;
  Dev.Platform.Fence := @ShowFence;
  Dev.Platform.Fence(Dev.Platform.Context);
  Dev.Platform.Fence(Io.Context);
end.
