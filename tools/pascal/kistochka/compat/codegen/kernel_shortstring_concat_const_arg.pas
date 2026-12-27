{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конкатенація ShortString як аргумент `const ShortString`.
  Стіна: kernel/src/wsm.kernel_ahci.pas:264,
  `WsmDiskAdd(NamePrefix + ' port ' + WsmHwDecName(Port), ...)`, де
  NamePrefix: ShortString, WsmHwDecName повертає ShortString, а
  WsmDiskAdd(const Name: ShortString; ...). Доти Кісточка бачила в аргументі
  не десигнатор і відмовляла ceTypeMismatch, хоч FPC приймає й друкує рядок.

  Перевіряється: ланцюг як у стіні; ShortString + літерал; ShortString +
  ShortString-функція; обрізання до межі формального типу (string[10]);
  AnsiString-змінна в const ShortString; довгий рядок понад 255. }
{$mode fpc}{$modeswitch out}{$modeswitch result}{$J-}{$CODEPAGE UTF8}
program kernel_shortstring_concat_const_arg;

type
  TModel = string[10];

var
  NamePrefix: ShortString = '';

function DecName(N: LongWord): ShortString;
begin
  Result := 'port ';
  Result := Result + Chr(Ord('0') + (N mod 10));
end;

procedure Add(const Name: ShortString);
begin
  WriteLn('[', Name, '] ', Length(Name));
end;

procedure Narrow(const Name: TModel);
begin
  WriteLn('<', Name, '> ', Length(Name));
end;

var
  S: AnsiString;

begin
  NamePrefix := 'SATA ';
  Add(NamePrefix + ' port ' + DecName(3));
  Add(NamePrefix + 'x');
  Add(NamePrefix + DecName(7));
  Narrow(NamePrefix + ' long tail');
  S := 'Ansi line';
  Add(S);
  Add(S + '!');
  { 300 знаків у AnsiString: у const ShortString FPC ріже до 255. }
  S := 'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz';
  Add(S);
  Narrow(S);
  WriteLn('ok');
end.
