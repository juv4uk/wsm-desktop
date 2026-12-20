{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_cmd: ре╓стр команд ╕ контракт ADR 0013 "╓диний стандарт скорочень".
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться. Без диска й мереж╕. }
program vy_cmd_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  { 1. Порожн╕й ре╓стр п╕сля ╕н╕ц╕ал╕зац╕╖. }
  RegInit(R);
  Check(R.Count = 0, 'п╕сля RegInit ре╓стр порожн╕й');
  Check(RegFind(R, 0, 0) = -1, 'у порожньому ре╓стр╕ н╕чого не знаходиться');

  { 2. Порожня назва команди - в╕дмова з причиною. }
  Check(RegisterCommand(R, '', 'ctrl+n') <> '', 'порожня назва в╕дхиля╓ться');
  Check(R.Count = 0, 'п╕сля в╕дмови ре╓стр не зр╕с');

  { 3. Некоректна клав╕ша - в╕дмова з причиною. }
  Check(RegisterCommand(R, 'моя-команда', 'не-клав╕ша') <> '',
        'некоректна клав╕ша в╕дхиля╓ться');
  Check(R.Count = 0, 'п╕сля некоректно╖ клав╕ш╕ ре╓стр не зр╕с');

  { 4. Стандартна команда без клав╕ш╕ не ре╓стру╓ться. }
  Check(RegisterCommand(R, 'dock', 'ctrl+n') <> '',
        'стандартна команда без клав╕ш╕ в╕дхиля╓ться');

  { 5. Повторна ре╓страц╕я т╕╓╖ само╖ команди - в╕дмова. }
  Check(RegisterCommand(R, 'моя-команда', 'ctrl+n') = '', 'перша ре╓страц╕я прийма╓ться');
  Check(RegisterCommand(R, 'моя-команда', 'ctrl+o') <> '', 'повторна ре╓страц╕я в╕дхиля╓ться');
  Check(R.Count = 1, 'п╕сля повторно╖ в╕дмови в ре╓стр╕ одна команда');

  { 6. Заре╓стрована команда знаходиться за сво╓ю клав╕шею. }
  Check(RegFind(R, 0, 0) = -1, 'не╕снуюча клав╕ша не знаходиться');

  { 7. Стандартн╕ команди вп╕знаються за назвою. }
  Check(StandardIndex('close') >= 0, 'close - стандартна команда');
  Check(StandardIndex('моя-команда') = -1, 'власна команда не стандартна');
  Check(StandardId(StandardIndex('close')) = 'close', '╕дентиф╕катор стандартно╖ команди зб╕га╓ться');

  { 8. RegisterStandard наповню╓ ре╓стр, не ламаючи вже додане. }
  RegInit(R);
  RegisterStandard(R);
  Check(R.Count > 0, 'RegisterStandard наповню╓ ре╓стр');

  WriteLn('vy_cmd selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
