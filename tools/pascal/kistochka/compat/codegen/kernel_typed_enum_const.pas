{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Тип╕зована константа перел╕кового типу: const X: TEnum = value.
  FPC збер╕га╓ ╖╖ як скаляр ╕з порядковим номером, тож вона сум╕сна
  з будь-яким перел╕ком того самого скалярного типу.
  На цьому стояли ш╕сть модул╕в ядра. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_typed_enum_const;

type
  TStatus = (stOk, stBad, stWarn);

const
  StatusOk: TStatus = stOk;
  StatusWarn: TStatus = stWarn;
  Limit: LongInt = 42;

begin
  if StatusOk <> stOk then Halt(1);
  if StatusWarn = stOk then Halt(2);
  if Ord(StatusWarn) <> 2 then Halt(3);
  if Limit <> 42 then Halt(4);
  if StatusOk = StatusWarn then Halt(5);
end.
