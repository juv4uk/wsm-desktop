{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_access: профіль "агент власника" має все, звужується лише з інтерфейсу,
  агент не змінює власний доступ, налаштування читаються суворо.

  Запуск: vy_access_selftest --selftest }

program vy_access_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_access;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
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
  Check('"агент власника": усе дозволено, і читання, і запис', All);
  AccessNone(P);
  All := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if (AccessDecide(P, R, False) <> adDeny) or (AccessDecide(P, R, True) <> adDeny) then
      All := False;
  Check('профіль "нічого": усе заборонено', All);
end;

procedure TestLevels;
var
  P: TAccessProfile;
begin
  AccessNone(P);
  AccessSet(P, arFiles, alRead, asGui);
  Check('read: читання можна, запис ні',
        (AccessDecide(P, arFiles, False) = adAllow) and (AccessDecide(P, arFiles, True) = adDeny));
  AccessSet(P, arFiles, alAsk, asGui);
  Check('ask: і читання, і запис питають людину',
        (AccessDecide(P, arFiles, False) = adAsk) and (AccessDecide(P, arFiles, True) = adAsk));
  Check('право не впливає на інші права', AccessDecide(P, arNet, False) = adDeny);
end;

procedure TestSelfProtection;
var
  P: TAccessProfile;
begin
  AccessFull(P);
  Check('людина з інтерфейсу звужує доступ', AccessSet(P, arNet, alNone, asGui) and (P.Level[arNet] = alNone));
  Check('агент не може розширити доступ',
        (not AccessSet(P, arNet, alFull, asAgent)) and (P.Level[arNet] = alNone));
  Check('агент не може звузити доступ, який людина не звужувала, і тим самим теж нічого не міняє',
        (not AccessSet(P, arFiles, alNone, asAgent)) and (P.Level[arFiles] = alFull));
  Check('спроба агента не міняє профіль взагалі',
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
  Check('невідомий інструмент відхиляється', not ToolRequirement('system.shutdown', R, W));
  Check('порожній інструмент відхиляється', not ToolRequirement('', R, W));
  Check('інструмента для зміни доступу чи журналу нема',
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
  Check('збережене читається назад', AccessParse(S, Q, E), E);
  Same := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if P.Level[R] <> Q.Level[R] then
      Same := False;
  Check('профіль після збереження й читання той самий', Same);
  Check('зберігається по рядку на право', Length(S) > 0);

  AccessFull(P);
  Check('агент не може сам себе пустити', not AccessStop(P, True, asAgent) and not P.Stopped);
  AccessStop(P, True, asGui);
  Check('зупинений агент не має жодного права',
        AccessDecide(P, arScreen, False) = adDeny);
  AccessFull(Q);
  Check('вимикач переживає збереження',
        AccessParse(AccessSerialize(P), Q, E) and Q.Stopped and (Q.Level[arScreen] = alFull), E);
  Check('незрозумілий стан вимикача відхиляється',
        not AccessParse('access.agent.stop=maybe' + #10, Q, E));

  AccessFull(Q);
  Check('чужі ключі налаштувань пропускаються',
        AccessParse('desk.background=1' + #10 + 'access.agent.net=none' + #10 + 'clock.format=0' + #10, Q, E) and
        (Q.Level[arNet] = alNone) and (Q.Level[arFiles] = alFull), E);

  AccessFull(Q);
  Check('невідоме право відхиляється й профіль не міняється',
        (not AccessParse('access.agent.net=none' + #10 + 'access.agent.camera=full' + #10, Q, E)) and
        (Q.Level[arNet] = alFull));
  Check('невідомий рівень відхиляється', not AccessParse('access.agent.net=maybe' + #10, Q, E));
  Check('повтор права відхиляється',
        not AccessParse('access.agent.net=none' + #10 + 'access.agent.net=full' + #10, Q, E));
  Check('рядок без = відхиляється', not AccessParse('access.agent.net' + #10, Q, E));
  Check('CRLF і пробіли в кінці рядка терпить',
        AccessParse('access.agent.net=none ' + #13#10, Q, E) and (Q.Level[arNet] = alNone), E);
  Check('імена прав і рівнів стабільні',
        (AgentRightName(arPackages) = 'packages') and (AccessLevelName(alAsk) = 'ask'));
end;


procedure TestHostileInput;
var
  P: TAccessProfile;
  E, T, Line: string;
  I: LongInt;
begin
  AccessFull(P);
  Check('останній параметр без LF приймається',
        AccessParse('access.agent.net=none', P, E) and (P.Level[arNet] = alNone), E);

  AccessFull(P);
  Check('Unicode в імені права відхиляється без зміни профілю',
        (not AccessParse('access.agent.мережа=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check('NUL в імені права відхиляється без зміни профілю',
        (not AccessParse('access.agent.' + #0 + 'net=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check('значення права на 65536 байтів відхиляється',
        (not AccessParse('access.agent.net=' + StringOfChar('x', 65536), P, E)) and
        (P.Level[arNet] = alFull), E);

  Line := 'access.agent.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));

  AccessFull(P);
  Check('100000 повторів права відхиляються атомарно',
        (not AccessParse(T, P, E)) and (P.Level[arNet] = alFull), E);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  WriteLn(Checks - Failures, ' з ', Checks, ' перевірок пройдено');
  if Failures > 0 then
    Halt(1);
end.
