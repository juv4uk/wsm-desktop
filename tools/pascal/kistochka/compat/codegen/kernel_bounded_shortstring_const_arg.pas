{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Обмежений ShortString (string[N]) як аргумент const-параметра ShortString.
  Стіна: kernel/src/wsm.kernel_nvme.pas:297, `SayModel(Disk.Model)`, де
  Disk.Model: string[40], а SayModel(const S: string) - ShortString[255].
  Доти Кісточка порівнювала описи меж і відмовляла ceTypeMismatch, хоч FPC
  приймає: блок той самий (байт [0] - довжина, далі байти), різниця лише
  в оголошеній межі.

  Перевіряється: поле запису string[40], локальна string[12], широкий
  ShortString у const-параметр із межею 40, літерал; Length і посимвольний
  вивід. Межа: var/out з іншою межею не перевіряються - писати в чужий блок
  іншої місткості означало б вийти за його межі. }
{$mode objfpc}{$J-}{$H-}{$CODEPAGE UTF8}
program kernel_bounded_shortstring_const_arg;

type
  TDev = record
    Model: string[40];
  end;
  TModel = string[40];

procedure SayModel(const S: string);
var
  I: LongInt;
begin
  Write('[');
  for I := 1 to Length(S) do
    Write(S[I]);
  WriteLn('] ', Length(S));
end;

procedure SayNarrow(const S: TModel);
begin
  WriteLn('<', S, '> ', Length(S));
end;

var
  Disk: TDev;
  Local: string[12];
  Wide: ShortString;

begin
  Disk.Model := 'WSM NVMe 1TB';
  SayModel(Disk.Model);
  Local := 'short';
  SayModel(Local);
  Wide := 'wide text';
  SayNarrow(Wide);
  SayModel(Wide);
  SayNarrow('literal');
  SayModel('literal');
end.
