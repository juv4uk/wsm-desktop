{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_access: проф╕ль "агент власника" ма╓ все, звужу╓ться лише з ╕нтерфейсу,
  агент не зм╕ню╓ власний доступ, налаштування читаються суворо.

  Запуск: vy_access_selftest --selftest }

program vy_access_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_access;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestDefaults;
var
  P: TAccessProfile;
  R: TAgentRight;
  All: Boolean;
begin
  AccessFull(P);
  All := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if (AccessDecide(P, R, False) <> adAllow) or (AccessDecide(P, R, True) <> adAllow) then
      All := False;
  Check('"агент власника": усе дозволено, ╕ читання, ╕ запис', All);
  AccessNone(P);
  All := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if (AccessDecide(P, R, False) <> adDeny) or (AccessDecide(P, R, True) <> adDeny) then
      All := False;
  Check('проф╕ль "н╕чого": усе заборонено', All);
end;

procedure TestLevels;
var
  P: TAccessProfile;
begin
  AccessNone(P);
  AccessSet(P, arFiles, alRead, asGui);
  Check('read: читання можна, запис н╕',
        (AccessDecide(P, arFiles, False) = adAllow) and (AccessDecide(P, arFiles, True) = adDeny));
  AccessSet(P, arFiles, alAsk, asGui);
  Check('ask: ╕ читання, ╕ запис питають людину',
        (AccessDecide(P, arFiles, False) = adAsk) and (AccessDecide(P, arFiles, True) = adAsk));
  Check('право не вплива╓ на ╕нш╕ права', AccessDecide(P, arNet, False) = adDeny);
end;

procedure TestSelfProtection;
var
  P: TAccessProfile;
begin
  AccessFull(P);
  Check('людина з ╕нтерфейсу звужу╓ доступ', AccessSet(P, arNet, alNone, asGui) and (P.Level[arNet] = alNone));
  Check('агент не може розширити доступ',
        (not AccessSet(P, arNet, alFull, asAgent)) and (P.Level[arNet] = alNone));
  Check('агент не може звузити доступ, який людина не звужувала, ╕ тим самим теж н╕чого не м╕ня╓',
        (not AccessSet(P, arFiles, alNone, asAgent)) and (P.Level[arFiles] = alFull));
  Check('спроба агента не м╕ня╓ проф╕ль взагал╕',
        (not AccessSet(P, arScreen, alRead, asAgent)) and (P.Level[arScreen] = alFull));
end;

procedure TestTools;
var
  R: TAgentRight;
  W: Boolean;
begin
  Check('screen.read це читання екрана', ToolRequirement('screen.read', R, W) and (R = arScreen) and (not W));
  Check('files.write це запис у файлах', ToolRequirement('files.write', R, W) and (R = arFiles) and W);
  Check('packages.install це запис у пакетах', ToolRequirement('packages.install', R, W) and (R = arPackages) and W);
  Check('packages.check це читання в пакетах', ToolRequirement('packages.check', R, W) and (R = arPackages) and (not W));
  Check('нев╕домий ╕нструмент в╕дхиля╓ться', not ToolRequirement('system.shutdown', R, W));
  Check('порожн╕й ╕нструмент в╕дхиля╓ться', not ToolRequirement('', R, W));
  Check('╕нструмента для зм╕ни доступу чи журналу нема',
        (not ToolRequirement('access.set', R, W)) and (not ToolRequirement('access.write', R, W)) and
        (not ToolRequirement('log.clear', R, W)) and (not ToolRequirement('log.disable', R, W)) and
        (not ToolRequirement('settings.access', R, W)));
end;

procedure TestSettings;
var
  P, Q: TAccessProfile;
  E, S: string;
  R: TAgentRight;
  Same: Boolean;
begin
  AccessFull(P);
  AccessSet(P, arNet, alNone, asGui);
  AccessSet(P, arFiles, alAsk, asGui);
  AccessSet(P, arInput, alRead, asGui);
  S := AccessSerialize(P);
  AccessNone(Q);
  Check('збережене чита╓ться назад', AccessParse(S, Q, E), E);
  Same := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if P.Level[R] <> Q.Level[R] then
      Same := False;
  Check('проф╕ль п╕сля збереження й читання той самий', Same);
  Check('збер╕га╓ться по рядку на право', Length(S) > 0);

  AccessFull(Q);
  Check('чуж╕ ключ╕ налаштувань пропускаються',
        AccessParse('desk.background=1' + #10 + 'access.agent.net=none' + #10 + 'clock.format=0' + #10, Q, E) and
        (Q.Level[arNet] = alNone) and (Q.Level[arFiles] = alFull), E);

  AccessFull(Q);
  Check('нев╕доме право в╕дхиля╓ться й проф╕ль не м╕ня╓ться',
        (not AccessParse('access.agent.net=none' + #10 + 'access.agent.camera=full' + #10, Q, E)) and
        (Q.Level[arNet] = alFull));
  Check('нев╕домий р╕вень в╕дхиля╓ться', not AccessParse('access.agent.net=maybe' + #10, Q, E));
  Check('повтор права в╕дхиля╓ться',
        not AccessParse('access.agent.net=none' + #10 + 'access.agent.net=full' + #10, Q, E));
  Check('рядок без = в╕дхиля╓ться', not AccessParse('access.agent.net' + #10, Q, E));
  Check('CRLF ╕ проб╕ли в к╕нц╕ рядка терпить',
        AccessParse('access.agent.net=none ' + #13#10, Q, E) and (Q.Level[arNet] = alNone), E);
  Check('╕мена прав ╕ р╕вн╕в стаб╕льн╕',
        (AgentRightName(arPackages) = 'packages') and (AccessLevelName(alAsk) = 'ask'));
end;


procedure TestHostileInput;
var
  P: TAccessProfile;
  E, T, Line: string;
  I: LongInt;
begin
  AccessFull(P);
  Check('останн╕й параметр без LF прийма╓ться',
        AccessParse('access.agent.net=none', P, E) and (P.Level[arNet] = alNone), E);

  AccessFull(P);
  Check('Unicode в ╕мен╕ права в╕дхиля╓ться без зм╕ни проф╕лю',
        (not AccessParse('access.agent.мережа=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check('NUL в ╕мен╕ права в╕дхиля╓ться без зм╕ни проф╕лю',
        (not AccessParse('access.agent.' + #0 + 'net=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check('значення права на 65536 байт╕в в╕дхиля╓ться',
        (not AccessParse('access.agent.net=' + StringOfChar('x', 65536), P, E)) and
        (P.Level[arNet] = alFull), E);

  Line := 'access.agent.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));

  AccessFull(P);
  Check('100000 повтор╕в права в╕дхиляються атомарно',
        (not AccessParse(T, P, E)) and (P.Level[arNet] = alFull), E);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_access_selftest --selftest');
    Halt(2);
  end;
  TestDefaults;
  TestLevels;
  TestSelfProtection;
  TestTools;
  TestSettings;
  TestHostileInput;
  WriteLn;
  WriteLn(Checks - Failures, ' з ', Checks, ' перев╕рок пройдено');
  if Failures > 0 then
    Halt(1);
end.
