{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_access: проф╕ль "агент власника" ма╓ все, звужу╓ться лише з ╕нтерфейсу,
  агент не зм╕ню╓ власний доступ, налаштування читаються суворо.

  Запуск: vy_access_selftest --selftest }

program vy_access_selftest;

{$mode objfpc}{$H+}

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
  Check('"'#$C1#$C7#$C5#$CE#$D4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1'": '#$D5#$D3#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF', '#$A6' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1', '#$A6' '#$DA#$C1#$D0#$C9#$D3'', All);
  AccessNone(P);
  All := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if (AccessDecide(P, R, False) <> adDeny) or (AccessDecide(P, R, True) <> adDeny) then
      All := False;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' "'#$CE#$A6#$DE#$CF#$C7#$CF'": '#$D5#$D3#$C5' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$CF'', All);
end;

procedure TestLevels;
var
  P: TAccessProfile;
begin
  AccessNone(P);
  AccessSet(P, arFiles, alRead, asGui);
  Check('read: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CD#$CF#$D6#$CE#$C1', '#$DA#$C1#$D0#$C9#$D3' '#$CE#$A6'',
        (AccessDecide(P, arFiles, False) = adAllow) and (AccessDecide(P, arFiles, True) = adDeny));
  AccessSet(P, arFiles, alAsk, asGui);
  Check('ask: '#$A6' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1', '#$A6' '#$DA#$C1#$D0#$C9#$D3' '#$D0#$C9#$D4#$C1#$C0#$D4#$D8' '#$CC#$C0#$C4#$C9#$CE#$D5'',
        (AccessDecide(P, arFiles, False) = adAsk) and (AccessDecide(P, arFiles, True) = adAsk));
  Check(#$D0#$D2#$C1#$D7#$CF' '#$CE#$C5' '#$D7#$D0#$CC#$C9#$D7#$C1#$A4' '#$CE#$C1' '#$A6#$CE#$DB#$A6' '#$D0#$D2#$C1#$D7#$C1'', AccessDecide(P, arNet, False) = adDeny);
end;

procedure TestSelfProtection;
var
  P: TAccessProfile;
begin
  AccessFull(P);
  Check(#$CC#$C0#$C4#$C9#$CE#$C1' '#$DA' '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$D5' '#$DA#$D7#$D5#$D6#$D5#$A4' '#$C4#$CF#$D3#$D4#$D5#$D0'', AccessSet(P, arNet, alNone, asGui) and (P.Level[arNet] = alNone));
  Check(#$C1#$C7#$C5#$CE#$D4' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D2#$CF#$DA#$DB#$C9#$D2#$C9#$D4#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0'',
        (not AccessSet(P, arNet, alFull, asAgent)) and (P.Level[arNet] = alNone));
  Check(#$C1#$C7#$C5#$CE#$D4' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$DA#$D7#$D5#$DA#$C9#$D4#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0', '#$D1#$CB#$C9#$CA' '#$CC#$C0#$C4#$C9#$CE#$C1' '#$CE#$C5' '#$DA#$D7#$D5#$D6#$D5#$D7#$C1#$CC#$C1', '#$A6' '#$D4#$C9#$CD' '#$D3#$C1#$CD#$C9#$CD' '#$D4#$C5#$D6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4'',
        (not AccessSet(P, arFiles, alNone, asAgent)) and (P.Level[arFiles] = alFull));
  Check(#$D3#$D0#$D2#$CF#$C2#$C1' '#$C1#$C7#$C5#$CE#$D4#$C1' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$D7#$DA#$C1#$C7#$C1#$CC#$A6'',
        (not AccessSet(P, arScreen, alRead, asAgent)) and (P.Level[arScreen] = alFull));
end;

procedure TestTools;
var
  R: TAgentRight;
  W: Boolean;
begin
  Check('screen.read '#$C3#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C5#$CB#$D2#$C1#$CE#$C1'', ToolRequirement('screen.read', R, W) and (R = arScreen) and (not W));
  Check('files.write '#$C3#$C5' '#$DA#$C1#$D0#$C9#$D3' '#$D5' '#$C6#$C1#$CA#$CC#$C1#$C8'', ToolRequirement('files.write', R, W) and (R = arFiles) and W);
  Check('packages.install '#$C3#$C5' '#$DA#$C1#$D0#$C9#$D3' '#$D5' '#$D0#$C1#$CB#$C5#$D4#$C1#$C8'', ToolRequirement('packages.install', R, W) and (R = arPackages) and W);
  Check('packages.check '#$C3#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D7' '#$D0#$C1#$CB#$C5#$D4#$C1#$C8'', ToolRequirement('packages.check', R, W) and (R = arPackages) and (not W));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not ToolRequirement('system.shutdown', R, W));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not ToolRequirement('', R, W));
  Check(#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C1' '#$C4#$CC#$D1' '#$DA#$CD#$A6#$CE#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5' '#$DE#$C9' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5' '#$CE#$C5#$CD#$C1'',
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
  Check(#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'', AccessParse(S, Q, E), E);
  Same := True;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if P.Level[R] <> Q.Level[R] then
      Same := False;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA'', Same);
  Check(#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF' '#$D2#$D1#$C4#$CB#$D5' '#$CE#$C1' '#$D0#$D2#$C1#$D7#$CF'', Length(S) > 0);

  AccessFull(Q);
  Check(#$DE#$D5#$D6#$A6' '#$CB#$CC#$C0#$DE#$A6' '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$D8' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$C0#$D4#$D8#$D3#$D1'',
        AccessParse('desk.background=1' + #10 + 'access.agent.net=none' + #10 + 'clock.format=0' + #10, Q, E) and
        (Q.Level[arNet] = alNone) and (Q.Level[arFiles] = alFull), E);

  AccessFull(Q);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$D2#$C1#$D7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4#$D4#$D8#$D3#$D1'',
        (not AccessParse('access.agent.net=none' + #10 + 'access.agent.camera=full' + #10, Q, E)) and
        (Q.Level[arNet] = alFull));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not AccessParse('access.agent.net=maybe' + #10, Q, E));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2' '#$D0#$D2#$C1#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        not AccessParse('access.agent.net=none' + #10 + 'access.agent.net=full' + #10, Q, E));
  Check(#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' = '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not AccessParse('access.agent.net' + #10, Q, E));
  Check('CRLF '#$A6' '#$D0#$D2#$CF#$C2#$A6#$CC#$C9' '#$D7' '#$CB#$A6#$CE#$C3#$A6' '#$D2#$D1#$C4#$CB#$C1' '#$D4#$C5#$D2#$D0#$C9#$D4#$D8'',
        AccessParse('access.agent.net=none ' + #13#10, Q, E) and (Q.Level[arNet] = alNone), E);
  Check(#$A6#$CD#$C5#$CE#$C1' '#$D0#$D2#$C1#$D7' '#$A6' '#$D2#$A6#$D7#$CE#$A6#$D7' '#$D3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$A6'',
        (AgentRightName(arPackages) = 'packages') and (AccessLevelName(alAsk) = 'ask'));
end;


procedure TestHostileInput;
var
  P: TAccessProfile;
  E, T, Line: string;
  I: LongInt;
begin
  AccessFull(P);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2' '#$C2#$C5#$DA' LF '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
        AccessParse('access.agent.net=none', P, E) and (P.Level[arNet] = alNone), E);

  AccessFull(P);
  Check('Unicode '#$D7' '#$A6#$CD#$C5#$CE#$A6' '#$D0#$D2#$C1#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE#$C9' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'',
        (not AccessParse('access.agent.'#$CD#$C5#$D2#$C5#$D6#$C1'=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check('NUL '#$D7' '#$A6#$CD#$C5#$CE#$A6' '#$D0#$D2#$C1#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE#$C9' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'',
        (not AccessParse('access.agent.' + #0 + 'net=none' + #10, P, E)) and
        (P.Level[arNet] = alFull), E);

  AccessFull(P);
  Check(#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C1#$D7#$C1' '#$CE#$C1' 65536 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        (not AccessParse('access.agent.net=' + StringOfChar('x', 65536), P, E)) and
        (P.Level[arNet] = alFull), E);

  Line := 'access.agent.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));

  AccessFull(P);
  Check('100000 '#$D0#$CF#$D7#$D4#$CF#$D2#$A6#$D7' '#$D0#$D2#$C1#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF'',
        (not AccessParse(T, P, E)) and (P.Level[arNet] = alFull), E);
end;

begin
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
  WriteLn(Checks - Failures, ' '#$DA' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  if Failures > 0 then
    Halt(1);
end.
