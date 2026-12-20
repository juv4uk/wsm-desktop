{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Типізована стала з іменованим скалярним типом: `TStatus = type Byte`,
  далі `const Ok: TStatus = 0`.

  Раніше codegen брав скалярний тип лише для переліків (dkEnum), а
  іменований скаляр `= type Byte` має власний дескриптор dkScalar без
  TTypeId - ConstType лишався ttNone і оголошення падало ceUnsupported.
  На цьому стояли шість модулів ядра: wsm.bootinfo, wsm.desktop,
  wsm.hwreport, wsm.kernel_hw, wsm.kernel_input, wsm.boot_desktop.
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_typed_const_alias;

type
  TStatus = type Byte;
  TCount = type LongWord;

const
  StatusOk: TStatus = 0;
  StatusBad: TStatus = 7;
  Big: TCount = 4000000000;

var
  Sum: LongWord;

begin
  Sum := StatusOk + StatusBad;
  if Sum <> 7 then
    Halt(1);
  if StatusOk <> 0 then
    Halt(2);
  if Big <> 4000000000 then
    Halt(3);
  Halt(0);
end.
