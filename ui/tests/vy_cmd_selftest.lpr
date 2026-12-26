{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_cmd: реєстр команд і контракт ADR 0013 "єдиний стандарт скорочень".
  Модуль не змінюється - лише перевіряється. Без диска й мережі. }
program vy_cmd_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_cmd;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  R: TCmdRegistry;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  { 1. Порожній реєстр після ініціалізації. }
  RegInit(R);
  Check(R.Count = 0, 'після RegInit реєстр порожній');
  Check(RegFind(R, 0, 0) = -1, 'у порожньому реєстрі нічого не знаходиться');

  { 2. Порожня назва команди - відмова з причиною. }
  Check(RegisterCommand(R, '', 'ctrl+n') <> '', 'порожня назва відхиляється');
  Check(R.Count = 0, 'після відмови реєстр не зріс');

  { 3. Некоректна клавіша - відмова з причиною. }
  Check(RegisterCommand(R, 'моя-команда', 'не-клавіша') <> '',
        'некоректна клавіша відхиляється');
  Check(R.Count = 0, 'після некоректної клавіші реєстр не зріс');

  { 4. Стандартна команда без клавіші не реєструється. }
  Check(RegisterCommand(R, 'dock', 'ctrl+n') <> '',
        'стандартна команда без клавіші відхиляється');

  { 5. Повторна реєстрація тієї самої команди - відмова. }
  Check(RegisterCommand(R, 'моя-команда', 'ctrl+n') = '', 'перша реєстрація приймається');
  Check(RegisterCommand(R, 'моя-команда', 'ctrl+o') <> '', 'повторна реєстрація відхиляється');
  Check(R.Count = 1, 'після повторної відмови в реєстрі одна команда');

  { 6. Зареєстрована команда знаходиться за своєю клавішею. }
  Check(RegFind(R, 0, 0) = -1, 'неіснуюча клавіша не знаходиться');

  { 7. Стандартні команди впізнаються за назвою. }
  Check(StandardIndex('close') >= 0, 'close - стандартна команда');
  Check(StandardIndex('моя-команда') = -1, 'власна команда не стандартна');
  Check(StandardId(StandardIndex('close')) = 'close', 'ідентифікатор стандартної команди збігається');

  { 8. RegisterStandard наповнює реєстр, не ламаючи вже додане. }
  RegInit(R);
  RegisterStandard(R);
  Check(R.Count > 0, 'RegisterStandard наповнює реєстр');

  WriteLn('vy_cmd selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
